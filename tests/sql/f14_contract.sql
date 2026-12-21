\set ON_ERROR_STOP on
begin;
do $$
declare t text;f text;r text;priv text;
begin
 foreach t in array array['communication_channels','communication_messages','communication_read_receipts'] loop
  if not exists(select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='sv_private' and c.relname=t and c.relrowsecurity) then raise exception 'Missing RLS %',t;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   foreach priv in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
    if has_table_privilege(r,'sv_private.'||t,priv) then raise exception 'Direct privilege % % %',t,r,priv;end if;
   end loop;
   if has_any_column_privilege(r,'sv_private.'||t,'SELECT,INSERT,UPDATE,REFERENCES') then raise exception 'Direct column privilege % %',t,r;end if;
  end loop;
 end loop;
 foreach f in array array['create_communication_channel(uuid,uuid,uuid,text,text)','archive_communication_channel(uuid,uuid,uuid)','list_communication_channels(uuid,uuid,text)','post_communication_message(uuid,uuid,uuid,uuid,text)','read_communication_thread(uuid,uuid,uuid,uuid)','acknowledge_communication_read(uuid,uuid,uuid,uuid,boolean)','read_communication_inbox_thread(uuid,uuid,uuid,uuid)','list_communication_inbox(uuid,uuid,text)','list_communication_history(uuid,uuid,date,date,text,text,text,uuid)'] loop
  if not has_function_privilege('authenticated','public.'||f,'EXECUTE') or has_function_privilege('anon','public.'||f,'EXECUTE') or has_function_privilege('service_role','public.'||f,'EXECUTE') then raise exception 'RPC grant %',f;end if;
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
 end loop;
 if (select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname like '%communication%')<>9 then raise exception 'Unexpected communication RPC or overload';end if;
 foreach f in array array['seed_communication_module()','guard_communication_channel()','communication_channel_access(uuid,uuid)','lock_communication_manager(uuid,uuid)','guard_communication_message()','communication_can_post(text,text)','lock_communication_sender(uuid,uuid,uuid)','guard_communication_receipt()','check_communication_receipt()','lock_communication_reader(uuid,uuid,uuid)','lock_communication_site_reader(uuid,uuid)','check_communication_message()'] loop
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'sv_private.'||f,'EXECUTE') then raise exception 'Helper exposed % %',f,r;end if;
  end loop;
 end loop;
 foreach t in array array['organization_communication_module','communication_channel_immutable','communication_message_immutable','communication_message_integrity','communication_receipt_immutable','communication_receipt_integrity'] loop
  if not exists(select 1 from pg_trigger where tgname=t and not tgisinternal and tgenabled='O') then raise exception 'Missing trigger %',t;end if;
 end loop;
 if not exists(select 1 from pg_constraint where conrelid='sv_private.communication_channels'::regclass and confrelid='public.sites'::regclass and contype='f' and convalidated and cardinality(conkey)=2)
 or not exists(select 1 from pg_constraint where conrelid='sv_private.communication_messages'::regclass and confrelid='sv_private.communication_channels'::regclass and contype='f' and convalidated and cardinality(conkey)=3)
 or not exists(select 1 from pg_constraint where conrelid='sv_private.communication_read_receipts'::regclass and confrelid='sv_private.communication_messages'::regclass and contype='f' and convalidated and cardinality(conkey)=4) then raise exception 'Missing scoped FK';end if;
 if not exists(select 1 from pg_constraint where conrelid='sv_private.communication_channels'::regclass and contype='c' and convalidated and pg_get_constraintdef(oid) like '%workflow_version%') then raise exception 'Missing workflow version constraint';end if;
end $$;
rollback;
select 'F14.05 communication security contract passed' as result;
