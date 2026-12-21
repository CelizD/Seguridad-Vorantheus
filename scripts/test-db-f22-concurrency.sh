#!/usr/bin/env bash
set -euo pipefail
: "${DATABASE_URL:?Set DATABASE_URL to a disposable database}"
[[ "${ALLOW_DISPOSABLE_DB_TEST:-}" == "1" ]] || exit 1
db=(psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -q)
shim=$("${db[@]}" -Atc "select coalesce((select prosrc like '%request.jwt.claim.sub%' from pg_proc where oid=to_regprocedure('auth.uid()')) and exists(select 1 from pg_roles where rolname='authenticated' and not rolcanlogin),false)")
[[ "$shim" == t ]] || exit 1
fixture=$("${db[@]}" -Atf tests/sql/f22_concurrency_fixture.sql | tail -1)
IFS='|' read -r org client <<<"$fixture"
for id in "$org" "$client"; do [[ "$id" =~ ^[0-9a-f-]{36}$ ]] || exit 1; done
owner=00000000-0000-4000-8000-000000003491
admin=00000000-0000-4000-8000-000000003493
scratch=$(mktemp -d)
trap 'rm -f "$scratch/a.log" "$scratch/b.log"; rmdir "$scratch"' EXIT
race() {
 local actorA="$1" actorB="$2" opA="$3" opB="$4" isolationB="${5:-read committed}" pid ready=0
 (
  PGAPPNAME=f22-integral-race-a "${db[@]}" >"$scratch/a.log" 2>&1 <<SQL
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
  exit when exists(select 1 from pg_stat_activity where application_name='f22-integral-race-b' and wait_event_type='Lock' and pg_backend_pid()=any(pg_blocking_pids(pid)));
  if clock_timestamp()>deadline then raise exception 'B never waited';end if;
  perform pg_sleep(0.05);
 end loop;
end \$barrier\$;
commit;
SQL
 ) &
 pid=$!
 for _ in {1..100}; do
  if [[ $("${db[@]}" -Atc "select exists(select 1 from pg_stat_activity where application_name='f22-integral-race-a' and query like '%B never waited%' and state='active')") == t ]]; then ready=1; break; fi
  sleep 0.1
 done
 [[ "$ready" == 1 ]] || { wait "$pid" || true; cat "$scratch/a.log"; exit 1; }
 PGAPPNAME=f22-integral-race-b "${db[@]}" >"$scratch/b.log" 2>&1 <<SQL || { cat "$scratch/b.log"; wait "$pid" || true; exit 1; }
begin isolation level $isolationB;
set local statement_timeout='30s';
set local role authenticated;
select set_config('request.jwt.claim.sub','$actorB',true);
$opB
commit;
SQL
 wait "$pid" || { cat "$scratch/a.log"; exit 1; }
}
# The same request in two independent sessions produces one receipt and audit.
request=93000000-0000-4000-8000-000000003491
register="select public.register_commercial_service_reference('$org','$client','RACE-01','guarding','$request');"
race "$owner" "$owner" "set local role authenticated; $register" "$register"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.commercial_service_references where organization_id='$org' and service_code='RACE-01'") == 1 ]]
# An independent request with the same service code must lose rather than duplicate the reference.
register2="set local role authenticated; select public.register_commercial_service_reference('$org','$client','RACE-02','patrol',gen_random_uuid());"
duplicate="do \$\$ begin begin perform public.register_commercial_service_reference('$org','$client','RACE-02','patrol',gen_random_uuid());raise exception 'Duplicate code accepted';exception when unique_violation then null;end;end \$\$;"
race "$owner" "$admin" "$register2" "$duplicate"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.commercial_service_references where organization_id='$org' and service_code='RACE-02'") == 1 ]]
# Retire twice, in different sessions; only the winning actor is audited.
reference=$("${db[@]}" -Atc "select id from sv_private.commercial_service_references where organization_id='$org' and service_code='RACE-01'")
[[ "$reference" =~ ^[0-9a-f-]{36}$ ]] || exit 1
retire="select public.retire_commercial_service_reference('$org','$client','$reference');"
race "$owner" "$admin" "set local role authenticated; $retire" "$retire"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and entity_type='commercial_service_reference' and action='retire' and actor_user_id='$owner'") == 1 ]]
# Module disable wins before the write can obtain its shared lock.
deny="do \$\$ begin begin perform public.register_commercial_service_reference('$org','$client','RACE-03','other',gen_random_uuid());raise exception 'Write after disable';exception when insufficient_privilege then null;end;end \$\$;"
race "$owner" "$admin" "update public.organization_modules set enabled=false where organization_id='$org' and module_key='commercial';" "$deny"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.commercial_service_references where organization_id='$org'") == 2 ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and entity_type='commercial_service_reference' and action='register'") == 2 ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and entity_type='commercial_service_reference' and action='retire'") == 1 ]]
echo "F22.01 independent-session replay, duplicate code, retirement and module disable passed"
