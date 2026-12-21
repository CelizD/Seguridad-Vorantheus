\set ON_ERROR_STOP on
begin;
do $$
declare t text;fn text;r text;priv text;
begin
 foreach t in array array['shift_handovers','handover_photos','handover_signatures','handover_master_reports'] loop
  if not exists(select 1 from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid=c.relnamespace where n.nspname='sv_private' and c.relname=t and c.relrowsecurity) then raise exception 'Missing RLS: %',t;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   foreach priv in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
    if has_table_privilege(r,'sv_private.'||t,priv) then raise exception 'Unexpected table grant: % % %',t,r,priv;end if;
   end loop;
  end loop;
 end loop;
 foreach fn in array array[
 'list_handover_candidates(uuid,uuid)','prepare_shift_handover(uuid,uuid,uuid,uuid)','acknowledge_shift_handover(uuid,uuid,uuid,uuid)','list_shift_handovers(uuid,uuid,boolean,integer)',
 'save_handover_photo(uuid,uuid,text,uuid,text,integer,text)','list_handover_photo_status(uuid,uuid[],boolean)','get_handover_photo_file(uuid,uuid,text,boolean,text)',
 'save_handover_signature(uuid,uuid,text,uuid,text,text,text)','list_handover_signature_status(uuid,uuid[],boolean)',
 'list_handover_master_status(uuid,uuid[],boolean)','prepare_handover_master(uuid,uuid,text)','commit_handover_master(uuid,uuid,text,text,text)','get_handover_master_file(uuid,uuid,text)'] loop
  if not has_function_privilege('authenticated','public.'||fn,'EXECUTE') or has_function_privilege('anon','public.'||fn,'EXECUTE') or has_function_privilege('service_role','public.'||fn,'EXECUTE') then raise exception 'Unexpected RPC grant: %',fn;end if;
  if not exists(select 1 from pg_catalog.pg_proc p where p.oid=to_regprocedure('public.'||fn) and p.prosecdef and exists(select 1 from unnest(p.proconfig) as setting(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'Missing hardened RPC configuration: %',fn;end if;
 end loop;
 foreach fn in array array['valid_handover_strokes(text)','handover_photo_digest()','master_report_meta(uuid,uuid)','master_report_ready(sv_private.shift_handovers)','master_report_scope(uuid,uuid)','master_report_manifest(sv_private.shift_handovers)'] loop
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'sv_private.'||fn,'EXECUTE') then raise exception 'Unexpected helper grant: % %',fn,r;end if;
  end loop;
 end loop;
end $$;
rollback;
