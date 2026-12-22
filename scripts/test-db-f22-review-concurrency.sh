#!/usr/bin/env bash
set -euo pipefail
: "${DATABASE_URL:?Set DATABASE_URL to a disposable database}"
[[ "${ALLOW_DISPOSABLE_DB_TEST:-}" == "1" ]] || exit 1
db=(psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -q)
shim=$("${db[@]}" -Atc "select coalesce((select prosrc like '%request.jwt.claim.sub%' from pg_proc where oid=to_regprocedure('auth.uid()')) and exists(select 1 from pg_roles where rolname='authenticated' and not rolcanlogin),false)")
[[ "$shim" == t ]] || exit 1
fixture=$("${db[@]}" -Atf tests/sql/f22_review_concurrency_fixture.sql | tail -1)
IFS='|' read -r org client reference proposal <<<"$fixture"
for id in "$org" "$client" "$reference" "$proposal"; do [[ "$id" =~ ^[0-9a-f-]{36}$ ]] || exit 1; done
owner=00000000-0000-4000-8000-000000003691
admin=00000000-0000-4000-8000-000000003693
scratch=$(mktemp -d)
trap 'rm -f "$scratch/a.log" "$scratch/b.log"; rmdir "$scratch"' EXIT
race() {
 local actorA="$1" actorB="$2" opA="$3" opB="$4" isolationB="${5:-read committed}" pid ready=0
 (
  PGAPPNAME=f22-review-race-a "${db[@]}" >"$scratch/a.log" 2>&1 <<SQL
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
  exit when exists(select 1 from pg_stat_activity where application_name='f22-review-race-b' and wait_event_type='Lock' and pg_backend_pid()=any(pg_blocking_pids(pid)));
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
  if [[ $("${db[@]}" -Atc "select exists(select 1 from pg_stat_activity where application_name='f22-review-race-a' and query like '%B never waited%' and state='active')") == t ]]; then ready=1; break; fi
  sleep 0.1
 done
 [[ "$ready" == 1 ]] || { wait "$pid" || true; cat "$scratch/a.log"; exit 1; }
 PGAPPNAME=f22-review-race-b "${db[@]}" >"$scratch/b.log" 2>&1 <<SQL || { cat "$scratch/b.log"; wait "$pid" || true; exit 1; }
begin isolation level $isolationB;
set local statement_timeout='30s';
set local role authenticated;
select set_config('request.jwt.claim.sub','$actorB',true);
$opB
commit;
SQL
 wait "$pid" || { cat "$scratch/a.log"; exit 1; }
}
# Same review receipt is produced once despite simultaneous requests.
request=93000000-0000-4000-8000-000000003691
review="select public.decide_commercial_proposal('$org','$client','$proposal',1,1,'reviewed','$request');"
race "$admin" "$admin" "set local role authenticated; $review" "$review"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.commercial_proposal_decisions where proposal_id='$proposal' and step=1") == 1 ]]
# Suspension of reviewer wins before the authorization can be recorded.
deny="do \$\$ begin begin perform public.decide_commercial_proposal('$org','$client','$proposal',1,2,'authorized_internal',gen_random_uuid());raise exception 'Authorization after suspension';exception when insufficient_privilege then null;end;end \$\$;"
race "$owner" "$owner" "update public.organization_members set status='suspended' where organization_id='$org' and user_id='$admin';" "$deny"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.commercial_proposal_decisions where proposal_id='$proposal' and step=2") == 0 ]]
"${db[@]}" -c "update public.organization_members set status='active' where organization_id='$org' and user_id='$admin';"
# Identical authorization replay has exactly one audit and decision.
request2=93000000-0000-4000-8000-000000003692
authorize="select public.decide_commercial_proposal('$org','$client','$proposal',1,2,'authorized_internal','$request2');"
# Reviewer is still active, but the authorization must wait on the reviewer lock.
race "$owner" "$owner" "update public.organization_members set status='active' where organization_id='$org' and user_id='$admin';" "$authorize"
marker=$(grep -oE 'release_marker=[0-9]+[.][0-9]+' "$scratch/a.log" | tail -1 | cut -d= -f2)
[[ "$marker" =~ ^[0-9]+[.][0-9]+$ ]] || exit 1
[[ $("${db[@]}" -Atc "select extract(epoch from created_at)>=$marker from sv_private.commercial_proposal_decisions where proposal_id='$proposal' and step=2") == t ]]
race "$owner" "$owner" "set local role authenticated; $authorize" "$authorize"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.commercial_proposal_decisions where proposal_id='$proposal' and step=2") == 1 ]]
# A newer version wins before a stale repeatable-read reviewer acquires the head.
"${db[@]}" -c "begin; set local role authenticated; select set_config('request.jwt.claim.sub','$owner',true); select public.revise_commercial_proposal('$org','$client','$proposal',1,2,200,'MXN','month',((clock_timestamp() at time zone 'UTC')::date+30),gen_random_uuid()); commit;"
revise="set local role authenticated; select public.revise_commercial_proposal('$org','$client','$proposal',2,3,300,'MXN','month',((clock_timestamp() at time zone 'UTC')::date+30),gen_random_uuid());"
stale="do \$\$ begin begin perform public.decide_commercial_proposal('$org','$client','$proposal',2,1,'reviewed',gen_random_uuid());raise exception 'Stale review accepted';exception when serialization_failure then null;end;end \$\$;"
race "$owner" "$admin" "$revise" "$stale" "repeatable read"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.commercial_proposal_decisions where proposal_id='$proposal' and version>1") == 0 ]]
# Retiring service wins before review can lock reference.
retire="set local role authenticated; select public.retire_commercial_service_reference('$org','$client','$reference');"
deny3="do \$\$ begin begin perform public.decide_commercial_proposal('$org','$client','$proposal',3,1,'reviewed',gen_random_uuid());raise exception 'Review after retirement';exception when insufficient_privilege then null;end;end \$\$;"
race "$owner" "$admin" "$retire" "$deny3"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.commercial_proposal_decisions where proposal_id='$proposal'") == 2 ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and entity_type='commercial_proposal' and action in ('reviewed','authorized_internal')") == 2 ]]
echo "F22.03 concurrent decision replay, reviewer suspension, supersession and retirement passed"
