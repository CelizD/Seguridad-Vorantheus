#!/usr/bin/env bash
set -euo pipefail
: "${DATABASE_URL:?Set DATABASE_URL to a disposable database}"
[[ "${ALLOW_DISPOSABLE_DB_TEST:-}" == "1" ]] || exit 1
db=(psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -q)
shim=$("${db[@]}" -Atc "select coalesce((select prosrc like '%request.jwt.claim.sub%' from pg_proc where oid=to_regprocedure('auth.uid()')) and exists(select 1 from pg_roles where rolname='authenticated' and not rolcanlogin),false)")
[[ "$shim" == t ]] || exit 1
fixture=$("${db[@]}" -Atf tests/sql/f11_concurrency_fixture.sql | tail -1)
IFS='|' read -r org site shift other_shift prereg ref other_ref other_prereg other_inv <<< "$fixture"
for id in "$org" "$site" "$shift" "$other_shift" "$prereg" "$ref" "$other_ref" "$other_prereg" "$other_inv"; do [[ "$id" =~ ^[0-9a-f-]{36}$ ]] || exit 1; done
owner=00000000-0000-4000-8000-000000000791
guard=00000000-0000-4000-8000-000000000793
other_guard=00000000-0000-4000-8000-000000000794
scratch=$(mktemp -d)
trap 'rm -f "$scratch/a.log" "$scratch/b.log"; rmdir "$scratch"' EXIT
race() {
 local actorA="$1" actorB="$2" opA="$3" opB="$4" pid ready=0
 (
  PGAPPNAME=f11-race-a "${db[@]}" >"$scratch/a.log" 2>&1 <<SQL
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
  exit when exists(select 1 from pg_stat_activity where application_name='f11-race-b' and wait_event_type='Lock' and pg_backend_pid()=any(pg_blocking_pids(pid)));
  if clock_timestamp()>deadline then raise exception 'B never waited';end if;
  perform pg_sleep(0.05);
 end loop;
end \$barrier\$;
commit;
SQL
 ) &
 pid=$!
 for _ in {1..100}; do
  if [[ $("${db[@]}" -Atc "select exists(select 1 from pg_stat_activity where application_name='f11-race-a' and query like '%B never waited%' and state='active')") == t ]]; then ready=1; break; fi
  sleep 0.1
 done
 [[ "$ready" == 1 ]] || { wait "$pid" || true; cat "$scratch/a.log"; exit 1; }
 PGAPPNAME=f11-race-b "${db[@]}" >"$scratch/b.log" 2>&1 <<SQL || { cat "$scratch/b.log"; wait "$pid" || true; exit 1; }
begin;
set local statement_timeout='30s';
set local role authenticated;
select set_config('request.jwt.claim.sub','$actorB',true);
$opB
commit;
SQL
 wait "$pid" || { cat "$scratch/a.log"; exit 1; }
}
race "$guard" "$guard" "do \$\$ begin if public.confirm_visitor_arrival('$org','$shift','$ref',gen_random_uuid(),true) is null then raise exception 'First arrival failed';end if;end \$\$;" "do \$\$ begin if public.confirm_visitor_arrival('$org','$shift','$ref',gen_random_uuid(),true) is not null then raise exception 'Duplicate arrival';end if;end \$\$;"
race "$owner" "$other_guard" "select public.revoke_visitor_invitation('$org','$site','$other_prereg','$other_inv');" "do \$\$ begin if public.confirm_visitor_arrival('$org','$other_shift','$other_ref',gen_random_uuid(),true) is not null then raise exception 'Revoked arrival';end if;end \$\$;"
[[ $("${db[@]}" -Atc "select count(*) from sv_private.visitor_visits where preregistration_id='$prereg'") == 1 ]]
[[ $("${db[@]}" -Atc "select count(*) from sv_private.visitor_visits where preregistration_id='$other_prereg'") == 0 ]]
echo "F11.03 concurrent arrival / revocation checks passed"
