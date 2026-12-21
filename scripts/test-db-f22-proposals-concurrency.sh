#!/usr/bin/env bash
set -euo pipefail
: "${DATABASE_URL:?Set DATABASE_URL to a disposable database}"
[[ "${ALLOW_DISPOSABLE_DB_TEST:-}" == "1" ]] || exit 1
db=(psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -q)
shim=$("${db[@]}" -Atc "select coalesce((select prosrc like '%request.jwt.claim.sub%' from pg_proc where oid=to_regprocedure('auth.uid()')) and exists(select 1 from pg_roles where rolname='authenticated' and not rolcanlogin),false)")
[[ "$shim" == t ]] || exit 1
fixture=$("${db[@]}" -Atf tests/sql/f22_proposal_concurrency_fixture.sql | tail -1)
IFS='|' read -r org client reference proposal <<<"$fixture"
for id in "$org" "$client" "$reference" "$proposal"; do [[ "$id" =~ ^[0-9a-f-]{36}$ ]] || exit 1; done
owner=00000000-0000-4000-8000-000000003591
admin=00000000-0000-4000-8000-000000003593
scratch=$(mktemp -d)
trap 'rm -f "$scratch/a.log" "$scratch/b.log"; rmdir "$scratch"' EXIT
race() {
 local actorA="$1" actorB="$2" opA="$3" opB="$4" isolationB="${5:-read committed}" pid ready=0
 (
  PGAPPNAME=f22-draft-race-a "${db[@]}" >"$scratch/a.log" 2>&1 <<SQL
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
  exit when exists(select 1 from pg_stat_activity where application_name='f22-draft-race-b' and wait_event_type='Lock' and pg_backend_pid()=any(pg_blocking_pids(pid)));
  if clock_timestamp()>deadline then raise exception 'B never waited';end if;
  perform pg_sleep(0.05);
 end loop;
end \$barrier\$;
commit;
SQL
 ) &
 pid=$!
 for _ in {1..100}; do
  if [[ $("${db[@]}" -Atc "select exists(select 1 from pg_stat_activity where application_name='f22-draft-race-a' and query like '%B never waited%' and state='active')") == t ]]; then ready=1; break; fi
  sleep 0.1
 done
 [[ "$ready" == 1 ]] || { wait "$pid" || true; cat "$scratch/a.log"; exit 1; }
 PGAPPNAME=f22-draft-race-b "${db[@]}" >"$scratch/b.log" 2>&1 <<SQL || { cat "$scratch/b.log"; wait "$pid" || true; exit 1; }
begin isolation level $isolationB;
set local statement_timeout='30s';
set local role authenticated;
select set_config('request.jwt.claim.sub','$actorB',true);
$opB
commit;
SQL
 wait "$pid" || { cat "$scratch/a.log"; exit 1; }
}
# The same create receipt is returned by both sessions.
request=93000000-0000-4000-8000-000000003591
create="select public.create_commercial_proposal('$org','$client','$reference','DRAFT-02',2,100,'MXN','month','2027-06-01','$request');"
race "$owner" "$owner" "set local role authenticated; $create" "$create"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.commercial_proposals where organization_id='$org'") == 2 ]]
# A competing edit from the same expected version must lose.
revise="select public.revise_commercial_proposal('$org','$client','$proposal',1,2,200,'MXN','month','2027-06-01',gen_random_uuid());"
stale="do \$\$ begin begin perform public.revise_commercial_proposal('$org','$client','$proposal',1,3,300,'MXN','month','2027-06-01',gen_random_uuid());raise exception 'Stale edit accepted';exception when serialization_failure then null;end;end \$\$;"
race "$owner" "$admin" "set local role authenticated; $revise" "$stale"
# Exact retry of a revision must not append another version or audit.
request2=93000000-0000-4000-8000-000000003592
revise2="select public.revise_commercial_proposal('$org','$client','$proposal',2,3,300,'MXN','month','2027-06-01','$request2');"
race "$owner" "$owner" "set local role authenticated; $revise2" "$revise2"
[[ $("${db[@]}" -Atc "select current_version from sv_private.commercial_proposals where id='$proposal'") == 3 ]]
# Retirement wins before a proposed new version can acquire the reference lock.
retire="set local role authenticated; select public.retire_commercial_service_reference('$org','$client','$reference');"
deny="do \$\$ begin begin perform public.revise_commercial_proposal('$org','$client','$proposal',3,4,400,'MXN','month','2027-06-01',gen_random_uuid());raise exception 'Revision after retirement';exception when insufficient_privilege then null;end;end \$\$;"
race "$owner" "$admin" "$retire" "$deny"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.commercial_proposal_versions where proposal_id='$proposal'") == 3 ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and entity_type='commercial_proposal' and action='create'") == 2 ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and entity_type='commercial_proposal' and action='revise'") == 2 ]]
echo "F22.02 concurrent create/revision replay, stale edit and retirement passed"
