#!/usr/bin/env bash
set -euo pipefail
: "${DATABASE_URL:?Set DATABASE_URL to a disposable database}"
[[ "${ALLOW_DISPOSABLE_DB_TEST:-}" == "1" ]] || exit 1
db=(psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -q)
shim=$("${db[@]}" -Atc "select coalesce((select prosrc like '%request.jwt.claim.sub%' from pg_proc where oid=to_regprocedure('auth.uid()')) and exists(select 1 from pg_roles where rolname='authenticated' and not rolcanlogin),false)")
[[ "$shim" == t ]] || exit 1
fixture=$("${db[@]}" -Atf tests/sql/f22_report_concurrency_fixture.sql | tail -1)
IFS='|' read -r org client <<<"$fixture"
for id in "$org" "$client"; do [[ "$id" =~ ^[0-9a-f-]{36}$ ]] || exit 1; done
owner=00000000-0000-4000-8000-000000003791
admin=00000000-0000-4000-8000-000000003793
scratch=$(mktemp -d)
trap 'rm -f "$scratch/a.log" "$scratch/b.log"; rmdir "$scratch"' EXIT
race() {
 local actorA="$1" actorB="$2" opA="$3" opB="$4" isolationB="${5:-read committed}" pid ready=0
 (
  PGAPPNAME=f22-report-race-a "${db[@]}" >"$scratch/a.log" 2>&1 <<SQL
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
  exit when exists(select 1 from pg_stat_activity where application_name='f22-report-race-b' and wait_event_type='Lock' and pg_backend_pid()=any(pg_blocking_pids(pid)));
  if clock_timestamp()>deadline then raise exception 'B never waited';end if;
  perform pg_sleep(0.05);
 end loop;
end \$barrier\$;
select 'release_marker='||extract(epoch from clock_timestamp())::text;
commit;
SQL
 ) &
 pid=$!
 for _ in {1..100}; do
  if [[ $("${db[@]}" -Atc "select exists(select 1 from pg_stat_activity where application_name='f22-report-race-a' and query like '%B never waited%' and state='active')") == t ]]; then ready=1; break; fi
  sleep 0.1
 done
 [[ "$ready" == 1 ]] || { wait "$pid" || true; cat "$scratch/a.log"; exit 1; }
 PGAPPNAME=f22-report-race-b "${db[@]}" >"$scratch/b.log" 2>&1 <<SQL || { cat "$scratch/b.log"; wait "$pid" || true; exit 1; }
begin isolation level $isolationB;
set local statement_timeout='30s';
set local role authenticated;
select set_config('request.jwt.claim.sub','$actorB',true);
$opB
commit;
SQL
 wait "$pid" || { cat "$scratch/a.log"; exit 1; }
}
export_report="select public.export_commercial_report('$org','$client');"
deny="do \$\$ begin begin perform public.export_commercial_report('$org','$client');raise exception 'Export after revocation';exception when insufficient_privilege then null;end;end \$\$;"
disable="update public.organization_modules set enabled=false where organization_id='$org' and module_key='commercial';"
enable="update public.organization_modules set enabled=true where organization_id='$org' and module_key='commercial';"
race "$owner" "$admin" "$disable" "$deny"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and entity_type='commercial_simulation_report'") == 0 ]]
"${db[@]}" -c "$enable"
race "$owner" "$admin" "update public.organization_members set status='suspended' where organization_id='$org' and user_id='$admin';" "$deny"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and entity_type='commercial_simulation_report'") == 0 ]]
"${db[@]}" -c "update public.organization_members set status='active' where organization_id='$org' and user_id='$admin';"
race "$admin" "$owner" "set local role authenticated; $export_report" "$disable"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and entity_type='commercial_simulation_report'") == 1 ]]
[[ $("${db[@]}" -Atc "select enabled from public.organization_modules where organization_id='$org' and module_key='commercial'") == f ]]
# An active module can hold the same lock without revoking authorization.
# The export must label its observation only AFTER the lock wait.
"${db[@]}" -c "$enable"
stamp="select 'report_marker='||extract(epoch from (public.export_commercial_report('$org','$client')->>'as_of')::timestamptz)::text;"
race "$owner" "$admin" "$enable" "$stamp"
released=$(grep -oE 'release_marker=[0-9]+[.][0-9]+' "$scratch/a.log" | tail -1 | cut -d= -f2)
observed=$(grep -oE 'report_marker=[0-9]+[.][0-9]+' "$scratch/b.log" | tail -1 | cut -d= -f2)
[[ "$released" =~ ^[0-9]+[.][0-9]+$ && "$observed" =~ ^[0-9]+[.][0-9]+$ ]] || exit 1
[[ $("${db[@]}" -Atc "select $observed >= $released") == t ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and entity_type='commercial_simulation_report'") == 2 ]]
echo "F22.04 concurrent export, observation after locks, disabled module and suspended manager passed"
