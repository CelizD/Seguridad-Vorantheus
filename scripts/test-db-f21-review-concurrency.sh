#!/usr/bin/env bash
set -euo pipefail
: "${DATABASE_URL:?Set DATABASE_URL to a disposable database}"
[[ "${ALLOW_DISPOSABLE_DB_TEST:-}" == "1" ]] || exit 1
db=(psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -q)
shim=$("${db[@]}" -Atc "select coalesce((select prosrc like '%request.jwt.claim.sub%' from pg_proc where oid=to_regprocedure('auth.uid()')) and exists(select 1 from pg_roles where rolname='authenticated' and not rolcanlogin),false)")
[[ "$shim" == t ]] || exit 1
fixture=$("${db[@]}" -Atf tests/sql/f21_review_concurrency_fixture.sql | tail -1)
IFS='|' read -r org period revision <<<"$fixture"
for id in "$org" "$period" "$revision"; do [[ "$id" =~ ^[0-9a-f-]{36}$ ]] || exit 1; done
owner=00000000-0000-4000-8000-000000003291
admin=00000000-0000-4000-8000-000000003296
scratch=$(mktemp -d)
trap 'rm -f "$scratch/a.log" "$scratch/b.log"; rmdir "$scratch"' EXIT
race() {
 local actorA="$1" actorB="$2" opA="$3" opB="$4" isolationB="${5:-read committed}" pid ready=0
 (
  PGAPPNAME=f21-review-race-a "${db[@]}" >"$scratch/a.log" 2>&1 <<SQL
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
  exit when exists(select 1 from pg_stat_activity where application_name='f21-review-race-b' and wait_event_type='Lock' and pg_backend_pid()=any(pg_blocking_pids(pid)));
  if clock_timestamp()>deadline then raise exception 'B never waited';end if;
  perform pg_sleep(0.05);
 end loop;
end \$barrier\$;
commit;
SQL
 ) &
 pid=$!
 for _ in {1..100}; do
  if [[ $("${db[@]}" -Atc "select exists(select 1 from pg_stat_activity where application_name='f21-review-race-a' and query like '%B never waited%' and state='active')") == t ]]; then ready=1; break; fi
  sleep 0.1
 done
 [[ "$ready" == 1 ]] || { wait "$pid" || true; cat "$scratch/a.log"; exit 1; }
 PGAPPNAME=f21-review-race-b "${db[@]}" >"$scratch/b.log" 2>&1 <<SQL || { cat "$scratch/b.log"; wait "$pid" || true; exit 1; }
begin isolation level $isolationB;
set local statement_timeout='30s';
set local role authenticated;
select set_config('request.jwt.claim.sub','$actorB',true);
$opB
commit;
SQL
 wait "$pid" || { cat "$scratch/a.log"; exit 1; }
}
# A newer version wins before a repeatable-read authorization of the old version.
createA="set local role authenticated; select public.create_prepayroll_revision('$org','$period',gen_random_uuid());"
staleB="do \$\$ begin begin perform public.decide_prepayroll_revision('$org','$period','$revision','authorized_preliminary',gen_random_uuid());raise exception 'Stale authorization accepted';exception when serialization_failure then null;end;end \$\$;"
race "$owner" "$owner" "$createA" "$staleB" "repeatable read"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.prepayroll_decisions where organization_id='$org' and decision='authorized_preliminary'") == 0 ]]
latest=$("${db[@]}" -Atc "select id from sv_private.prepayroll_revisions where organization_id='$org' and period_id='$period' order by revision desc limit 1")
[[ "$latest" =~ ^[0-9a-f-]{36}$ ]]
"${db[@]}" -c "begin; set local role authenticated; select set_config('request.jwt.claim.sub','$admin',true); select public.decide_prepayroll_revision('$org','$period','$latest','reviewed',gen_random_uuid()); commit;"
# Reviewer suspension wins while authorization waits on reviewer membership.
denyB="do \$\$ begin begin perform public.decide_prepayroll_revision('$org','$period','$latest','authorized_preliminary',gen_random_uuid());raise exception 'Revoked reviewer accepted';exception when insufficient_privilege then null;end;end \$\$;"
race "$owner" "$owner" "update public.organization_members set status='suspended' where organization_id='$org' and user_id='$admin';" "$denyB"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.prepayroll_decisions where organization_id='$org' and decision='authorized_preliminary'") == 0 ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and entity_type='prepayroll_revision' and action='authorized_preliminary'") == 0 ]]
echo "F21.03 stale repeatable read and reviewer suspension serialization passed"

# Restore reviewer and authorize the latest revision.
"${db[@]}" -c "update public.organization_members set status='active' where organization_id='$org' and user_id='$admin';"
"${db[@]}" -c "begin; set local role authenticated; select set_config('request.jwt.claim.sub','$owner',true); select public.decide_prepayroll_revision('$org','$period','$latest','authorized_preliminary',gen_random_uuid()); commit;"
# Superseding revision wins against a stale repeatable-read export.
staleExport="do \$\$ begin begin perform public.export_prepayroll_preliminary_report('$org','$period','$latest');raise exception 'Stale export accepted';exception when serialization_failure then null;end;end \$\$;"
race "$owner" "$owner" "$createA" "$staleExport" "repeatable read"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and entity_type='prepayroll_preliminary_report'") == 0 ]]
latest=$("${db[@]}" -Atc "select id from sv_private.prepayroll_revisions where organization_id='$org' and period_id='$period' order by revision desc limit 1")
[[ "$latest" =~ ^[0-9a-f-]{36}$ ]]
"${db[@]}" -c "begin; set local role authenticated; select set_config('request.jwt.claim.sub','$admin',true); select public.decide_prepayroll_revision('$org','$period','$latest','reviewed',gen_random_uuid()); select set_config('request.jwt.claim.sub','$owner',true); select public.decide_prepayroll_revision('$org','$period','$latest','authorized_preliminary',gen_random_uuid()); commit;"
# Suspension wins before a blocked exporter can obtain the manager lock.
denyExport="do \$\$ begin begin perform public.export_prepayroll_preliminary_report('$org','$period','$latest');raise exception 'Suspended exporter accepted';exception when insufficient_privilege then null;end;end \$\$;"
race "$owner" "$admin" "update public.organization_members set status='suspended' where organization_id='$org' and user_id='$admin';" "$denyExport"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and entity_type='prepayroll_preliminary_report'") == 0 ]]
"${db[@]}" -c "update public.organization_members set status='active' where organization_id='$org' and user_id='$admin';"
# Export commits before concurrent module disable; later export must be denied.
exportA="set local role authenticated; select public.export_prepayroll_preliminary_report('$org','$period','$latest');"
race "$owner" "$owner" "$exportA" "update public.organization_modules set enabled=false where organization_id='$org' and module_key='prepayroll';"
"${db[@]}" -c "begin; set local role authenticated; select set_config('request.jwt.claim.sub','$owner',true); $denyExport commit;"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and entity_type='prepayroll_preliminary_report'") == 1 ]]
echo "F21.04 stale repeatable-read export, suspension and module disable serialization passed"

# Retirement wins before export can acquire the period lock.
"${db[@]}" -c "update public.organization_modules set enabled=true where organization_id='$org' and module_key='prepayroll';"
retireA="set local role authenticated; select public.retire_prepayroll_period('$org','$period');"
race "$owner" "$owner" "$retireA" "$denyExport"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and entity_type='prepayroll_preliminary_report'") == 1 ]]
echo "F21.05 concurrent retirement prevents export"
