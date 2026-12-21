#!/usr/bin/env bash
set -euo pipefail
: "${DATABASE_URL:?Set DATABASE_URL to a disposable database}"
[[ "${ALLOW_DISPOSABLE_DB_TEST:-}" == "1" ]] || exit 1
db=(psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -q)
shim=$("${db[@]}" -Atc "select coalesce((select prosrc like '%request.jwt.claim.sub%' from pg_proc where oid=to_regprocedure('auth.uid()')) and exists(select 1 from pg_roles where rolname='authenticated' and not rolcanlogin),false)")
[[ "$shim" == t ]] || exit 1
fixture=$("${db[@]}" -Atf tests/sql/f12_movements_fixture.sql | tail -1)
IFS='|' read -r org site shift other_shift relief car truck <<< "$fixture"
for id in "$org" "$site" "$shift" "$other_shift" "$relief" "$car" "$truck"; do [[ "$id" =~ ^[0-9a-f-]{36}$ ]] || exit 1; done
owner=00000000-0000-4000-8000-000000000891
guard=00000000-0000-4000-8000-000000000893
other_guard=00000000-0000-4000-8000-000000000894
supervisor=00000000-0000-4000-8000-000000000895
scratch=$(mktemp -d)
trap 'rm -f "$scratch/a.log" "$scratch/b.log"; rmdir "$scratch"' EXIT
race() {
 local actorA="$1" actorB="$2" opA="$3" opB="$4" isolationB="${5:-read committed}" pid ready=0
 (
  PGAPPNAME=f12-race-a "${db[@]}" >"$scratch/a.log" 2>&1 <<SQL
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
  exit when exists(select 1 from pg_stat_activity where application_name='f12-race-b' and wait_event_type='Lock' and pg_backend_pid()=any(pg_blocking_pids(pid)));
  if clock_timestamp()>deadline then raise exception 'B never waited';end if;
  perform pg_sleep(0.05);
 end loop;
end \$barrier\$;
commit;
SQL
 ) &
 pid=$!
 for _ in {1..100}; do
  if [[ $("${db[@]}" -Atc "select exists(select 1 from pg_stat_activity where application_name='f12-race-a' and query like '%B never waited%' and state='active')") == t ]]; then ready=1; break; fi
  sleep 0.1
 done
 [[ "$ready" == 1 ]] || { wait "$pid" || true; cat "$scratch/a.log"; exit 1; }
 PGAPPNAME=f12-race-b "${db[@]}" >"$scratch/b.log" 2>&1 <<SQL || { cat "$scratch/b.log"; wait "$pid" || true; exit 1; }
begin isolation level $isolationB;
set local statement_timeout='30s';
set local role authenticated;
select set_config('request.jwt.claim.sub','$actorB',true);
$opB
commit;
SQL
 wait "$pid" || { cat "$scratch/a.log"; exit 1; }
}
# Different actors and posts contend for the same catalog row.
race "$guard" "$other_guard" "do \$\$ begin if public.register_vehicle_entry('$org','$shift',gen_random_uuid(),'ABC123','MX','BC',true) is null then raise exception 'Entry missing';end if;end \$\$;" "do \$\$ begin begin perform public.register_vehicle_entry('$org','$other_shift',gen_random_uuid(),'ABC123','MX','BC',true);raise exception 'Duplicate across posts';exception when object_not_in_prerequisite_state then null;end;end \$\$;"
first=$("${db[@]}" -Atc "select id from sv_private.vehicle_movements where vehicle_id='$car' and exited_at is null")
[[ "$first" =~ ^[0-9a-f-]{36}$ ]]
# Concurrent departure then reentry at another post.
race "$supervisor" "$other_guard" "select public.register_vehicle_exit('$org','$relief','$first',gen_random_uuid(),true);" "do \$\$ begin if public.register_vehicle_entry('$org','$other_shift',gen_random_uuid(),'ABC123','MX','BC',true) is null then raise exception 'Reentry missing';end if;end \$\$;"
# Stale retirement must not retire an entered vehicle.
race "$guard" "$owner" "select public.register_vehicle_entry('$org','$shift',gen_random_uuid(),'XYZ456','MX','BC',true);" "do \$\$ begin begin perform public.retire_vehicle('$org','$site','$truck');raise exception 'Stale retirement';exception when serialization_failure then null;end;end \$\$;" "repeatable read"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.vehicle_movements where vehicle_id='$car'") == 2 ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.vehicle_movements where vehicle_id='$car' and exited_at is null") == 1 ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.vehicles c join sv_private.vehicle_movements m on m.id=c.open_movement_id and m.vehicle_id=c.id where c.id in ('$car','$truck') and c.retired_at is null and m.exited_at is null") == 2 ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and entity_type='vehicle_movement'") == 4 ]]
echo "F12.02 three vehicle movement concurrency checks passed"
