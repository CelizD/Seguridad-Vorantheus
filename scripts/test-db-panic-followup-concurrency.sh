#!/usr/bin/env bash
set -euo pipefail
: "${DATABASE_URL:?Set DATABASE_URL to a disposable database}"
[[ "${ALLOW_DISPOSABLE_DB_TEST:-}" == "1" ]] || exit 1
db=(psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -q)
shim=$("${db[@]}" -Atc "select coalesce((select prosrc like '%request.jwt.claim.sub%' from pg_proc where oid=to_regprocedure('auth.uid()')) and exists(select 1 from pg_roles where rolname='authenticated' and not rolcanlogin),false)")
[[ "$shim" == t ]] || exit 1
fixture=$("${db[@]}" -Atf tests/sql/panic_drill_followups_fixture.sql | tail -1)
IFS='|' read -r org site drill self <<< "$fixture"
for id in "$org" "$site" "$drill" "$self"; do [[ "$id" =~ ^[0-9a-f-]{36}$ ]] || exit 1; done
owner=00000000-0000-4000-8000-000000001191
guard=00000000-0000-4000-8000-000000001193
other_guard=00000000-0000-4000-8000-000000001194
supervisor=00000000-0000-4000-8000-000000001195
scratch=$(mktemp -d)
trap 'rm -f "$scratch/a.log" "$scratch/b.log"; rmdir "$scratch"' EXIT
race() {
 local actorA="$1" actorB="$2" opA="$3" opB="$4" isolationB="${5:-read committed}" pid ready=0
 (
  PGAPPNAME=f13-follow-race-a "${db[@]}" >"$scratch/a.log" 2>&1 <<SQL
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
  exit when exists(select 1 from pg_stat_activity where application_name='f13-follow-race-b' and wait_event_type='Lock' and pg_backend_pid()=any(pg_blocking_pids(pid)));
  if clock_timestamp()>deadline then raise exception 'B never waited';end if;
  perform pg_sleep(0.05);
 end loop;
end \$barrier\$;
commit;
SQL
 ) &
 pid=$!
 for _ in {1..100}; do
  if [[ $("${db[@]}" -Atc "select exists(select 1 from pg_stat_activity where application_name='f13-follow-race-a' and query like '%B never waited%' and state='active')") == t ]]; then ready=1; break; fi
  sleep 0.1
 done
 [[ "$ready" == 1 ]] || { wait "$pid" || true; cat "$scratch/a.log"; exit 1; }
 PGAPPNAME=f13-follow-race-b "${db[@]}" >"$scratch/b.log" 2>&1 <<SQL || { cat "$scratch/b.log"; wait "$pid" || true; exit 1; }
begin isolation level $isolationB;
set local statement_timeout='30s';
set local role authenticated;
select set_config('request.jwt.claim.sub','$actorB',true);
$opB
commit;
SQL
 wait "$pid" || { cat "$scratch/a.log"; exit 1; }
}
monitor=00000000-0000-4000-8000-000000001196
# A committed escalation must prevent stale-snapshot closure.
race "$owner" "$supervisor" "select public.record_panic_drill_followup('$org','$site','$drill',gen_random_uuid(),'requested','supervisor','coordination','simulation',true);" "do \$\$ begin begin perform public.transition_panic_drill('$org','$site','$drill',gen_random_uuid(),'acknowledged','closed','completed','simulation',true);raise exception 'Stale closure';exception when serialization_failure or object_not_in_prerequisite_state then null;end;end \$\$;" "repeatable read"
# Reverse order: a committed closure prevents a stale-snapshot escalation.
race "$owner" "$monitor" "select public.transition_panic_drill('$org','$site','$self',gen_random_uuid(),'acknowledged','closed','completed','simulation',true);" "do \$\$ begin begin perform public.record_panic_drill_followup('$org','$site','$self',gen_random_uuid(),'requested','administration','coordination','simulation',true);raise exception 'Escalated closed drill';exception when serialization_failure or object_not_in_prerequisite_state then null;end;end \$\$;" "repeatable read"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.panic_drill_followups where drill_id='$drill' and stage='requested'") == 1 ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.panic_drill_events where drill_id='$drill' and kind='closed'") == 0 ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.panic_drill_followups where drill_id='$self'") == 0 ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.panic_drill_events where drill_id='$self' and kind='closed'") == 1 ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and entity_type='panic_drill' and action in ('escalated','closed')") == 2 ]]
echo "F13.03 concurrent escalation vs closure passed"
