\set ON_ERROR_STOP on
begin read only;
do $$ declare f text;r text;t text;priv text;expected_vol text;
begin
 foreach f in array array['list_indicator_definitions(uuid,uuid)','get_indicator_values(uuid,uuid,integer)','get_indicator_dashboard(uuid,uuid,integer)','get_indicator_report(uuid,uuid,integer)','export_indicator_report(uuid,uuid,integer)'] loop
  expected_vol:=case when f like 'export_%' then 'v' else 's' end;
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and p.provolatile::text=expected_vol and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'public.'||f,'EXECUTE') is distinct from (r='authenticated') then raise exception 'RPC grant % %',f,r;end if;
  end loop;
 end loop;
 if (select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname like '%indicator%')<>5 then raise exception 'Unexpected indicator RPC or overload';end if;
 foreach f in array array['seed_indicators_module()','calculate_indicator_dashboard(uuid,uuid,integer)','indicator_report(uuid,uuid,integer)','project_indicator_report_row(jsonb)'] loop
  if to_regprocedure('sv_private.'||f) is null then raise exception 'Missing helper %',f;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'sv_private.'||f,'EXECUTE') then raise exception 'Private helper exposed % %',f,r;end if;
  end loop;
 end loop;
 foreach t in array array['patrol_runs','work_shifts','attendance_events','coverage_targets','equipment_maintenance','audit_events'] loop
  if not exists(select 1 from pg_class c where c.oid=to_regclass('sv_private.'||t) and c.relrowsecurity) then raise exception 'Source RLS %',t;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   foreach priv in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
    if has_table_privilege(r,'sv_private.'||t,priv) then raise exception 'Direct source privilege % % %',t,r,priv;end if;
   end loop;
   if has_any_column_privilege(r,'sv_private.'||t,'SELECT,INSERT,UPDATE,REFERENCES') then raise exception 'Direct source column privilege % %',t,r;end if;
  end loop;
 end loop;
 if not exists(select 1 from pg_trigger where tgname='organization_indicators_module' and tgrelid='public.organizations'::regclass and not tgisinternal and tgenabled='O') then raise exception 'Missing opt-in trigger';end if;
 foreach t in array array['indicator_patrol_site_started_idx','indicator_open_maintenance_site_idx'] loop
  if not exists(select 1 from pg_index i where i.indexrelid=to_regclass('sv_private.'||t) and i.indisvalid and i.indisready) then raise exception 'Missing valid index %',t;end if;
 end loop;
end $$;
rollback;
select 'F17.05 five RPCs, helpers, private RLS sources, opt-in and indexes passed' as result;
