#!/usr/bin/env bash
set -euo pipefail
: "${DATABASE_URL:?Set DATABASE_URL to a disposable database}"
[[ "${ALLOW_DISPOSABLE_DB_TEST:-}" == "1" ]] || exit 1
db=(psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -q)
shim=$("${db[@]}" -Atc "select coalesce((select prosrc like '%request.jwt.claim.sub%' from pg_proc where oid=to_regprocedure('auth.uid()')) and exists(select 1 from pg_roles where rolname='authenticated' and not rolcanlogin),false)")
[[ "$shim" == t ]] || exit 1
fixture=$("${db[@]}" -Atf tests/sql/communication_receipts_fixture.sql | tail -1)
IFS='|' read -r org site first second dup mid1 mid2 mid3 <<< "$fixture"
for id in "$org" "$site" "$first" "$second" "$dup" "$mid1" "$mid2" "$mid3"; do [[ "$id" =~ ^[0-9a-f-]{36}$ ]] || exit 1; done
owner=00000000-0000-4000-8000-000000001391
guard=00000000-0000-4000-8000-000000001393
other_guard=00000000-0000-4000-8000-000000001394
supervisor=00000000-0000-4000-8000-000000001395
scratch=$(mktemp -d)
trap 'rm -f "$scratch/a.log" "$scratch/b.log"; rmdir "$scratch"' EXIT
race() {
 local actorA="$1" actorB="$2" opA="$3" opB="$4" isolationB="${5:-read committed}" pid ready=0
 (
  PGAPPNAME=f14-read-race-a "${db[@]}" >"$scratch/a.log" 2>&1 <<SQL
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
  exit when exists(select 1 from pg_stat_activity where application_name='f14-read-race-b' and wait_event_type='Lock' and pg_backend_pid()=any(pg_blocking_pids(pid)));
  if clock_timestamp()>deadline then raise exception 'B never waited';end if;
  perform pg_sleep(0.05);
 end loop;
end \$barrier\$;
commit;
SQL
 ) &
 pid=$!
 for _ in {1..100}; do
  if [[ $("${db[@]}" -Atc "select exists(select 1 from pg_stat_activity where application_name='f14-read-race-a' and query like '%B never waited%' and state='active')") == t ]]; then ready=1; break; fi
  sleep 0.1
 done
 [[ "$ready" == 1 ]] || { wait "$pid" || true; cat "$scratch/a.log"; exit 1; }
 PGAPPNAME=f14-read-race-b "${db[@]}" >"$scratch/b.log" 2>&1 <<SQL || { cat "$scratch/b.log"; wait "$pid" || true; exit 1; }
begin isolation level $isolationB;
set local statement_timeout='30s';
set local role authenticated;
select set_config('request.jwt.claim.sub','$actorB',true);
$opB
commit;
SQL
 wait "$pid" || { cat "$scratch/a.log"; exit 1; }
}
race "$owner" "$guard" "select public.archive_communication_channel('$org','$site','$first');" "do \$\$ begin begin perform public.acknowledge_communication_read('$org','$site','$first','$mid1',true);raise exception 'Ack archived channel';exception when serialization_failure or insufficient_privilege then null;end;end \$\$;" "repeatable read"
race "$guard" "$owner" "select public.acknowledge_communication_read('$org','$site','$second','$mid2',true);" "select public.archive_communication_channel('$org','$site','$second');"
race "$guard" "$guard" "select public.acknowledge_communication_read('$org','$site','$dup','$mid3',true);" "select public.acknowledge_communication_read('$org','$site','$dup','$mid3',true);"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.communication_read_receipts where message_id='$mid1'") == 0 ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.communication_read_receipts where message_id='$mid2'") == 1 ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.communication_channels where id in ('$first','$second') and archived_at is not null") == 2 ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.communication_read_receipts where message_id='$mid3' and reader_user_id='$guard'") == 1 ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and entity_type='communication_read_receipt' and action='acknowledge_read'") == 2 ]]
echo "F14.03 concurrent archive, acknowledgment and idempotent retry passed"
