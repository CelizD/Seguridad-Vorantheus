#!/usr/bin/env bash
set -euo pipefail
: "${DATABASE_URL:?Set DATABASE_URL to a disposable database}"
[[ "${ALLOW_DISPOSABLE_DB_TEST:-}" == "1" ]] || exit 1
db=(psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -q)
shim=$("${db[@]}" -Atc "select coalesce((select prosrc like '%request.jwt.claim.sub%' from pg_proc where oid=to_regprocedure('auth.uid()')) and exists(select 1 from pg_roles where rolname='authenticated' and not rolcanlogin),false)")
[[ "$shim" == t ]] || exit 1
fixture=$("${db[@]}" -Atf tests/sql/f22_integrity_concurrency_fixture.sql | tail -1)
IFS='|' read -r org client reference proposal <<<"$fixture"
for id in "$org" "$client" "$reference" "$proposal"; do [[ "$id" =~ ^[0-9a-f-]{36}$ ]] || exit 1; done
owner=00000000-0000-4000-8000-000000003891
admin=00000000-0000-4000-8000-000000003893
scratch=$(mktemp -d)
trap 'rm -f "$scratch/a.log" "$scratch/b.log"; rmdir "$scratch"' EXIT
race() {
 local actorA="$1" actorB="$2" opA="$3" opB="$4" isolationB="${5:-read committed}" pid ready=0
 (
  PGAPPNAME=f22-integrity-race-a "${db[@]}" >"$scratch/a.log" 2>&1 <<SQL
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
  exit when exists(select 1 from pg_stat_activity where application_name='f22-integrity-race-b' and wait_event_type='Lock' and pg_backend_pid()=any(pg_blocking_pids(pid)));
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
  if [[ $("${db[@]}" -Atc "select exists(select 1 from pg_stat_activity where application_name='f22-integrity-race-a' and query like '%B never waited%' and state='active')") == t ]]; then ready=1; break; fi
  sleep 0.1
 done
 [[ "$ready" == 1 ]] || { wait "$pid" || true; cat "$scratch/a.log"; exit 1; }
 PGAPPNAME=f22-integrity-race-b "${db[@]}" >"$scratch/b.log" 2>&1 <<SQL || { cat "$scratch/b.log"; wait "$pid" || true; exit 1; }
begin isolation level $isolationB;
set local statement_timeout='30s';
set local role authenticated;
select set_config('request.jwt.claim.sub','$actorB',true);
$opB
commit;
SQL
 wait "$pid" || { cat "$scratch/a.log"; exit 1; }
}
# Raw internal insertion must acquire the same locks as the public RPC.
# Reset role only inside this synthetic, disposable database regression.
stale="reset role; do \$\$ begin begin insert into sv_private.commercial_proposal_decisions(organization_id,client_id,proposal_id,version,step,decision,actor_id,request_id) values('$org','$client','$proposal',1,1,'reviewed','$admin',gen_random_uuid());raise exception 'Stale direct insert';exception when serialization_failure then null;end;end \$\$;"
revision="set local role authenticated; select public.revise_commercial_proposal('$org','$client','$proposal',1,2,100,'MXN','month',((clock_timestamp() at time zone 'UTC')::date+30),gen_random_uuid());"
race "$owner" "$admin" "$revision" "$stale"
retired="reset role; do \$\$ begin begin insert into sv_private.commercial_proposal_decisions(organization_id,client_id,proposal_id,version,step,decision,actor_id,request_id) values('$org','$client','$proposal',2,1,'reviewed','$admin',gen_random_uuid());raise exception 'Direct insert after retirement';exception when insufficient_privilege then null;end;end \$\$;"
retire="set local role authenticated; select public.retire_commercial_service_reference('$org','$client','$reference');"
race "$owner" "$admin" "$retire" "$retired"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.commercial_proposal_decisions where proposal_id='$proposal'") == 0 ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.audit_events where organization_id='$org' and entity_type='commercial_proposal' and action in ('reviewed','authorized_internal')") == 0 ]]
echo "F22.05 direct decision guard vs revision and retirement passed"
