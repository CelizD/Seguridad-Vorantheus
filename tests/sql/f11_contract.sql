\set ON_ERROR_STOP on
begin;
do $$
declare t text;f text;r text;priv text;
begin
 foreach t in array array['visitor_preregistrations','visitor_invitations','visitor_visits'] loop
  if not exists(select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='sv_private' and c.relname=t and c.relrowsecurity) then raise exception 'Missing RLS %',t;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   foreach priv in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
    if has_table_privilege(r,'sv_private.'||t,priv) then raise exception 'Direct table grant % % %',t,r,priv;end if;
   end loop;
   if has_any_column_privilege(r,'sv_private.'||t,'SELECT,INSERT,UPDATE,REFERENCES') then raise exception 'Direct column grant % %',t,r;end if;
  end loop;
 end loop;
 foreach f in array array[
 'create_visitor_preregistration(uuid,uuid,uuid,uuid,text,text,timestamp,timestamp,text)','cancel_visitor_preregistration(uuid,uuid,uuid)','list_visitor_preregistrations(uuid,uuid,text,uuid)',
 'issue_visitor_invitation(uuid,uuid,uuid,uuid)','revoke_visitor_invitation(uuid,uuid,uuid,uuid)','get_visitor_invitation_history(uuid,uuid,uuid)','list_shift_visitor_invitations(uuid,uuid,integer)','resolve_visitor_invitation(uuid,uuid,uuid)',
 'confirm_visitor_arrival(uuid,uuid,uuid,uuid,boolean)','report_visitor_preregistrations(uuid,uuid,date,date,uuid,text,integer)','export_visitor_preregistrations(uuid,uuid,date,date,uuid,text)',
 'register_visitor_entry(uuid,uuid,uuid,text,text)','register_visitor_exit(uuid,uuid,uuid,uuid)','list_visitors_on_shift(uuid,uuid,integer)','list_site_visitors(uuid,uuid,text,integer)'] loop
  if not has_function_privilege('authenticated','public.'||f,'EXECUTE') or has_function_privilege('anon','public.'||f,'EXECUTE') or has_function_privilege('service_role','public.'||f,'EXECUTE') then raise exception 'RPC grant %',f;end if;
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) as setting(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
 end loop;
 foreach f in array array['seed_preregistration_module()','guard_preregistration()','preregistration_access(uuid,uuid)','lock_preregistration_manager(uuid,uuid)','guard_visitor_invitation()','preregistration_operator_shift(uuid,uuid)','guard_arrival_link()','visitor_preregistration_report(uuid,uuid,date,date,uuid,text,integer,integer,boolean)','visitor_lock_shift(uuid,uuid)'] loop
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'sv_private.'||f,'EXECUTE') then raise exception 'Helper grant % %',f,r;end if;
  end loop;
 end loop;

 foreach t in array array['visitor_one_live_invitation','visitor_arrival_unique','visitor_arrival_receipt_key','preregistration_reciprocal_key','visitor_invitation_scope_key'] loop
  if not exists(select 1 from pg_index i join pg_class c on c.oid=i.indexrelid join pg_namespace n on n.oid=c.relnamespace where n.nspname='sv_private' and c.relname=t and i.indisunique and i.indisvalid) then raise exception 'Missing uniqueness %',t;end if;
 end loop;
 foreach t in array array['visitor_arrival_scope','visitor_arrival_pair','preregistration_arrival_receipt','preregistration_arrival_not_cancelled','visitor_arrival_reciprocal'] loop
  if not exists(select 1 from pg_constraint c join pg_namespace n on n.oid=c.connamespace where n.nspname='sv_private' and c.conname=t and c.convalidated) then raise exception 'Missing constraint %',t;end if;
 end loop;
 if not exists(select 1 from pg_constraint where conname='visitor_arrival_reciprocal' and condeferrable and condeferred and contype='f') then raise exception 'Missing deferred reciprocal FK';end if;
 foreach t in array array['preregistration_immutable','visitor_invitation_immutable','visitor_arrival_immutable'] loop
  if not exists(select 1 from pg_trigger where tgname=t and not tgisinternal and tgenabled='O') then raise exception 'Missing immutable trigger %',t;end if;
 end loop;
end $$;
rollback;
select 'F11.05 visitor security contract passed' as result;
