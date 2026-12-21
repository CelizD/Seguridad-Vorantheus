#!/usr/bin/env bash
set -euo pipefail
: "${DATABASE_URL:?Set DATABASE_URL to a disposable database}"
[[ "${ALLOW_DISPOSABLE_DB_TEST:-}" == "1" ]] || exit 1
db=(psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -q)
shim=$("${db[@]}" -Atc "select coalesce((select prosrc like '%request.jwt.claim.sub%' from pg_proc where oid=to_regprocedure('auth.uid()')) and exists(select 1 from pg_roles where rolname='authenticated' and not rolcanlogin),false)")
[[ "$shim" == t ]] || exit 1
fixture=$("${db[@]}" -Atf tests/sql/f18_concurrency_fixture.sql | tail -1)
IFS='|' read -r org shift relief pass pass2 <<<"$fixture"
for id in "$org" "$shift" "$relief" "$pass" "$pass2"; do [[ "$id" =~ ^[0-9a-f-]{36}$ ]] || exit 1; done
owner=00000000-0000-4000-8000-000000001881
admin=00000000-0000-4000-8000-000000001882
guard=00000000-0000-4000-8000-000000001883
supervisor=00000000-0000-4000-8000-000000001884
site=92000000-0000-4000-8000-000000001881
scratch=$(mktemp -d)
trap 'rm -f "$scratch/a.log" "$scratch/b.log"; rmdir "$scratch"' EXIT
race() {
 local actorA="$1" actorB="$2" opA="$3" opB="$4" isolationB="${5:-read committed}" pid ready=0
 (
  PGAPPNAME=f18-integral-race-a "${db[@]}" >"$scratch/a.log" 2>&1 <<SQL
begin;
set local statement_timeout='30s';
select set_config('request.jwt.claim.sub','$actorA',true);
$opA
reset role;
do \$barrier\$
declare deadline timestamptz:=clock_timestamp()+interval '15 seconds';
begin
 loop
  perform pg_stat_clear_snapshot();
  exit when exists(select 1 from pg_stat_activity where application_name='f18-integral-race-b' and wait_event_type='Lock' and pg_backend_pid()=any(pg_blocking_pids(pid)));
  if clock_timestamp()>deadline then raise exception 'B never waited';end if;
  perform pg_sleep(0.05);
 end loop;
end \$barrier\$;
commit;
SQL
 ) &
 pid=$!
 for _ in {1..100}; do
  if [[ $("${db[@]}" -Atc "select exists(select 1 from pg_stat_activity where application_name='f18-integral-race-a' and query like '%B never waited%' and state='active')") == t ]]; then ready=1; break; fi
  sleep 0.1
 done
 [[ "$ready" == 1 ]] || { wait "$pid" || true; cat "$scratch/a.log"; exit 1; }
 PGAPPNAME=f18-integral-race-b "${db[@]}" >"$scratch/b.log" 2>&1 <<SQL || { cat "$scratch/b.log"; wait "$pid" || true; exit 1; }
begin isolation level $isolationB;
set local statement_timeout='30s';
set local role authenticated;
select set_config('request.jwt.claim.sub','$actorB',true);
$opB
commit;
SQL
 wait "$pid" || { cat "$scratch/a.log"; exit 1; }
}
# Two different actors, different shifts, same scoped pass: the second waits and cannot consume.
consumeA="set local role authenticated; select public.record_authorized_goods_movement('$org','$shift',gen_random_uuid(),'F18-REF','exit',2,'internal_pass','F18-DOC',true,'$pass');"
consumeB="do \$\$ begin begin perform public.record_authorized_goods_movement('$org','$relief',gen_random_uuid(),'F18-REF','exit',2,'internal_pass','F18-DOC',true,'$pass');raise exception 'Double pass consumption';exception when object_not_in_prerequisite_state then null;end;end \$\$;"
race "$guard" "$supervisor" "$consumeA" "$consumeB"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.goods_movements where organization_id='$org' and authorization_id='$pass'") == 1 ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.goods_authorizations a join sv_private.goods_movements m on a.consumed_movement_id=m.id and m.authorization_id=a.id where a.id='$pass' and a.consumed_at=m.recorded_at") == 1 ]]
# Administrative revocation wins against another attempt to consume.
revoked="do \$\$ begin begin perform public.record_authorized_goods_movement('$org','$shift',gen_random_uuid(),'F18-REF','exit',2,'internal_pass','F18-DOC',true,'$pass2');raise exception 'Consumed revoked pass';exception when object_not_in_prerequisite_state then null;end;end \$\$;"
race "$owner" "$guard" "set local role authenticated; select public.revoke_goods_authorization('$org','$site','$pass2');" "$revoked"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.goods_authorizations where id='$pass2' and revoked_at is not null and consumed_at is null") == 1 ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.goods_movements where organization_id='$org'") == 1 ]]
# Membership revocation first: the blocked exporter must fail closed.
deny="do \$\$ begin begin perform public.export_goods_report('$org','$site',7);raise exception 'Export after revocation';exception when insufficient_privilege then null;end;end \$\$;"
race "$owner" "$admin" "update public.organization_members set status='suspended' where organization_id='$org' and user_id='$admin';" "$deny"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and entity_type='goods_report'") == 0 ]]
"${db[@]}" -c "update public.organization_members set status='active' where organization_id='$org' and user_id='$admin';"
# Export wins against module disable; the scope locks last through its audit commit.
race "$admin" "$owner" "set local role authenticated; select public.export_goods_report('$org','$site',7);" "update public.organization_modules set enabled=false where organization_id='$org' and module_key='asset_goods';"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and actor_user_id='$admin' and entity_type='goods_report'") == 1 ]]
[[ $("${db[@]}" -Atc "select enabled from public.organization_modules where organization_id='$org' and module_key='asset_goods'") == f ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and entity_type='goods_authorization' and action='consume'") == 1 ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and entity_type='goods_movement'") == 1 ]]
echo "F18.05 competing pass consumption, revoke-before-consume, member revoke and module disable serialization passed"
