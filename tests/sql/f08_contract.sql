\set ON_ERROR_STOP on
begin;
do $$
declare t text;f text;r text;priv text;
begin
 foreach t in array array['equipment_assets','equipment_custodies','equipment_maintenance','equipment_losses'] loop
  if not exists(select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='sv_private' and c.relname=t and c.relrowsecurity) then raise exception 'Missing RLS %',t;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   foreach priv in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
    if has_table_privilege(r,'sv_private.'||t,priv) then raise exception 'Direct table grant % % %',t,r,priv;end if;
   end loop;
   if has_any_column_privilege(r,'sv_private.'||t,'SELECT,INSERT,UPDATE,REFERENCES') then raise exception 'Direct column grant % %',t,r;end if;
  end loop;
 end loop;
 foreach f in array array[
 'register_equipment(uuid,uuid,text,text,text)','retire_equipment(uuid,uuid)','list_equipment(uuid,uuid,text,boolean)',
 'issue_equipment(uuid,uuid,uuid,uuid,uuid,text)','return_equipment(uuid,uuid,uuid,text)','get_equipment_asset(uuid,uuid)','list_equipment_custodies(uuid,uuid,uuid)','list_equipment_guards(uuid,uuid,text)',
 'open_equipment_maintenance(uuid,uuid,uuid,text)','complete_equipment_maintenance(uuid,uuid,uuid,text)','get_equipment_maintenance(uuid,uuid)','list_equipment_maintenance(uuid,uuid,uuid)',
 'report_equipment_loss(uuid,uuid,uuid,text)','recover_equipment(uuid,uuid,uuid,text)','get_equipment_loss(uuid,uuid)','list_equipment_losses(uuid,uuid,uuid)'] loop
  if not has_function_privilege('authenticated','public.'||f,'EXECUTE') or has_function_privilege('anon','public.'||f,'EXECUTE') or has_function_privilege('service_role','public.'||f,'EXECUTE') then raise exception 'RPC grant %',f;end if;
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) as setting(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
 end loop;
 foreach f in array array['equipment_access(uuid,uuid)','lock_equipment_manager(uuid)','seed_equipment_module()','last_equipment_condition(uuid,uuid)','equipment_is_missing(uuid,uuid)'] loop
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'sv_private.'||f,'EXECUTE') then raise exception 'Helper grant % %',f,r;end if;
  end loop;
 end loop;
 -- The three exclusivity indexes must remain valid/unique/partial.
 foreach t in array array['equipment_one_open_custody','equipment_one_open_maintenance','equipment_one_unresolved_loss'] loop
  if not exists(select 1 from pg_index i join pg_class c on c.oid=i.indexrelid join pg_namespace n on n.oid=c.relnamespace where n.nspname='sv_private' and c.relname=t and i.indisunique and i.indisvalid and i.indpred is not null) then raise exception 'Missing exclusivity index %',t;end if;
 end loop;
end $$;
rollback;
select 'F08.05 equipment security contract passed' as result;
