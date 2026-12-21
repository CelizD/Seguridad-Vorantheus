#!/usr/bin/env bash
set -euo pipefail
: "${DATABASE_URL:?Set DATABASE_URL to a disposable database}"
[[ "${ALLOW_DISPOSABLE_DB_TEST:-}" == "1" ]] || exit 1
db=(psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -q)
shim=$("${db[@]}" -Atc "select coalesce((select prosrc like '%request.jwt.claim.sub%' from pg_proc where oid=to_regprocedure('auth.uid()')) and exists(select 1 from pg_roles where rolname='authenticated' and not rolcanlogin),false)")
[[ "$shim" == t ]] || exit 1
fixture=$("${db[@]}" -Atf tests/sql/f12_access_fixture.sql | tail -1)
IFS='|' read -r org site shift relief visit manual <<< "$fixture"
for id in "$org" "$site" "$shift" "$relief" "$visit" "$manual"; do [[ "$id" =~ ^[0-9a-f-]{36}$ ]] || exit 1; done
owner=00000000-0000-4000-8000-000000000991
guard=00000000-0000-4000-8000-000000000993
other_guard=00000000-0000-4000-8000-000000000994
supervisor=00000000-0000-4000-8000-000000000995
scratch=$(mktemp -d)
trap 'rm -f "$scratch/a.log" "$scratch/b.log"; rmdir "$scratch"' EXIT
race() {
 local actorA="$1" actorB="$2" opA="$3" opB="$4" isolationB="${5:-read committed}" pid ready=0
 (
  PGAPPNAME=f12-access-race-a "${db[@]}" >"$scratch/a.log" 2>&1 <<SQL
begin;
set local statement_timeout='30s';
set local role authenticated;
select set_config('request.jwt.claim.sub','$actorA',true);
$opA
reset role;
do \$barrier\$
declare deadline timestamptz:=clock_timestamp()+interval '15 seconds';
begin
 loop
  perform pg_stat_clear_snapshot();
  exit when exists(select 1 from pg_stat_activity where application_name='f12-access-race-b' and wait_event_type='Lock' and pg_backend_pid()=any(pg_blocking_pids(pid)));
  if clock_timestamp()>deadline then raise exception 'B never waited';end if;
  perform pg_sleep(0.05);
 end loop;
end \$barrier\$;
commit;
SQL
 ) &
 pid=$!
 for _ in {1..100}; do
  if [[ $("${db[@]}" -Atc "select exists(select 1 from pg_stat_activity where application_name='f12-access-race-a' and query like '%B never waited%' and state='active')") == t ]]; then ready=1; break; fi
  sleep 0.1
 done
 [[ "$ready" == 1 ]] || { wait "$pid" || true; cat "$scratch/a.log"; exit 1; }
 PGAPPNAME=f12-access-race-b "${db[@]}" >"$scratch/b.log" 2>&1 <<SQL || { cat "$scratch/b.log"; wait "$pid" || true; exit 1; }
begin isolation level $isolationB;
set local statement_timeout='30s';
set local role authenticated;
select set_config('request.jwt.claim.sub','$actorB',true);
$opB
commit;
SQL
 wait "$pid" || { cat "$scratch/a.log"; exit 1; }
}
# Two operators try to link the same visit to different active vehicles.
race "$guard" "$supervisor" "select public.register_vehicle_entry_linked('$org','$shift',gen_random_uuid(),'LNK1','MX','BC',true,'$visit');" "do \$\$ begin begin perform public.register_vehicle_entry_linked('$org','$relief',gen_random_uuid(),'LNK2','MX','BC',true,'$visit');raise exception 'Duplicate visitor link';exception when object_not_in_prerequisite_state then null;end;end \$\$;"
# A person's departure wins; the other operator must reject the stale confirmation.
race "$guard" "$supervisor" "select public.register_visitor_exit('$org','$shift','$manual',gen_random_uuid());" "do \$\$ begin begin perform public.register_vehicle_entry_linked('$org','$relief',gen_random_uuid(),'LNK3','MX','BC',true,'$manual');raise exception 'Departed visitor linked';exception when object_not_in_prerequisite_state then null;end;end \$\$;"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.vehicle_movements where visitor_visit_id='$visit' and exited_at is null") == 1 ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.vehicle_movements where visitor_visit_id='$manual'") == 0 ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and entity_type='vehicle_movement' and action='entry'") == 1 ]]
echo "F12.03 two concurrent visitor linkage checks passed"
