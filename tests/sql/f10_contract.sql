\set ON_ERROR_STOP on
begin;
do $$
declare t text;f text;r text;priv text;
begin
 foreach t in array array['form_templates','form_template_versions','form_responses','form_assignments','form_response_photos'] loop
  if not exists(select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='sv_private' and c.relname=t and c.relrowsecurity) then raise exception 'Missing RLS %',t;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   foreach priv in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
    if has_table_privilege(r,'sv_private.'||t,priv) then raise exception 'Direct table grant % % %',t,r,priv;end if;
   end loop;
   if has_any_column_privilege(r,'sv_private.'||t,'SELECT,INSERT,UPDATE,REFERENCES') then raise exception 'Direct column grant % %',t,r;end if;
  end loop;
 end loop;
 foreach f in array array[
 'create_form_template(uuid,uuid,text,text,jsonb)','save_form_draft(uuid,uuid,uuid,integer,text,jsonb)','publish_form_template(uuid,uuid,uuid,integer)','list_form_templates(uuid,uuid,text)','get_form_template(uuid,uuid,uuid,integer)','validate_form_preview(uuid,uuid,uuid,integer,jsonb)',
 'submit_form_response(uuid,uuid,uuid,uuid,uuid,jsonb)','list_form_recipients(uuid,uuid,uuid)','assign_form(uuid,uuid,uuid,uuid,uuid,uuid)','cancel_form_assignment(uuid,uuid,uuid)','list_form_assignments(uuid,uuid,uuid,uuid,uuid)','list_my_form_assignments(uuid,uuid)','get_my_form_assignment(uuid,uuid)','submit_assigned_form(uuid,uuid,jsonb)',
 'list_form_responses(uuid,uuid,uuid,uuid)','get_form_response(uuid,uuid,uuid)','list_form_response_photos(uuid,uuid,uuid)','save_form_response_photo(uuid,uuid,uuid,uuid,text,integer,text)','get_form_response_photo(uuid,uuid,uuid,uuid,text)','export_form_response(uuid,uuid,uuid)'] loop
  if not has_function_privilege('authenticated','public.'||f,'EXECUTE') or has_function_privilege('anon','public.'||f,'EXECUTE') or has_function_privilege('service_role','public.'||f,'EXECUTE') then raise exception 'RPC grant %',f;end if;
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) as setting(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
 end loop;
 foreach f in array array['seed_forms_module()','guard_published_form_version()','form_schema_valid(jsonb)','form_answers_valid(jsonb,jsonb)','form_access(uuid,uuid)','lock_form_manager(uuid,uuid)','check_form_definition(text,jsonb)','guard_form_response()','lock_form_capture_scope(uuid,uuid)','form_recipient_eligible(uuid,uuid,uuid)','lock_form_recipient(uuid,uuid,uuid)','form_inbox_access(uuid)','form_response_access(uuid,uuid)','read_form_response(uuid,uuid,uuid)','guard_form_assignment()'] loop
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'sv_private.'||f,'EXECUTE') then raise exception 'Helper grant % %',f,r;end if;
  end loop;
 end loop;
 -- Unique scope and revision contracts are required, not just application validation.
 foreach t in array array['form_one_draft','form_direct_response_request','form_responses_assignment_id_key','form_response_photos_response_id_slot_key','form_response_photos_organization_id_actor_id_request_id_key'] loop
  if not exists(select 1 from pg_index i join pg_class c on c.oid=i.indexrelid join pg_namespace n on n.oid=c.relnamespace where n.nspname='sv_private' and c.relname=t and i.indisunique and i.indisvalid) then raise exception 'Missing uniqueness %',t;end if;
 end loop;
 foreach t in array array['form_version_immutable','form_response_immutable','form_assignment_immutable','form_response_photo_immutable'] loop
  if not exists(select 1 from pg_trigger where tgname=t and not tgisinternal and tgenabled='O') then raise exception 'Missing immutable trigger %',t;end if;
 end loop;
end $$;
rollback;
select 'F10.05 forms security contract passed' as result;
