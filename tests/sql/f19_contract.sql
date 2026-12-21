\set ON_ERROR_STOP on
begin read only;
do $$ declare f text;r text;t text;priv text;expected_vol text;
begin
 foreach f in array array[
 'register_parcel_receiving_point(uuid,uuid,uuid,uuid)','retire_parcel_receiving_point(uuid,uuid,uuid)','list_parcel_receiving_points(uuid,uuid,uuid,text)',
 'can_receive_parcels(uuid,uuid)','record_parcel_receipt(uuid,uuid,uuid,text,text,text,text,text,boolean)','list_shift_parcel_receipts(uuid,uuid)',
 'create_parcel_delivery_authorization(uuid,uuid,uuid,uuid,integer)','revoke_parcel_delivery_authorization(uuid,uuid,uuid)','list_parcel_custody(uuid,uuid,uuid)',
 'validate_parcel_delivery(uuid,uuid,uuid)','record_parcel_delivery(uuid,uuid,uuid,uuid,boolean)',
 'list_parcel_history(uuid,uuid,integer,timestamptz,uuid,text)','get_parcel_report(uuid,uuid,integer)','export_parcel_report(uuid,uuid,integer)'] loop
  expected_vol:=case when f like 'list_%' or f like 'get_%' or f like 'validate_%' or f like 'can_%' then 's' else 'v' end;
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and p.provolatile::text=expected_vol and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'public.'||f,'EXECUTE') is distinct from (r='authenticated') then raise exception 'RPC grant % %',f,r;end if;
  end loop;
 end loop;
 if (select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname like '%parcel%')<>14 then raise exception 'Unexpected parcel RPC or overload';end if;
 foreach f in array array['seed_parcels_module()','guard_parcel_receiving_point()','parcel_receiving_point_access(uuid,uuid)','lock_parcel_manager(uuid,uuid)','guard_parcel_receipt()','lock_parcel_operator_shift(uuid,uuid)','read_parcel_operator_shift(uuid,uuid)','guard_parcel_delivery_authorization()','require_parcel_history(uuid,uuid,integer)','parcel_report(uuid,uuid,integer)'] loop
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('sv_private.'||f) and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'Missing or unsafe helper %',f;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'sv_private.'||f,'EXECUTE') then raise exception 'Private helper exposed % %',f,r;end if;
  end loop;
 end loop;
 foreach t in array array['parcel_receiving_points','parcel_receipts','parcel_delivery_authorizations','work_shifts','audit_events'] loop
  if not exists(select 1 from pg_class c where c.oid=to_regclass('sv_private.'||t) and c.relrowsecurity) then raise exception 'Source RLS %',t;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   foreach priv in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
    if has_table_privilege(r,'sv_private.'||t,priv) then raise exception 'Direct source privilege % % %',t,r,priv;end if;
   end loop;
   if has_any_column_privilege(r,'sv_private.'||t,'SELECT,INSERT,UPDATE,REFERENCES') then raise exception 'Direct source column privilege % %',t,r;end if;
  end loop;
 end loop;
 if not exists(select 1 from pg_trigger where tgname='organization_parcels_module' and tgrelid='public.organizations'::regclass and not tgisinternal and tgenabled='O') then raise exception 'Missing opt-in trigger';end if;
 foreach t in array array['parcel_receiving_point_immutable','parcel_receipt_immutable','parcel_delivery_authorization_immutable'] loop
  if not exists(select 1 from pg_trigger where tgname=t and not tgisinternal and tgenabled='O') then raise exception 'Missing immutable trigger %',t;end if;
 end loop;
 foreach t in array array['parcel_receiving_point_active_post','parcel_receiving_point_site_cursor','parcel_receipt_shift_recent','parcel_receipt_site_recent','parcel_delivery_current','parcel_delivery_site_recent','parcel_delivery_site_delivered'] loop
  if not exists(select 1 from pg_index i where i.indexrelid=to_regclass('sv_private.'||t) and i.indisvalid and i.indisready) then raise exception 'Missing valid index %',t;end if;
 end loop;
 if not exists(select 1 from pg_index where indexrelid='sv_private.parcel_delivery_current'::regclass and indisunique and indpred is not null) then raise exception 'Missing single delivery slot';end if;
 if (select count(*) from pg_constraint where conrelid='sv_private.parcel_delivery_authorizations'::regclass and contype='f' and convalidated and confrelid in ('sv_private.parcel_receipts'::regclass,'sv_private.work_shifts'::regclass))<>2 then raise exception 'Missing scoped delivery foreign keys';end if;
 if (select count(*) from pg_constraint where conrelid='sv_private.parcel_receipts'::regclass and contype='f' and convalidated and confrelid in ('sv_private.parcel_receiving_points'::regclass,'sv_private.work_shifts'::regclass))<>2 then raise exception 'Missing scoped receipt foreign keys';end if;
end $$;
rollback;
select 'F19.05 14 RPCs, ten private helpers, RLS, triggers, indexes and scoped FK contract passed' as result;
