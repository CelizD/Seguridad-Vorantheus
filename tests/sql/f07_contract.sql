\set ON_ERROR_STOP on
begin;
do $$
declare t text;fn text;r text;priv text;
begin
 foreach t in array array['coverage_targets','coverage_weekly_slots','shift_substitutions','shift_absences'] loop
  if not exists(select 1 from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid=c.relnamespace where n.nspname='sv_private' and c.relname=t and c.relrowsecurity) then raise exception 'Missing RLS: %',t;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   foreach priv in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
    if has_table_privilege(r,'sv_private.'||t,priv) then raise exception 'Unexpected table grant: % % %',t,r,priv;end if;
   end loop;
  end loop;
 end loop;
 foreach fn in array array[
 'set_coverage_target(uuid,uuid,uuid,integer)','coverage_overview(uuid,uuid,integer)',
 'set_coverage_weekly_slot(uuid,uuid,uuid,integer,integer,text,integer)','coverage_forecast(uuid,uuid,uuid,date)',
 'list_substitution_shifts(uuid,uuid)','substitution_candidates(uuid,uuid)','request_shift_substitution(uuid,uuid,uuid,text)','decide_shift_substitution(uuid,uuid,boolean)','list_shift_substitutions(uuid,uuid)',
 'record_shift_absence(uuid,uuid,text)','withdraw_shift_absence(uuid,uuid)','list_shift_absences(uuid,uuid,date,date)'] loop
  if not has_function_privilege('authenticated','public.'||fn,'EXECUTE') or has_function_privilege('anon','public.'||fn,'EXECUTE') or has_function_privilege('service_role','public.'||fn,'EXECUTE') then raise exception 'Unexpected RPC grant: %',fn;end if;
  if not exists(select 1 from pg_catalog.pg_proc p where p.oid=to_regprocedure('public.'||fn) and p.prosecdef and exists(select 1 from unnest(p.proconfig) as setting(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'Missing hardened RPC configuration: %',fn;end if;
 end loop;
 foreach fn in array array['substitution_access(uuid,uuid)','substitution_open(sv_private.work_shifts)','substitution_eligible(sv_private.work_shifts,uuid)','absence_has_evidence(sv_private.work_shifts)'] loop
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'sv_private.'||fn,'EXECUTE') then raise exception 'Unexpected helper grant: % %',fn,r;end if;
  end loop;
 end loop;
end $$;
rollback;
