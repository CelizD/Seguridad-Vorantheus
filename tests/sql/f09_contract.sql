\set ON_ERROR_STOP on
begin;
do $$
declare t text;f text;r text;priv text;
begin
 foreach t in array array['supervision_records','supervision_visits','supervision_findings','supervision_finding_events','supervision_finding_photos'] loop
  if not exists(select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='sv_private' and c.relname=t and c.relrowsecurity) then raise exception 'Missing RLS %',t;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   foreach priv in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
    if has_table_privilege(r,'sv_private.'||t,priv) then raise exception 'Direct table grant % % %',t,r,priv;end if;
   end loop;
   if has_any_column_privilege(r,'sv_private.'||t,'SELECT,INSERT,UPDATE,REFERENCES') then raise exception 'Direct column grant % %',t,r;end if;
  end loop;
 end loop;
 foreach f in array array[
 'submit_supervision(uuid,uuid,uuid,text,text,text,text,text)','list_supervisions(uuid,uuid,uuid)',
 'list_supervision_candidates(uuid,uuid,uuid)','plan_supervision_visit(uuid,uuid,uuid,uuid,timestamp,timestamp,text)','cancel_supervision_visit(uuid,uuid,uuid)','complete_supervision_visit(uuid,uuid,uuid,uuid,text,text,text,text,text)','list_supervision_visits(uuid,uuid,uuid)',
 'get_supervision_finding_source(uuid,uuid,uuid)','create_supervision_finding(uuid,uuid,uuid,text,text,text)','transition_supervision_finding(uuid,uuid,uuid,uuid,text,text,uuid,timestamp,text,integer)','list_supervision_findings(uuid,uuid,uuid)',
 'get_supervision_finding_detail(uuid,uuid,uuid)','list_supervision_finding_history(uuid,uuid,uuid,integer)','list_supervision_finding_photos(uuid,uuid,uuid)','save_supervision_finding_photo(uuid,uuid,uuid,integer,uuid,text,integer,text)','get_supervision_finding_photo(uuid,uuid,uuid,uuid,text)'] loop
  if not has_function_privilege('authenticated','public.'||f,'EXECUTE') or has_function_privilege('anon','public.'||f,'EXECUTE') or has_function_privilege('service_role','public.'||f,'EXECUTE') then raise exception 'RPC grant %',f;end if;
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) as setting(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
 end loop;
 foreach f in array array['seed_supervision_module()','supervision_access(uuid,uuid)','lock_supervision_visit_scope(uuid,uuid)','supervision_issue_items(sv_private.supervision_records)','supervision_finding_read(uuid,uuid,uuid)','supervision_photo_can_upload(sv_private.supervision_findings,text)'] loop
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'sv_private.'||f,'EXECUTE') then raise exception 'Helper grant % %',f,r;end if;
  end loop;
 end loop;
 -- Unique scope and revision contracts are required, not just application validation.
 foreach t in array array['supervision_records_organization_id_request_id_key','supervision_visits_organization_id_request_id_key','supervision_visits_report_id_key','supervision_findings_organization_id_report_id_item_key','supervision_finding_events_finding_id_expected_revision_key','supervision_finding_events_organization_id_request_id_key','supervision_finding_photos_organization_id_request_id_key'] loop
  if not exists(select 1 from pg_index i join pg_class c on c.oid=i.indexrelid join pg_namespace n on n.oid=c.relnamespace where n.nspname='sv_private' and c.relname=t and i.indisunique and i.indisvalid) then raise exception 'Missing uniqueness %',t;end if;
 end loop;
end $$;
rollback;
select 'F09.05 supervision security contract passed' as result;
