#!/usr/bin/env bash
set -euo pipefail
: "${DATABASE_URL:?Set DATABASE_URL to a disposable database}"
[[ "${ALLOW_DISPOSABLE_DB_TEST:-}" == "1" ]] || exit 1
db=(psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -q)
shim=$("${db[@]}" -Atc "select coalesce((select prosrc like '%request.jwt.claim.sub%' from pg_proc where oid=to_regprocedure('auth.uid()')) and exists(select 1 from pg_roles where rolname='authenticated' and not rolcanlogin),false)")
[[ "$shim" == t ]] || exit 1
fixture=$("${db[@]}" -Atf tests/sql/f16_concurrency_fixture.sql | tail -1)
IFS='|' read -r org dup arch stale <<< "$fixture"
for id in "$org" "$dup" "$arch" "$stale"; do [[ "$id" =~ ^[0-9a-f-]{36}$ ]] || exit 1; done
owner=00000000-0000-4000-8000-000000001691
site=92000000-0000-4000-8000-000000001691
site2=92000000-0000-4000-8000-000000001692
site3=92000000-0000-4000-8000-000000001693
scratch=$(mktemp -d)
trap 'rm -f "$scratch/a.log" "$scratch/b.log"; rmdir "$scratch"' EXIT
race() {
 local actorA="$1" actorB="$2" opA="$3" opB="$4" isolationB="${5:-read committed}" pid ready=0
 (
  PGAPPNAME=f16-integral-race-a "${db[@]}" >"$scratch/a.log" 2>&1 <<SQL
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
  exit when exists(select 1 from pg_stat_activity where application_name='f16-integral-race-b' and wait_event_type='Lock' and pg_backend_pid()=any(pg_blocking_pids(pid)));
  if clock_timestamp()>deadline then raise exception 'B never waited';end if;
  perform pg_sleep(0.05);
 end loop;
end \$barrier\$;
commit;
SQL
 ) &
 pid=$!
 for _ in {1..100}; do
  if [[ $("${db[@]}" -Atc "select exists(select 1 from pg_stat_activity where application_name='f16-integral-race-a' and query like '%B never waited%' and state='active')") == t ]]; then ready=1; break; fi
  sleep 0.1
 done
 [[ "$ready" == 1 ]] || { wait "$pid" || true; cat "$scratch/a.log"; exit 1; }
 PGAPPNAME=f16-integral-race-b "${db[@]}" >"$scratch/b.log" 2>&1 <<SQL || { cat "$scratch/b.log"; wait "$pid" || true; exit 1; }
begin isolation level $isolationB;
set local statement_timeout='30s';
set local role authenticated;
select set_config('request.jwt.claim.sub','$actorB',true);
$opB
commit;
SQL
 wait "$pid" || { cat "$scratch/a.log"; exit 1; }
}
req=90000000-0000-4000-8000-000000001699
# Identical requests produce one receipt and one audit event.
race "$owner" "$owner" "select public.reconcile_integration_draft('$org','$site','$dup','$req','[]');" "select public.reconcile_integration_draft('$org','$site','$dup','$req','[]');"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.integration_reconciliations where draft_id='$dup'") == 1 ]]
# Archival wins against a blocked reconciliation.
race "$owner" "$owner" "select public.archive_integration_draft('$org','$site2','$arch');" "do \$\$ begin begin perform public.reconcile_integration_draft('$org','$site2','$arch',gen_random_uuid(),'[]');raise exception 'Post-archive reconciliation';exception when insufficient_privilege then null;end;end \$\$;"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.integration_reconciliations where draft_id='$arch'") == 0 ]]
# A stale snapshot must not archive over the newly inserted receipt.
race "$owner" "$owner" "select public.reconcile_integration_draft('$org','$site3','$stale',gen_random_uuid(),'[]');" "do \$\$ begin begin perform public.archive_integration_draft('$org','$site3','$stale');raise exception 'Stale archive';exception when serialization_failure then null;end;end \$\$;" "repeatable read"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.integration_drafts where id='$stale' and archived_at is null and last_activity_at is not null") == 1 ]]
"${db[@]}" <<SQL
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub','$owner',true);
select public.archive_integration_draft('$org','$site3','$stale');
commit;
SQL
[[ $("${db[@]}" -Atc "select count(*) from sv_private.integration_drafts where id='$stale' and archived_at>=last_activity_at") == 1 ]]
# Revocation of equipment wins against a blocked evaluator.
race "$owner" "$owner" "update public.organization_modules set enabled=false where organization_id='$org' and module_key='equipment';" "do \$\$ begin begin perform public.reconcile_integration_draft('$org','$site','$dup',gen_random_uuid(),'[]');raise exception 'Revoked reconciliation';exception when insufficient_privilege then null;end;end \$\$;"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.integration_reconciliations where organization_id='$org'") == 2 ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and entity_type='integration_reconciliation'") == 2 ]]
echo "F16.05 duplicate reconciliation, archive serialization and source revocation passed"
