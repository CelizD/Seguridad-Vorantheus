#!/usr/bin/env bash
set -euo pipefail
: "${DATABASE_URL:?Set DATABASE_URL to a disposable database}"
[[ "${ALLOW_DISPOSABLE_DB_TEST:-}" == "1" ]] || exit 1
db=(psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -q)
shim=$("${db[@]}" -Atc "select coalesce((select prosrc like '%request.jwt.claim.sub%' from pg_proc where oid=to_regprocedure('auth.uid()')) and exists(select 1 from pg_roles where rolname='authenticated' and not rolcanlogin),false)")
[[ "$shim" == t ]] || exit 1
fixture=$("${db[@]}" -Atf tests/sql/f20_concurrency_fixture.sql | tail -1)
IFS='|' read -r org event <<<"$fixture"
for id in "$org" "$event"; do [[ "$id" =~ ^[0-9a-f-]{36}$ ]] || exit 1; done
owner=00000000-0000-4000-8000-000000003091
admin=00000000-0000-4000-8000-000000003096
site=92000000-0000-4000-8000-000000003091
scratch=$(mktemp -d)
trap 'rm -f "$scratch/a.log" "$scratch/b.log"; rmdir "$scratch"' EXIT
race() {
 local actorA="$1" actorB="$2" opA="$3" opB="$4" isolationB="${5:-read committed}" pid ready=0
 (
  PGAPPNAME=f20-integral-race-a "${db[@]}" >"$scratch/a.log" 2>&1 <<SQL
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
  exit when exists(select 1 from pg_stat_activity where application_name='f20-integral-race-b' and wait_event_type='Lock' and pg_backend_pid()=any(pg_blocking_pids(pid)));
  if clock_timestamp()>deadline then raise exception 'B never waited';end if;
  perform pg_sleep(0.05);
 end loop;
end \$barrier\$;
commit;
SQL
 ) &
 pid=$!
 for _ in {1..100}; do
  if [[ $("${db[@]}" -Atc "select exists(select 1 from pg_stat_activity where application_name='f20-integral-race-a' and query like '%B never waited%' and state='active')") == t ]]; then ready=1; break; fi
  sleep 0.1
 done
 [[ "$ready" == 1 ]] || { wait "$pid" || true; cat "$scratch/a.log"; exit 1; }
 PGAPPNAME=f20-integral-race-b "${db[@]}" >"$scratch/b.log" 2>&1 <<SQL || { cat "$scratch/b.log"; wait "$pid" || true; exit 1; }
begin isolation level $isolationB;
set local statement_timeout='30s';
set local role authenticated;
select set_config('request.jwt.claim.sub','$actorB',true);
$opB
commit;
SQL
 wait "$pid" || { cat "$scratch/a.log"; exit 1; }
}
# Two admins competing to review one simulated event.
reviewA="set local role authenticated; select public.advance_emergency_simulation('$org','$site','$event',gen_random_uuid(),0,'reviewed',true);"
reviewB="do \$\$ begin begin perform public.advance_emergency_simulation('$org','$site','$event',gen_random_uuid(),0,'reviewed',true);raise exception 'Double review';exception when object_not_in_prerequisite_state then null;end;end \$\$;"
race "$owner" "$admin" "$reviewA" "$reviewB"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.emergency_simulation_transitions where event_id='$event' and version=1 and actor_user_id='$owner'") == 1 ]]
# Two competing closes on the reviewed event.
closeA="set local role authenticated; select public.advance_emergency_simulation('$org','$site','$event',gen_random_uuid(),1,'closed',true);"
closeB="do \$\$ begin begin perform public.advance_emergency_simulation('$org','$site','$event',gen_random_uuid(),1,'closed',true);raise exception 'Double close';exception when object_not_in_prerequisite_state then null;end;end \$\$;"
race "$admin" "$owner" "$closeA" "$closeB"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.emergency_simulation_transitions where event_id='$event' and version=2 and actor_user_id='$admin' and state='closed'") == 1 ]]
# Suspension precedes a blocked report export.
deny="do \$\$ begin begin perform public.export_emergency_simulation_report('$org','$site',7);raise exception 'Export after suspension';exception when insufficient_privilege then null;end;end \$\$;"
race "$owner" "$admin" "update public.organization_members set status='suspended' where organization_id='$org' and user_id='$admin';" "$deny"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and entity_type='emergency_simulation_report'") == 0 ]]
"${db[@]}" -c "update public.organization_members set status='active' where organization_id='$org' and user_id='$admin';"
# Export wins before module disable: scope locks held through audit commit.
race "$admin" "$owner" "set local role authenticated; select public.export_emergency_simulation_report('$org','$site',7);" "update public.organization_modules set enabled=false where organization_id='$org' and module_key='emergencies';"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and actor_user_id='$admin' and entity_type='emergency_simulation_report' and action='export'") == 1 ]]
[[ $("${db[@]}" -Atc "select enabled from public.organization_modules where organization_id='$org' and module_key='emergencies'") == f ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.emergency_simulation_transitions where event_id='$event' and simulation_only") == 2 ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and entity_type='emergency_simulation' and action='advance'") == 2 ]]
echo "F20.05 competing reviews, competing closes, suspension and module disable serialization passed"
