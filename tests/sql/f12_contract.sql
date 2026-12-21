\set ON_ERROR_STOP on
begin;
do $$
declare t text;f text;r text;priv text;
begin
 foreach t in array array['vehicles','vehicle_movements'] loop
  if not exists(select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='sv_private' and c.relname=t and c.relrowsecurity) then raise exception 'Missing RLS %',t;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   foreach priv in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
    if has_table_privilege(r,'sv_private.'||t,priv) then raise exception 'Direct table grant % % %',t,r,priv;end if;
   end loop;
   if has_any_column_privilege(r,'sv_private.'||t,'SELECT,INSERT,UPDATE,REFERENCES') then raise exception 'Direct column grant % %',t,r;end if;
  end loop;
 end loop;
 foreach f in array array[
 'register_vehicle(uuid,uuid,uuid,text,text,text,text,text,text)','retire_vehicle(uuid,uuid,uuid)','list_vehicles(uuid,uuid,text,text,text,text)',
 'register_vehicle_entry(uuid,uuid,uuid,text,text,text,boolean)','register_vehicle_exit(uuid,uuid,uuid,uuid,boolean)','list_shift_vehicle_presence(uuid,uuid,integer)',
 'register_vehicle_entry_linked(uuid,uuid,uuid,text,text,text,boolean,uuid)','validate_vehicle_access(uuid,uuid,text,text,text,uuid)','list_shift_vehicle_links(uuid,uuid,integer)',
 'report_vehicle_movements(uuid,uuid,date,date,uuid,text,text,text,integer)','export_vehicle_movements(uuid,uuid,date,date,uuid,text,text,text)'] loop
  if not has_function_privilege('authenticated','public.'||f,'EXECUTE') or has_function_privilege('anon','public.'||f,'EXECUTE') or has_function_privilege('service_role','public.'||f,'EXECUTE') then raise exception 'RPC grant %',f;end if;
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) as setting(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
 end loop;
 foreach f in array array['seed_vehicle_module()','guard_vehicle_catalog()','vehicle_catalog_access(uuid,uuid)','lock_vehicle_catalog_manager(uuid,uuid)','guard_vehicle_movement()','lock_vehicle_operator_shift(uuid,uuid)','register_vehicle_entry_checked(uuid,uuid,uuid,text,text,text,boolean,uuid)','vehicle_movement_report(uuid,uuid,date,date,uuid,text,text,text,integer,integer,boolean)'] loop
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'sv_private.'||f,'EXECUTE') then raise exception 'Helper grant % %',f,r;end if;
  end loop;
 end loop;
 foreach t in array array['vehicle_one_open_movement','visitor_one_open_vehicle','vehicle_open_movement_key'] loop
  if not exists(select 1 from pg_index i join pg_class c on c.oid=i.indexrelid join pg_namespace n on n.oid=c.relnamespace where n.nspname='sv_private' and c.relname=t and i.indisunique and i.indisvalid) then raise exception 'Missing uniqueness %',t;end if;
 end loop;
 foreach t in array array['vehicle_open_receipt','vehicle_movement_reciprocal'] loop
  if not exists(select 1 from pg_constraint c where c.conname=t and c.connamespace='sv_private'::regnamespace and c.convalidated and c.condeferrable and c.condeferred and c.contype='f') then raise exception 'Missing reciprocal FK %',t;end if;
 end loop;
 foreach t in array array['vehicle_visitor_scope','vehicle_access_link','vehicle_not_retired_while_present'] loop
  if not exists(select 1 from pg_constraint c where c.conname=t and c.connamespace='sv_private'::regnamespace and c.convalidated) then raise exception 'Missing constraint %',t;end if;
 end loop;
 foreach t in array array['vehicle_catalog_immutable','vehicle_movement_immutable'] loop
  if not exists(select 1 from pg_trigger where tgname=t and not tgisinternal and tgenabled='O') then raise exception 'Missing immutable trigger %',t;end if;
 end loop;
end $$;
rollback;
select 'F12.05 vehicle security contract passed' as result;
