#!/usr/bin/env bash
# Real independent PostgreSQL sessions; runs only after disposable test-db setup.
set -euo pipefail
: "${DATABASE_URL:?Set DATABASE_URL to a disposable test database}"
[[ "${ALLOW_DISPOSABLE_DB_TEST:-}" == "1" ]] || { echo "Disposable database required" >&2; exit 1; }
db=(psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -q)
# Require the specific CI auth shim, not a production Supabase identity function.
shim=$("${db[@]}" -Atc "select coalesce((select prosrc like '%request.jwt.claim.sub%' from pg_proc where oid=to_regprocedure('auth.uid()')) and exists(select 1 from pg_roles where rolname='authenticated' and not rolcanlogin),false)")
[[ "$shim" == "t" ]] || { echo "Missing test identity shim" >&2; exit 1; }
"${db[@]}" -f tests/sql/f08_concurrency_fixture.sql
org=$("${db[@]}" -Atc "select organization_id from sv_private.provision_approvals where approval_id='90000000-0000-4000-8000-000000000091'")
[[ "$org" =~ ^[0-9a-f-]{36}$ ]] || { echo "Unexpected organization ID" >&2; exit 1; }
asset1=$("${db[@]}" -Atc "select id from sv_private.equipment_assets where organization_id='$org'::uuid and asset_code='RACE-1'")
asset2=$("${db[@]}" -Atc "select id from sv_private.equipment_assets where organization_id='$org'::uuid and asset_code='RACE-2'")
[[ "$org" =~ ^[0-9a-f-]{36}$ && "$asset1" =~ ^[0-9a-f-]{36}$ && "$asset2" =~ ^[0-9a-f-]{36}$ ]] || { echo "Unexpected fixture identifiers" >&2; exit 1; }
custody=""
maintenance=""
scratch=$(mktemp -d)
trap 'rm -f "$scratch/a.log" "$scratch/b.log"; rmdir "$scratch"' EXIT
setup() {
  cat <<'SQL'
begin;
set local statement_timeout='30s';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
select set_config('race.org', :'org', true);
select set_config('race.asset', :'asset', true);
select set_config('race.custody', :'custody', true);
select set_config('race.maintenance', :'maintenance', true);
SQL
}
# Session A writes and holds the asset lock until pg_stat_activity proves B is
# blocked. B must subsequently fail with SQLSTATE 55000, not merely time out.
race() {
  local description="$1" asset="$2" first="$3" second="$4"
  local ready=0 pid b_ok=0 a_ok=0
  (
    { setup
      printf 'DO $op$ BEGIN %s END $op$;\n' "$first"
      cat <<'SQL'
reset role;
do $barrier$
declare deadline timestamptz:=clock_timestamp()+interval '15 seconds';
begin
 -- F08_RACE_BARRIER
 loop
  perform pg_stat_clear_snapshot();
  exit when exists(select 1 from pg_stat_activity where datname=current_database() and application_name='f08-race-b' and wait_event_type='Lock' and pg_backend_pid()=any(pg_blocking_pids(pid)));
  if clock_timestamp()>deadline then raise exception 'B never waited on a lock';end if;
  perform pg_sleep(0.05);
 end loop;
end $barrier$;
commit;
SQL
    } | PGAPPNAME='f08-race-a' "${db[@]}" -v org="$org" -v asset="$asset" -v custody="$custody" -v maintenance="$maintenance"
  ) >"$scratch/a.log" 2>&1 &
  pid=$!
  for _ in {1..100}; do
    if [[ $("${db[@]}" -Atc "select exists(select 1 from pg_stat_activity where datname=current_database() and application_name='f08-race-a' and state='active' and query like '%F08_RACE_BARRIER%')") == 't' ]]; then ready=1; break; fi
    sleep 0.05
  done
  if [[ "$ready" != 1 ]]; then
    wait "$pid" || true
    cat "$scratch/a.log"; echo "Session A did not reach barrier: $description" >&2; return 1
  fi
  if { setup; printf 'DO $op$ BEGIN %s RAISE EXCEPTION %s; EXCEPTION WHEN object_not_in_prerequisite_state THEN NULL; END $op$;\n' "$second" "'Conflicting operation accepted'"; printf 'commit;\n'; } |
      PGAPPNAME='f08-race-b' "${db[@]}" -v org="$org" -v asset="$asset" -v custody="$custody" -v maintenance="$maintenance" >"$scratch/b.log" 2>&1; then b_ok=1; fi
  if wait "$pid"; then a_ok=1; fi
  if [[ "$a_ok" != 1 || "$b_ok" != 1 ]]; then
    cat "$scratch/a.log" "$scratch/b.log"; echo "Race failed: $description" >&2; return 1
  fi
  echo "PASS concurrency: $description"
}
race "issue vs maintenance" "$asset1" \
  "PERFORM public.issue_equipment(current_setting('race.org')::uuid,current_setting('race.asset')::uuid,gen_random_uuid(),NULL,'93000000-0000-4000-8000-000000000091','good');" \
  "PERFORM public.open_equipment_maintenance(current_setting('race.org')::uuid,current_setting('race.asset')::uuid,gen_random_uuid(),'preventive');"
custody=$("${db[@]}" -Atc "select id from sv_private.equipment_custodies where organization_id='$org'::uuid and asset_id='$asset1'::uuid and returned_at is null")
race "loss vs return" "$asset1" \
  "PERFORM public.report_equipment_loss(current_setting('race.org')::uuid,current_setting('race.asset')::uuid,gen_random_uuid(),'missing');" \
  "PERFORM public.return_equipment(current_setting('race.org')::uuid,current_setting('race.asset')::uuid,current_setting('race.custody')::uuid,'good');"
# Establish a separate open maintenance before testing report vs completion.
{ setup; printf "select public.open_equipment_maintenance(current_setting('race.org')::uuid,current_setting('race.asset')::uuid,gen_random_uuid(),'corrective');\ncommit;\n"; } |
  "${db[@]}" -v org="$org" -v asset="$asset2" -v custody="$custody" -v maintenance="$maintenance"
maintenance=$("${db[@]}" -Atc "select id from sv_private.equipment_maintenance where organization_id='$org'::uuid and asset_id='$asset2'::uuid and completed_at is null")
race "loss vs maintenance completion" "$asset2" \
  "PERFORM public.report_equipment_loss(current_setting('race.org')::uuid,current_setting('race.asset')::uuid,gen_random_uuid(),'missing');" \
  "PERFORM public.complete_equipment_maintenance(current_setting('race.org')::uuid,current_setting('race.asset')::uuid,current_setting('race.maintenance')::uuid,'good');"
# Independent committed-state assertions; fixtures may remain only in disposable CI DB.
"${db[@]}" -v org="$org" -v asset1="$asset1" -v asset2="$asset2" <<'SQL'
select set_config('race.org', :'org', false);
select set_config('race.asset1', :'asset1', false);
select set_config('race.asset2', :'asset2', false);
do $$
declare a uuid:=current_setting('race.org')::uuid;i uuid:=current_setting('race.asset1')::uuid;j uuid:=current_setting('race.asset2')::uuid;
begin
 if (select count(*) from sv_private.equipment_custodies where organization_id=a and asset_id=i and returned_at is null)<>1 then raise exception 'Concurrent return or duplicate custody';end if;
 if exists(select 1 from sv_private.equipment_maintenance where organization_id=a and asset_id=i) then raise exception 'Concurrent maintenance created';end if;
 if (select count(*) from sv_private.equipment_maintenance where organization_id=a and asset_id=j and completed_at is null)<>1 then raise exception 'Concurrent maintenance completed';end if;
 if (select count(*) from sv_private.equipment_losses where organization_id=a and asset_id in (i,j) and recovered_at is null)<>2 then raise exception 'Loss conflict';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type in ('equipment_asset','equipment_custody','equipment_maintenance','equipment_loss'))<>6 then raise exception 'Unexpected audit after races';end if;
end $$;
SQL
echo "PASS F08.05 independent-session equipment concurrency"
