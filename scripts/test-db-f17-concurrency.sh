#!/usr/bin/env bash
set -euo pipefail
: "${DATABASE_URL:?Set DATABASE_URL to a disposable database}"
[[ "${ALLOW_DISPOSABLE_DB_TEST:-}" == "1" ]] || exit 1
db=(psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -q)
shim=$("${db[@]}" -Atc "select coalesce((select prosrc like '%request.jwt.claim.sub%' from pg_proc where oid=to_regprocedure('auth.uid()')) and exists(select 1 from pg_roles where rolname='authenticated' and not rolcanlogin),false)")
[[ "$shim" == t ]] || exit 1
org=$("${db[@]}" -Atf tests/sql/f17_concurrency_fixture.sql | tail -1)
[[ "$org" =~ ^[0-9a-f-]{36}$ ]] || exit 1
owner=00000000-0000-4000-8000-000000001791
admin=00000000-0000-4000-8000-000000001792
site=92000000-0000-4000-8000-000000001791
scratch=$(mktemp -d)
trap 'rm -f "$scratch/a.log" "$scratch/b.log"; rmdir "$scratch"' EXIT
race() {
 local actorA="$1" actorB="$2" opA="$3" opB="$4" isolationB="${5:-read committed}" pid ready=0
 (
  PGAPPNAME=f17-integral-race-a "${db[@]}" >"$scratch/a.log" 2>&1 <<SQL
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
  exit when exists(select 1 from pg_stat_activity where application_name='f17-integral-race-b' and wait_event_type='Lock' and pg_backend_pid()=any(pg_blocking_pids(pid)));
  if clock_timestamp()>deadline then raise exception 'B never waited';end if;
  perform pg_sleep(0.05);
 end loop;
end \$barrier\$;
commit;
SQL
 ) &
 pid=$!
 for _ in {1..100}; do
  if [[ $("${db[@]}" -Atc "select exists(select 1 from pg_stat_activity where application_name='f17-integral-race-a' and query like '%B never waited%' and state='active')") == t ]]; then ready=1; break; fi
  sleep 0.1
 done
 [[ "$ready" == 1 ]] || { wait "$pid" || true; cat "$scratch/a.log"; exit 1; }
 PGAPPNAME=f17-integral-race-b "${db[@]}" >"$scratch/b.log" 2>&1 <<SQL || { cat "$scratch/b.log"; wait "$pid" || true; exit 1; }
begin isolation level $isolationB;
set local statement_timeout='30s';
set local role authenticated;
select set_config('request.jwt.claim.sub','$actorB',true);
$opB
commit;
SQL
 wait "$pid" || { cat "$scratch/a.log"; exit 1; }
}
deny="do \$\$ begin begin perform public.export_indicator_report('$org','$site',7);raise exception 'Export after revocation';exception when insufficient_privilege then null;end;end \$\$;"
# Privileged fixture revocation first. A holds the row lock; B must wait and then deny.
race "$owner" "$admin" "update public.organization_members set status='suspended' where organization_id='$org' and user_id='$admin';" "$deny"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and entity_type='indicator_report'") == 0 ]]
"${db[@]}" -c "update public.organization_members set status='active' where organization_id='$org' and user_id='$admin';"
# Export wins, with caller JWT and role; the competing owner disables the indicator module.
race "$admin" "$owner" "set local role authenticated; select public.export_indicator_report('$org','$site',7);" "update public.organization_modules set enabled=false where organization_id='$org' and module_key='indicators';"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and actor_user_id='$admin' and entity_type='indicator_report'") == 1 ]]
[[ $("${db[@]}" -Atc "select enabled from public.organization_modules where organization_id='$org' and module_key='indicators'") == f ]]
"${db[@]}" -c "update public.organization_modules set enabled=true where organization_id='$org' and module_key='indicators';"
# Source revocation first: the waiting exporter emits a fresh, suppressed source state, not old values.
race "$owner" "$admin" "update public.organization_modules set enabled=false where organization_id='$org' and module_key='equipment';" "do \$\$ declare j jsonb:=public.export_indicator_report('$org','$site',7);begin if not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'metric_key'='maintenance_open_count' and x->>'status'='source_disabled' and x->'value'='null'::jsonb and x->'numerator'='null'::jsonb and x->'denominator'='null'::jsonb) then raise exception 'Revoked source leak';end if;end \$\$;"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and entity_type='indicator_report'") == 2 ]]
echo "F17.05 membership and module revocation serialization, source revocation and export audit passed"
