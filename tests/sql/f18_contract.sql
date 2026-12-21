\set ON_ERROR_STOP on
begin read only;
do $$ declare f text;r text;t text;priv text;expected_vol text;
begin
 foreach f in array array[
 'register_goods_item(uuid,uuid,uuid,text,text,text,text)','retire_goods_item(uuid,uuid,uuid)','list_goods_items(uuid,uuid,text,text,text)',
 'record_goods_movement(uuid,uuid,uuid,text,text,integer,text,text,boolean)','list_shift_goods_movements(uuid,uuid)',
 'create_goods_authorization(uuid,uuid,uuid,uuid,text,text,integer,text,text,integer)','revoke_goods_authorization(uuid,uuid,uuid)','list_goods_authorizations(uuid,uuid)',
 'validate_goods_authorization(uuid,uuid,uuid)','record_authorized_goods_movement(uuid,uuid,uuid,text,text,integer,text,text,boolean,uuid)','list_shift_goods_movement_access(uuid,uuid)',
 'list_goods_history(uuid,uuid,integer,timestamptz,uuid)','get_goods_report(uuid,uuid,integer)','export_goods_report(uuid,uuid,integer)'] loop
  expected_vol:=case when f like 'list_%' or f like 'get_%' or f like 'validate_%' then 's' else 'v' end;
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and p.provolatile::text=expected_vol and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'public.'||f,'EXECUTE') is distinct from (r='authenticated') then raise exception 'RPC grant % %',f,r;end if;
  end loop;
 end loop;
 if (select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname like '%goods%')<>14 then raise exception 'Unexpected goods RPC or overload';end if;
 foreach f in array array['seed_asset_goods_module()','guard_goods_catalog()','goods_catalog_access(uuid,uuid)','lock_goods_catalog_manager(uuid,uuid)','guard_goods_movement()','lock_goods_operator_shift(uuid,uuid)','guard_goods_authorization()','record_goods_movement_checked(uuid,uuid,uuid,text,text,integer,text,text,boolean,uuid)','require_goods_history(uuid,uuid,integer)','goods_report(uuid,uuid,integer)'] loop
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('sv_private.'||f) and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'Missing or unsafe helper %',f;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'sv_private.'||f,'EXECUTE') then raise exception 'Private helper exposed % %',f,r;end if;
  end loop;
 end loop;
 foreach t in array array['goods_catalog','goods_movements','goods_authorizations','work_shifts','audit_events'] loop
  if not exists(select 1 from pg_class c where c.oid=to_regclass('sv_private.'||t) and c.relrowsecurity) then raise exception 'Source RLS %',t;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   foreach priv in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
    if has_table_privilege(r,'sv_private.'||t,priv) then raise exception 'Direct source privilege % % %',t,r,priv;end if;
   end loop;
   if has_any_column_privilege(r,'sv_private.'||t,'SELECT,INSERT,UPDATE,REFERENCES') then raise exception 'Direct source column privilege % %',t,r;end if;
  end loop;
 end loop;
 if not exists(select 1 from pg_trigger where tgname='organization_asset_goods_module' and tgrelid='public.organizations'::regclass and not tgisinternal and tgenabled='O') then raise exception 'Missing opt-in trigger';end if;
 foreach t in array array['goods_catalog_immutable','goods_movement_immutable','goods_authorization_immutable'] loop
  if not exists(select 1 from pg_trigger where tgname=t and not tgisinternal and tgenabled='O') then raise exception 'Missing immutable trigger %',t;end if;
 end loop;
 foreach t in array array['goods_movement_shift_recent','goods_movement_site_recent','goods_authorization_site_recent'] loop
  if not exists(select 1 from pg_index i where i.indexrelid=to_regclass('sv_private.'||t) and i.indisvalid and i.indisready) then raise exception 'Missing valid index %',t;end if;
 end loop;
 foreach t in array array['goods_movement_authorization_reciprocal','goods_authorization_movement_reciprocal'] loop
  if not exists(select 1 from pg_constraint where conname=t and contype='f' and convalidated and condeferrable and condeferred) then raise exception 'Missing deferred reciprocal FK %',t;end if;
 end loop;
 if not exists(select 1 from pg_constraint where conname='goods_movement_authorization_scope' and contype='f' and convalidated) then raise exception 'Missing authorization scope FK';end if;
end $$;
rollback;
select 'F18.05 14 RPCs, ten private helpers, RLS, trigger, indexes and reciprocal FK contract passed' as result;
