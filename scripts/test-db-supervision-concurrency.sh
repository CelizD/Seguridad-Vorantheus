#!/usr/bin/env bash
# Real independent PostgreSQL sessions; runs only after disposable test-db setup.
set -euo pipefail
: "${DATABASE_URL:?Set DATABASE_URL to a disposable test database}"
[[ "${ALLOW_DISPOSABLE_DB_TEST:-}" == "1" ]] || { echo "Disposable database required" >&2; exit 1; }
db=(psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -q)
# Require the specific CI auth shim, not a production Supabase identity function.
shim=$("${db[@]}" -Atc "select coalesce((select prosrc like '%request.jwt.claim.sub%' from pg_proc where oid=to_regprocedure('auth.uid()')) and exists(select 1 from pg_roles where rolname='authenticated' and not rolcanlogin),false)")
[[ "$shim" == "t" ]] || { echo "Missing test identity shim" >&2; exit 1; }
"${db[@]}" -f tests/sql/f09_concurrency_fixture.sql
org=$("${db[@]}" -Atc "select organization_id from sv_private.provision_approvals where approval_id='90000000-0000-4000-8000-000000000081'")
[[ "$org" =~ ^[0-9a-f-]{36}$ ]] || { echo "Unexpected organization ID" >&2; exit 1; }

site="92000000-0000-4000-8000-000000000081"
owner="00000000-0000-4000-8000-000000000081"
supervisor="00000000-0000-4000-8000-000000000085"
visit=$("${db[@]}" -Atc "select id from sv_private.supervision_visits where organization_id='$org'::uuid and request_id='98000000-0000-4000-8000-000000000001'")
finding=$("${db[@]}" -Atc "select id from sv_private.supervision_findings where organization_id='$org'::uuid and description='Race correction'")
quota=$("${db[@]}" -Atc "select id from sv_private.supervision_findings where organization_id='$org'::uuid and description='Race photo quota'")
[[ "$visit" =~ ^[0-9a-f-]{36}$ && "$finding" =~ ^[0-9a-f-]{36}$ && "$quota" =~ ^[0-9a-f-]{36}$ ]] || { echo "Unexpected fixture identifiers" >&2; exit 1; }
jpeg=$("${db[@]}" -Atc "select replace(encode(jpeg,'base64'),chr(10),'') from sv_private.supervision_finding_photos where organization_id='$org'::uuid and finding_id='$quota'::uuid limit 1")
sha=$("${db[@]}" -Atc "select encode(sha256(jpeg),'hex') from sv_private.supervision_finding_photos where organization_id='$org'::uuid and finding_id='$quota'::uuid limit 1")
[[ "$jpeg" =~ ^[A-Za-z0-9+/=]+$ && "$sha" =~ ^[a-f0-9]{64}$ ]] || { echo "Unexpected fixture photo" >&2; exit 1; }
sig3=$("${db[@]}" -Atc "select sv_private.patrol_evidence_mac('supervision-photo|$owner|$org|$site|$quota|0|98000000-0000-4000-8000-000000000003|1|$sha')")
sig4=$("${db[@]}" -Atc "select sv_private.patrol_evidence_mac('supervision-photo|$owner|$org|$site|$quota|0|98000000-0000-4000-8000-000000000004|1|$sha')")
[[ "$sig3" =~ ^[a-f0-9]{64}$ && "$sig4" =~ ^[a-f0-9]{64}$ ]] || { echo "Unexpected fixture signatures" >&2; exit 1; }
params=(-v org="$org" -v site="$site" -v visit="$visit" -v finding="$finding" -v quota="$quota" -v jpeg="$jpeg" -v sig3="$sig3" -v sig4="$sig4")
scratch=$(mktemp -d)
trap 'rm -f "$scratch/a.log" "$scratch/b.log"; rmdir "$scratch"' EXIT
setup() {
  cat <<'SQL'
begin;
set local statement_timeout='30s';
set local role authenticated;
select set_config('request.jwt.claim.sub', :'actor', true);
select set_config('race.org', :'org', true);
select set_config('race.site', :'site', true);
select set_config('race.visit', :'visit', true);
select set_config('race.finding', :'finding', true);
select set_config('race.quota', :'quota', true);
select set_config('race.jpeg', :'jpeg', true);
select set_config('race.sig3', :'sig3', true);
select set_config('race.sig4', :'sig4', true);
SQL
}
# Session A holds a lock until B is observed blocked; B must fail with the
# specific expected SQLSTATE, never just a timeout or generic error.
race() {
  local description="$1" actorA="$2" actorB="$3" expected="$4" first="$5" second="$6"
  local ready=0 pid b_ok=0 a_ok=0
  (
    { setup
      printf 'DO $op$ BEGIN %s END $op$;\n' "$first"
      cat <<'SQL'
reset role;
do $barrier$
declare deadline timestamptz:=clock_timestamp()+interval '15 seconds';
begin
 -- F09_RACE_BARRIER
 loop
  perform pg_stat_clear_snapshot();
  exit when exists(select 1 from pg_stat_activity where datname=current_database() and application_name='f09-race-b' and wait_event_type='Lock' and pg_backend_pid()=any(pg_blocking_pids(pid)));
  if clock_timestamp()>deadline then raise exception 'B never waited on a lock';end if;
  perform pg_sleep(0.05);
 end loop;
end $barrier$;
commit;
SQL
    } | PGAPPNAME='f09-race-a' "${db[@]}" "${params[@]}" -v actor="$actorA"
  ) >"$scratch/a.log" 2>&1 &
  pid=$!
  for _ in {1..100}; do
    if [[ $("${db[@]}" -Atc "select exists(select 1 from pg_stat_activity where datname=current_database() and application_name='f09-race-a' and state='active' and query like '%F09_RACE_BARRIER%')") == 't' ]]; then ready=1; break; fi
    sleep 0.05
  done
  if [[ "$ready" != 1 ]]; then
    wait "$pid" || true
    cat "$scratch/a.log"; echo "Session A did not reach barrier: $description" >&2; return 1
  fi
  if { setup; printf 'DO $op$ BEGIN %s RAISE EXCEPTION %s; EXCEPTION WHEN %s THEN NULL; END $op$;\n' "$second" "'Conflicting operation accepted'" "$expected"; printf 'commit;\n'; } |
      PGAPPNAME='f09-race-b' "${db[@]}" "${params[@]}" -v actor="$actorB" >"$scratch/b.log" 2>&1; then b_ok=1; fi
  if wait "$pid"; then a_ok=1; fi
  if [[ "$a_ok" != 1 || "$b_ok" != 1 ]]; then
    cat "$scratch/a.log" "$scratch/b.log"; echo "Race failed: $description" >&2; return 1
  fi
  echo "PASS concurrency: $description"
}
race "overlapping visits across sites" "$owner" "$owner" exclusion_violation \
  "PERFORM public.plan_supervision_visit(current_setting('race.org')::uuid,current_setting('race.site')::uuid,'00000000-0000-4000-8000-000000000085',gen_random_uuid(),(clock_timestamp() at time zone 'UTC')+interval '2 hours',(clock_timestamp() at time zone 'UTC')+interval '3 hours','UTC');" \
  "PERFORM public.plan_supervision_visit(current_setting('race.org')::uuid,'92000000-0000-4000-8000-000000000082','00000000-0000-4000-8000-000000000085',gen_random_uuid(),(clock_timestamp() at time zone 'UTC')+interval '2 hours',(clock_timestamp() at time zone 'UTC')+interval '3 hours','UTC');"
race "cancel vs complete visit" "$owner" "$supervisor" object_not_in_prerequisite_state \
  "PERFORM public.cancel_supervision_visit(current_setting('race.org')::uuid,current_setting('race.site')::uuid,current_setting('race.visit')::uuid);" \
  "PERFORM public.complete_supervision_visit(current_setting('race.org')::uuid,current_setting('race.site')::uuid,current_setting('race.visit')::uuid,gen_random_uuid(),'ok','ok','ok','ok','ok');"
race "reassign vs stale corrective submission" "$owner" "$supervisor" object_not_in_prerequisite_state \
  "PERFORM public.transition_supervision_finding(current_setting('race.org')::uuid,current_setting('race.site')::uuid,current_setting('race.finding')::uuid,gen_random_uuid(),'assign','New action','00000000-0000-4000-8000-000000000085',(clock_timestamp() at time zone 'UTC')+interval '2 days','UTC',1);" \
  "PERFORM public.transition_supervision_finding(current_setting('race.org')::uuid,current_setting('race.site')::uuid,current_setting('race.finding')::uuid,gen_random_uuid(),'submit','Stale correction',null,null,null,1);"
race "third vs fourth photo in same revision" "$owner" "$owner" object_not_in_prerequisite_state \
  "PERFORM public.save_supervision_finding_photo(current_setting('race.org')::uuid,current_setting('race.site')::uuid,current_setting('race.quota')::uuid,0,'98000000-0000-4000-8000-000000000003',current_setting('race.jpeg'),1,current_setting('race.sig3'));" \
  "PERFORM public.save_supervision_finding_photo(current_setting('race.org')::uuid,current_setting('race.site')::uuid,current_setting('race.quota')::uuid,0,'98000000-0000-4000-8000-000000000004',current_setting('race.jpeg'),1,current_setting('race.sig4'));"

"${db[@]}" "${params[@]}" <<'SQL'
select set_config('race.org', :'org', false);
select set_config('race.visit', :'visit', false);
select set_config('race.finding', :'finding', false);
select set_config('race.quota', :'quota', false);
do $$
declare a uuid:=current_setting('race.org')::uuid;v uuid:=current_setting('race.visit')::uuid;f uuid:=current_setting('race.finding')::uuid;q uuid:=current_setting('race.quota')::uuid;
begin
 if (select count(*) from sv_private.supervision_visits where organization_id=a)<>2 then raise exception 'Overlapping visit committed';end if;
 if not exists(select 1 from sv_private.supervision_visits where organization_id=a and id=v and cancelled_at is not null and report_id is null and completed_at is null) then raise exception 'Cancellation lost';end if;
 if (select count(*) from sv_private.supervision_records where organization_id=a)<>1 then raise exception 'Cancelled visit created report';end if;
 if not exists(select 1 from sv_private.supervision_findings where organization_id=a and id=f and revision=2 and state='assigned' and action_description='New action') then raise exception 'Obsolete correction committed';end if;
 if (select count(*) from sv_private.supervision_finding_events where organization_id=a and finding_id=f)<>2 then raise exception 'Incorrect event count';end if;
 if (select count(*) from sv_private.supervision_finding_photos where organization_id=a and finding_id=q and revision=0)<>3 then raise exception 'Photo quota exceeded';end if;
 if exists(select 1 from sv_private.supervision_finding_photos where organization_id=a and request_id='98000000-0000-4000-8000-000000000004') then raise exception 'Conflicting photo committed';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='supervision_finding_photo')<>3 then raise exception 'Wrong evidence audit count';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='supervision_visit')<>3 then raise exception 'Wrong visit audit count';end if;
 if exists(select 1 from sv_private.attendance_events where organization_id=a) or exists(select 1 from sv_private.incidents where organization_id=a) then raise exception 'Fabricated operational records';end if;
end $$;
SQL
echo "PASS F09.05 independent-session supervision concurrency"
