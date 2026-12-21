#!/usr/bin/env bash
set -euo pipefail
: "${DATABASE_URL:?Set DATABASE_URL to a disposable database}"
[[ "${ALLOW_DISPOSABLE_DB_TEST:-}" == "1" ]] || exit 1
db=(psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -q)
shim=$("${db[@]}" -Atc "select coalesce((select prosrc like '%request.jwt.claim.sub%' from pg_proc where oid=to_regprocedure('auth.uid()')) and exists(select 1 from pg_roles where rolname='authenticated' and not rolcanlogin),false)")
[[ "$shim" == t ]] || exit 1
fixture=$("${db[@]}" -Atf tests/sql/communication_messages_fixture.sql | tail -1)
IFS='|' read -r org site first second dup <<< "$fixture"
for id in "$org" "$site" "$first" "$second" "$dup"; do [[ "$id" =~ ^[0-9a-f-]{36}$ ]] || exit 1; done
owner=00000000-0000-4000-8000-000000001291
guard=00000000-0000-4000-8000-000000001293
other_guard=00000000-0000-4000-8000-000000001294
supervisor=00000000-0000-4000-8000-000000001295
scratch=$(mktemp -d)
trap 'rm -f "$scratch/a.log" "$scratch/b.log"; rmdir "$scratch"' EXIT
race() {
 local actorA="$1" actorB="$2" opA="$3" opB="$4" isolationB="${5:-read committed}" pid ready=0
 (
  PGAPPNAME=f14-msg-race-a "${db[@]}" >"$scratch/a.log" 2>&1 <<SQL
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
  exit when exists(select 1 from pg_stat_activity where application_name='f14-msg-race-b' and wait_event_type='Lock' and pg_backend_pid()=any(pg_blocking_pids(pid)));
  if clock_timestamp()>deadline then raise exception 'B never waited';end if;
  perform pg_sleep(0.05);
 end loop;
end \$barrier\$;
commit;
SQL
 ) &
 pid=$!
 for _ in {1..100}; do
  if [[ $("${db[@]}" -Atc "select exists(select 1 from pg_stat_activity where application_name='f14-msg-race-a' and query like '%B never waited%' and state='active')") == t ]]; then ready=1; break; fi
  sleep 0.1
 done
 [[ "$ready" == 1 ]] || { wait "$pid" || true; cat "$scratch/a.log"; exit 1; }
 PGAPPNAME=f14-msg-race-b "${db[@]}" >"$scratch/b.log" 2>&1 <<SQL || { cat "$scratch/b.log"; wait "$pid" || true; exit 1; }
begin isolation level $isolationB;
set local statement_timeout='30s';
set local role authenticated;
select set_config('request.jwt.claim.sub','$actorB',true);
$opB
commit;
SQL
 wait "$pid" || { cat "$scratch/a.log"; exit 1; }
}
# Archival committed before a waiting sender: forbidden or serialization failure.
race "$owner" "$guard" "select public.archive_communication_channel('$org','$site','$first');" "do \$\$ begin begin perform public.post_communication_message('$org','$site','$first',gen_random_uuid(),'Blocked synthetic');raise exception 'Posted archived channel';exception when serialization_failure or insufficient_privilege then null;end;end \$\$;" "repeatable read"
# A stored message may precede archival, which must wait for the sender.
race "$guard" "$owner" "select public.post_communication_message('$org','$site','$second',gen_random_uuid(),'Before archival');" "select public.archive_communication_channel('$org','$site','$second');"
req=00000000-0000-4000-8000-000000001297
# Duplicate concurrent request must result in one persisted message and audit.
race "$guard" "$guard" "select public.post_communication_message('$org','$site','$dup','$req','Retry synthetic');" "select public.post_communication_message('$org','$site','$dup','$req','Retry synthetic');"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.communication_messages where channel_id='$first'") == 0 ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.communication_messages where channel_id='$second'") == 1 ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.communication_channels where id in ('$first','$second') and archived_at is not null") == 2 ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.communication_messages where channel_id='$dup' and request_id='$req'") == 1 ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and entity_type='communication_message' and action='post'") == 2 ]]
echo "F14.02 concurrent archive, post and idempotent retry passed"
