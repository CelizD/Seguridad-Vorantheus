#!/usr/bin/env bash
# Real independent PostgreSQL sessions; runs only after disposable test-db setup.
set -euo pipefail
: "${DATABASE_URL:?Set DATABASE_URL to a disposable test database}"
[[ "${ALLOW_DISPOSABLE_DB_TEST:-}" == "1" ]] || { echo "Disposable database required" >&2; exit 1; }
db=(psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 -q)
# Require the specific CI auth shim, not a production Supabase identity function.
shim=$("${db[@]}" -Atc "select coalesce((select prosrc like '%request.jwt.claim.sub%' from pg_proc where oid=to_regprocedure('auth.uid()')) and exists(select 1 from pg_roles where rolname='authenticated' and not rolcanlogin),false)")
[[ "$shim" == "t" ]] || { echo "Missing test identity shim" >&2; exit 1; }
"${db[@]}" -f tests/sql/f10_concurrency_fixture.sql
org=$("${db[@]}" -Atc "select organization_id from sv_private.provision_approvals where approval_id='90000000-0000-4000-8000-000000000591'")
site="92000000-0000-4000-8000-000000000591"
owner="00000000-0000-4000-8000-000000000591"
guard="00000000-0000-4000-8000-000000000593"
[[ "$org" =~ ^[0-9a-f-]{36}$ ]] || { echo "Unexpected organization" >&2; exit 1; }
template=$("${db[@]}" -Atc "select id from sv_private.form_templates where organization_id='$org' and code='RACE'")
draft=$("${db[@]}" -Atc "select id from sv_private.form_templates where organization_id='$org' and code='RACE-DRAFT'")
version=$("${db[@]}" -Atc "select id from sv_private.form_template_versions where template_id='$template' and published_at is not null")
response=$("${db[@]}" -Atc "select id from sv_private.form_responses where organization_id='$org' and request_id='98000000-0000-4000-8000-000000000594'")
[[ "$template" =~ ^[0-9a-f-]{36}$ && "$draft" =~ ^[0-9a-f-]{36}$ && "$version" =~ ^[0-9a-f-]{36}$ && "$response" =~ ^[0-9a-f-]{36}$ ]] || { echo "Unexpected fixture IDs" >&2; exit 1; }
jpeg=$("${db[@]}" -Atc "select replace(encode(jpeg,'base64'),chr(10),'') from sv_private.form_response_photos where response_id='$response' limit 1")
sha=$("${db[@]}" -Atc "select encode(sha256(jpeg),'hex') from sv_private.form_response_photos where response_id='$response' limit 1")
fields=$("${db[@]}" -Atc "select fields from sv_private.form_template_versions where id='$version'")
answers=$("${db[@]}" -Atc "select answers from sv_private.form_responses where id='$response'")
sig3=$("${db[@]}" -Atc "select sv_private.patrol_evidence_mac('form-photo|$owner|$org|$site|$response|98000000-0000-4000-8000-000000000603|1|$sha')")
sig4=$("${db[@]}" -Atc "select sv_private.patrol_evidence_mac('form-photo|$owner|$org|$site|$response|98000000-0000-4000-8000-000000000604|1|$sha')")
[[ "$jpeg" =~ ^[A-Za-z0-9+/=]+$ && "$sha" =~ ^[a-f0-9]{64}$ && "$sig3" =~ ^[a-f0-9]{64}$ && "$sig4" =~ ^[a-f0-9]{64}$ ]] || { echo "Unexpected photo data" >&2; exit 1; }
params=(-v org="$org" -v site="$site" -v template="$template" -v draft="$draft" -v version="$version" -v response="$response" -v jpeg="$jpeg" -v sig3="$sig3" -v sig4="$sig4" -v answers="$answers" -v fields="$fields")
scratch=$(mktemp -d)
trap 'rm -f "$scratch/a.log" "$scratch/b.log"; rmdir "$scratch"' EXIT
setup() {
  printf 'begin;\n'
  if [[ "${1:-}" == "rr" ]]; then printf 'set transaction isolation level repeatable read;\n'; fi
  cat <<'SQL'
set local statement_timeout='30s';
set local role authenticated;
select set_config('request.jwt.claim.sub', :'actor', true);
select set_config('race.org', :'org', true);
select set_config('race.site', :'site', true);
select set_config('race.template', :'template', true);
select set_config('race.version', :'version', true);
select set_config('race.draft', :'draft', true);
select set_config('race.response', :'response', true);
select set_config('race.answers', :'answers', true);
select set_config('race.fields', :'fields', true);
select set_config('race.jpeg', :'jpeg', true);
select set_config('race.sig3', :'sig3', true);
select set_config('race.sig4', :'sig4', true);
SQL
}
# Session A holds a lock until B is observed blocked; B must fail with the
# specific expected SQLSTATE, never just a timeout or generic error.
race() {
  local description="$1" actorA="$2" actorB="$3" expected="$4" first="$5" second="$6" isolation="${7:-rc}"
  local ready=0 pid b_ok=0 a_ok=0
  (
    { setup
      printf 'DO $op$ BEGIN %s END $op$;\n' "$first"
      cat <<'SQL'
reset role;
do $barrier$
declare deadline timestamptz:=clock_timestamp()+interval '15 seconds';
begin
 -- F10_RACE_BARRIER
 loop
  perform pg_stat_clear_snapshot();
  exit when exists(select 1 from pg_stat_activity where datname=current_database() and application_name='f10-race-b' and wait_event_type='Lock' and pg_backend_pid()=any(pg_blocking_pids(pid)));
  if clock_timestamp()>deadline then raise exception 'B never waited on a lock';end if;
  perform pg_sleep(0.05);
 end loop;
end $barrier$;
commit;
SQL
    } | PGAPPNAME='f10-race-a' "${db[@]}" "${params[@]}" -v actor="$actorA"
  ) >"$scratch/a.log" 2>&1 &
  pid=$!
  for _ in {1..100}; do
    if [[ $("${db[@]}" -Atc "select exists(select 1 from pg_stat_activity where datname=current_database() and application_name='f10-race-a' and state='active' and query like '%F10_RACE_BARRIER%')") == 't' ]]; then ready=1; break; fi
    sleep 0.05
  done
  if [[ "$ready" != 1 ]]; then
    wait "$pid" || true
    cat "$scratch/a.log"; echo "Session A did not reach barrier: $description" >&2; return 1
  fi
  if { setup "$isolation"; if [[ "$expected" == 'success' ]]; then printf 'DO $op$ BEGIN %s END $op$;\n' "$second"; else printf 'DO $op$ BEGIN %s RAISE EXCEPTION %s; EXCEPTION WHEN %s THEN NULL; END $op$;\n' "$second" "'Conflicting operation accepted'" "$expected"; fi; printf 'commit;\n'; } |
      PGAPPNAME='f10-race-b' "${db[@]}" "${params[@]}" -v actor="$actorB" >"$scratch/b.log" 2>&1; then b_ok=1; fi
  if wait "$pid"; then a_ok=1; fi
  if [[ "$a_ok" != 1 || "$b_ok" != 1 ]]; then
    cat "$scratch/a.log" "$scratch/b.log"; echo "Race failed: $description" >&2; return 1
  fi
  echo "PASS concurrency: $description"
}

race "stale publish after draft saved" "$owner" "$owner" object_not_in_prerequisite_state \
 "PERFORM public.save_form_draft(current_setting('race.org')::uuid,current_setting('race.site')::uuid,current_setting('race.draft')::uuid,0,'Changed',current_setting('race.fields')::jsonb);" \
 "PERFORM public.publish_form_template(current_setting('race.org')::uuid,current_setting('race.site')::uuid,current_setting('race.draft')::uuid,0);"
race "identical direct response replay" "$owner" "$owner" success \
 "PERFORM public.submit_form_response(current_setting('race.org')::uuid,current_setting('race.site')::uuid,current_setting('race.template')::uuid,current_setting('race.version')::uuid,'98000000-0000-4000-8000-000000000595',current_setting('race.answers')::jsonb);" \
 "IF public.submit_form_response(current_setting('race.org')::uuid,current_setting('race.site')::uuid,current_setting('race.template')::uuid,current_setting('race.version')::uuid,'98000000-0000-4000-8000-000000000595',current_setting('race.answers')::jsonb)->>'response_id' is null THEN RAISE EXCEPTION 'Missing replay receipt'; END IF;"
race "cancel versus assigned capture" "$owner" "$guard" insufficient_privilege \
 "PERFORM public.cancel_form_assignment(current_setting('race.org')::uuid,current_setting('race.site')::uuid,'98000000-0000-4000-8000-000000000591');" \
 "PERFORM public.submit_assigned_form(current_setting('race.org')::uuid,'98000000-0000-4000-8000-000000000591',current_setting('race.answers')::jsonb);"
race "assigned capture versus stale cancellation in repeatable read" "$guard" "$owner" serialization_failure \
 "PERFORM public.submit_assigned_form(current_setting('race.org')::uuid,'98000000-0000-4000-8000-000000000592',current_setting('race.answers')::jsonb);" \
 "PERFORM public.cancel_form_assignment(current_setting('race.org')::uuid,current_setting('race.site')::uuid,'98000000-0000-4000-8000-000000000592');" rr
race "third versus fourth evidence photograph" "$owner" "$owner" object_not_in_prerequisite_state \
 "PERFORM public.save_form_response_photo(current_setting('race.org')::uuid,current_setting('race.site')::uuid,current_setting('race.response')::uuid,'98000000-0000-4000-8000-000000000603',current_setting('race.jpeg'),1,current_setting('race.sig3'));" \
 "PERFORM public.save_form_response_photo(current_setting('race.org')::uuid,current_setting('race.site')::uuid,current_setting('race.response')::uuid,'98000000-0000-4000-8000-000000000604',current_setting('race.jpeg'),1,current_setting('race.sig4'));"
race "site revocation versus pending assignment" "$owner" "$guard" insufficient_privilege \
 "DELETE FROM public.site_assignments WHERE organization_id=current_setting('race.org')::uuid AND site_id=current_setting('race.site')::uuid AND user_id='00000000-0000-4000-8000-000000000593';" \
 "PERFORM public.submit_assigned_form(current_setting('race.org')::uuid,'98000000-0000-4000-8000-000000000593',current_setting('race.answers')::jsonb);"

"${db[@]}" "${params[@]}" <<'SQL'
select set_config('race.org', :'org', false);
select set_config('race.draft', :'draft', false);
select set_config('race.response', :'response', false);
do $$
declare a uuid:=current_setting('race.org')::uuid;d uuid:=current_setting('race.draft')::uuid;r uuid:=current_setting('race.response')::uuid;
begin
 if not exists(select 1 from sv_private.form_templates where id=d and revision=1) or exists(select 1 from sv_private.form_template_versions where template_id=d and published_at is not null) then raise exception 'Stale draft published';end if;
 if (select count(*) from sv_private.form_responses where organization_id=a)<>3 or (select count(*) from sv_private.form_responses where organization_id=a and request_id='98000000-0000-4000-8000-000000000595')<>1 then raise exception 'Duplicate response committed';end if;
 if not exists(select 1 from sv_private.form_assignments where id='98000000-0000-4000-8000-000000000591' and cancelled_at is not null) or exists(select 1 from sv_private.form_responses where assignment_id='98000000-0000-4000-8000-000000000591') then raise exception 'Cancelled assignment captured';end if;
 if not exists(select 1 from sv_private.form_assignments x join sv_private.form_responses y on y.assignment_id=x.id where x.id='98000000-0000-4000-8000-000000000592' and x.cancelled_at is null) then raise exception 'Submitted assignment cancelled';end if;
 if exists(select 1 from sv_private.form_responses where assignment_id='98000000-0000-4000-8000-000000000593') then raise exception 'Revoked assignment captured';end if;
 if (select count(*) from sv_private.form_response_photos where response_id=r)<>3 or exists(select 1 from sv_private.form_response_photos where organization_id=a and request_id='98000000-0000-4000-8000-000000000604') then raise exception 'Evidence quota exceeded';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='form_response' and action='submit')<>3 or (select count(*) from sv_private.audit_events where organization_id=a and entity_type='form_response_photo')<>3 or (select count(*) from sv_private.audit_events where organization_id=a and entity_type='form_assignment' and action='cancel')<>1 then raise exception 'Audit count incorrect';end if;
end $$;
SQL
echo "PASS F10.05 independent-session form concurrency"
