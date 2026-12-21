\set ON_ERROR_STOP on
begin;
do $$ declare t text;f text;r text;priv text;
begin
 foreach t in array array['integration_drafts','integration_site_mappings','integration_asset_mappings','integration_reconciliations'] loop
  if not exists(select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='sv_private' and c.relname=t and c.relrowsecurity) then raise exception 'Missing RLS %',t;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   foreach priv in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
    if has_table_privilege(r,'sv_private.'||t,priv) then raise exception 'Direct privilege % % %',t,r,priv;end if;
   end loop;
   if has_any_column_privilege(r,'sv_private.'||t,'SELECT,INSERT,UPDATE,REFERENCES') then raise exception 'Direct column privilege % %',t,r;end if;
  end loop;
 end loop;
 foreach f in array array['create_integration_draft(uuid,uuid,uuid,text,text,text,text)','archive_integration_draft(uuid,uuid,uuid)','list_integration_drafts(uuid,uuid,text)','create_integration_site_mapping(uuid,uuid,uuid,uuid,text,integer)','create_integration_asset_mapping(uuid,uuid,uuid,uuid,text,text,integer)','get_integration_mappings(uuid,uuid,uuid,uuid)','reconcile_integration_draft(uuid,uuid,uuid,uuid,jsonb)','list_integration_reconciliations(uuid,uuid,uuid,uuid,text)'] loop
  if not has_function_privilege('authenticated','public.'||f,'EXECUTE') or has_function_privilege('anon','public.'||f,'EXECUTE') or has_function_privilege('service_role','public.'||f,'EXECUTE') then raise exception 'RPC grant %',f;end if;
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
 end loop;
 if (select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname like '%integration%')<>8 then raise exception 'Unexpected RPC or overload';end if;
 foreach f in array array['seed_integrations_module()','guard_integration_draft()','integration_draft_access(uuid,uuid)','lock_integration_owner(uuid,uuid)','guard_integration_mapping()','guard_integration_reconciliation()','check_integration_activity()'] loop
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'sv_private.'||f,'EXECUTE') then raise exception 'Helper exposed % %',f,r;end if;
  end loop;
 end loop;
 foreach t in array array['organization_integrations_module','integration_draft_immutable','integration_site_mapping_immutable','integration_asset_mapping_immutable','integration_reconciliation_immutable','integration_plant_integrity','integration_asset_integrity','integration_reconciliation_integrity'] loop
  if not exists(select 1 from pg_trigger where tgname=t and not tgisinternal and tgenabled='O') then raise exception 'Missing trigger %',t;end if;
 end loop;
 if not exists(select 1 from pg_constraint where conrelid='sv_private.integration_drafts'::regclass and confrelid='public.sites'::regclass and contype='f' and convalidated and cardinality(conkey)=2)
 or not exists(select 1 from pg_constraint where conrelid='sv_private.integration_site_mappings'::regclass and confrelid='sv_private.integration_drafts'::regclass and contype='f' and convalidated and cardinality(conkey)=3)
 or not exists(select 1 from pg_constraint where conrelid='sv_private.integration_asset_mappings'::regclass and confrelid='sv_private.integration_site_mappings'::regclass and contype='f' and convalidated and cardinality(conkey)=4)
 or not exists(select 1 from pg_constraint where conrelid='sv_private.integration_asset_mappings'::regclass and confrelid='sv_private.equipment_assets'::regclass and contype='f' and convalidated and cardinality(conkey)=3)
 or not exists(select 1 from pg_constraint where conrelid='sv_private.integration_reconciliations'::regclass and confrelid='sv_private.integration_site_mappings'::regclass and contype='f' and convalidated and cardinality(conkey)=4) then raise exception 'Missing scoped FK';end if;
 if not exists(select 1 from pg_constraint where conrelid='sv_private.integration_drafts'::regclass and conname='integration_draft_chronology' and convalidated) then raise exception 'Missing chronology';end if;
end $$;
rollback;
select 'F16.05 security contract passed' as result;
