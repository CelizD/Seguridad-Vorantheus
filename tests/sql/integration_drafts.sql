\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000991','auto-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000992','auto-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000993','auto-guard@example.test',now()),
('00000000-0000-4000-8000-000000000994','auto-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000995','auto-supervisor@example.test',now());
set local role service_role;
select set_config('visitors.a',public.provision_organization('90000000-0000-4000-8000-000000000991','Automation A','00000000-0000-4000-8000-000000000991')::text,true);
select set_config('visitors.b',public.provision_organization('90000000-0000-4000-8000-000000000992','Automation B','00000000-0000-4000-8000-000000000992')::text,true);
reset role;
select set_config('visitors.site','92000000-0000-4000-8000-000000000991',true);
select set_config('visitors.other_site','92000000-0000-4000-8000-000000000992',true);
select set_config('visitors.bsite','92000000-0000-4000-8000-000000000993',true);
select set_config('visitors.post','93000000-0000-4000-8000-000000000991',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000000993','guard'),
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000000994','guard'),
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000000995','supervisor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000991',current_setting('visitors.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000992',current_setting('visitors.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('visitors.site')::uuid,current_setting('visitors.a')::uuid,'91000000-0000-4000-8000-000000000991','Site A1'),
(current_setting('visitors.other_site')::uuid,current_setting('visitors.a')::uuid,'91000000-0000-4000-8000-000000000991','Site A2'),
(current_setting('visitors.bsite')::uuid,current_setting('visitors.b')::uuid,'91000000-0000-4000-8000-000000000992','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('visitors.post')::uuid,current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000000992',current_setting('visitors.a')::uuid,current_setting('visitors.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000000993',current_setting('visitors.b')::uuid,current_setting('visitors.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000000995'),
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000000993'),
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000000994');
update public.organization_members set role='admin' where organization_id=current_setting('visitors.a')::uuid and user_id='00000000-0000-4000-8000-000000000994';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;o uuid:=current_setting('visitors.other_site')::uuid;k uuid:=gen_random_uuid();c uuid;v uuid;
begin
 if (select enabled from public.organization_modules where organization_id=a and module_key='integrations') is distinct from false then raise exception 'Default not disabled';end if;
 begin perform public.list_integration_drafts(a,s,null);raise exception 'Disabled read';exception when insufficient_privilege then null;end;
 begin perform public.create_integration_draft(a,s,k,'QSS-01','qss','maintenance_reference','sandbox');raise exception 'Disabled create';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key='integrations';
 begin perform public.create_integration_draft(a,s,k,'http://example.test','qss','maintenance_reference','sandbox');raise exception 'Endpoint accepted';exception when invalid_parameter_value then null;end;
 begin perform public.create_integration_draft(a,s,k,'QSS-01','custom','maintenance_reference','sandbox');raise exception 'Provider accepted';exception when invalid_parameter_value then null;end;
 begin perform public.create_integration_draft(a,s,k,'QSS-01','qss','write_order','sandbox');raise exception 'Write purpose accepted';exception when invalid_parameter_value then null;end;
 begin perform public.create_integration_draft(a,s,k,'QSS-01','qss','maintenance_reference','live');raise exception 'Live mode accepted';exception when invalid_parameter_value then null;end;
 begin perform public.create_integration_draft(a,current_setting('visitors.bsite')::uuid,k,'QSS-01','qss','maintenance_reference','sandbox');raise exception 'Foreign site accepted';exception when insufficient_privilege then null;end;
 begin perform public.create_integration_draft(a,s,k,'QSS-01','qss','maintenance_reference','sandbox');raise exception 'Rollback' using errcode='P1601';exception when sqlstate 'P1601' then null;end;
 c:=public.create_integration_draft(a,s,k,' qss-01 ','qss','maintenance_reference','sandbox');
 if c is distinct from public.create_integration_draft(a,s,k,'QSS-01','qss','maintenance_reference','sandbox') then raise exception 'Replay changed';end if;
 begin perform public.create_integration_draft(a,s,k,'QSS-02','qss','maintenance_reference','sandbox');raise exception 'Request conflict';exception when unique_violation then null;end;
 begin perform public.create_integration_draft(a,s,gen_random_uuid(),'QSS-02','qss','maintenance_reference','sandbox');raise exception 'Two open drafts';exception when unique_violation then null;end;
 begin perform public.create_integration_draft(a,o,k,'QSS-01','qss','maintenance_reference','sandbox');raise exception 'Request reused at site';exception when unique_violation then null;end;
 perform public.create_integration_draft(a,o,gen_random_uuid(),'QSS-01','qss','maintenance_reference','sandbox');
 if not exists(select 1 from public.list_integration_drafts(a,s,null) where draft_id=c and integration_code='QSS-01' and provider='qss' and purpose='maintenance_reference' and mode='sandbox' and connection_state='not_connected' and archived_at is null) then raise exception 'Draft missing';end if;
 begin perform public.archive_integration_draft(a,o,c);raise exception 'Wrong site archive';exception when insufficient_privilege then null;end;
 perform public.archive_integration_draft(a,s,c);perform public.archive_integration_draft(a,s,c);
 if c is distinct from public.create_integration_draft(a,s,k,'QSS-01','qss','maintenance_reference','sandbox') then raise exception 'Archived replay';end if;
 begin perform public.create_integration_draft(a,s,gen_random_uuid(),'QSS-01','qss','maintenance_reference','sandbox');raise exception 'Archived code reused';exception when unique_violation then null;end;
 v:=public.create_integration_draft(a,s,gen_random_uuid(),'QSS-02','qss','maintenance_reference','sandbox');
 if (select count(*) from public.list_integration_drafts(a,s,null))<>2 or (select count(*) from public.list_integration_drafts(a,s,'QSS-01') where draft_id=v)<>1 then raise exception 'Pagination/scope';end if;
 begin perform public.list_integration_drafts(a,s,'<');raise exception 'Invalid cursor';exception when invalid_parameter_value then null;end;
 perform set_config('int.arch',c::text,true);perform set_config('int.open',v::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000994',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;
begin
 if (select count(*) from public.list_integration_drafts(a,s,null))<>2 then raise exception 'Admin cannot read';end if;
 begin perform public.create_integration_draft(a,s,gen_random_uuid(),'OTHER','qss','maintenance_reference','sandbox');raise exception 'Admin created';exception when insufficient_privilege then null;end;
 begin perform public.archive_integration_draft(a,s,current_setting('int.open')::uuid);raise exception 'Admin archive';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=false where organization_id=a and module_key='integrations';
 if (select enabled from public.organization_modules where organization_id=a and module_key='integrations') is distinct from true then raise exception 'Admin modified preference';end if;
end $$;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;u uuid;
begin
 foreach u in array array['00000000-0000-4000-8000-000000000993'::uuid,'00000000-0000-4000-8000-000000000995'::uuid,'00000000-0000-4000-8000-000000000992'::uuid] loop
  perform set_config('request.jwt.claim.sub',u::text,true);
  begin perform public.list_integration_drafts(a,s,null);raise exception 'Forbidden role read';exception when insufficient_privilege then null;end;
  begin perform public.create_integration_draft(a,s,gen_random_uuid(),'OTHER','qss','maintenance_reference','sandbox');raise exception 'Forbidden role create';exception when insufficient_privilege then null;end;
  begin perform public.archive_integration_draft(a,s,current_setting('int.open')::uuid);raise exception 'Forbidden role archive';exception when insufficient_privilege then null;end;
 end loop;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000992',true);
do $$ declare b uuid:=current_setting('visitors.b')::uuid;s uuid:=current_setting('visitors.bsite')::uuid;
begin
 if (select enabled from public.organization_modules where organization_id=b and module_key='integrations') is distinct from false then raise exception 'Tenant B default';end if;
 update public.organization_modules set enabled=true where organization_id=b and module_key='integrations';
 perform public.create_integration_draft(b,s,gen_random_uuid(),'QSS-01','qss','maintenance_reference','sandbox');
 if (select count(*) from public.list_integration_drafts(b,s,null))<>1 then raise exception 'Tenant B scope';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
update public.organization_modules set enabled=false where organization_id=current_setting('visitors.a')::uuid and module_key='integrations';
do $$ begin
 begin perform public.list_integration_drafts(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,null);raise exception 'Disabled read accepted';exception when insufficient_privilege then null;end;
 begin perform public.archive_integration_draft(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('int.open')::uuid);raise exception 'Disabled archive accepted';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;v uuid:=current_setting('int.open')::uuid;r text;fn text;
begin
 if (select count(*) from sv_private.integration_drafts)<>4 or (select count(*) from sv_private.audit_events where entity_type='integration_draft')<>5 then raise exception 'Wrong draft/audit counts';end if;
 if exists(select 1 from sv_private.integration_drafts where connection_state<>'not_connected' or mode<>'sandbox') or exists(select 1 from sv_private.equipment_maintenance) or exists(select 1 from sv_private.automation_simulations) or exists(select 1 from sv_private.communication_messages) then raise exception 'External/operational action';end if;
 begin update sv_private.integration_drafts set connection_state='connected' where id=v;raise exception 'Connected update';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.integration_drafts where id=v;raise exception 'Delete';exception when object_not_in_prerequisite_state then null;end;
 begin insert into sv_private.integration_drafts(organization_id,site_id,integration_code,provider,purpose,mode,connection_state,created_by,request_id)
 values(a,s,'ILLEGAL','qss','maintenance_reference','sandbox','connected',gen_random_uuid(),gen_random_uuid());raise exception 'Connected insert';exception when check_violation then null;end;
 if not exists(select 1 from pg_class where oid='sv_private.integration_drafts'::regclass and relrowsecurity) then raise exception 'RLS missing';end if;
 foreach r in array array['anon','authenticated','service_role'] loop
  if has_table_privilege(r,'sv_private.integration_drafts','SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') or has_any_column_privilege(r,'sv_private.integration_drafts','SELECT,INSERT,UPDATE,REFERENCES') then raise exception 'Direct grant %',r;end if;
  foreach fn in array array['seed_integrations_module()','guard_integration_draft()','integration_draft_access(uuid,uuid)','lock_integration_owner(uuid,uuid)'] loop
   if has_function_privilege(r,'sv_private.'||fn,'EXECUTE') then raise exception 'Helper exposed %',fn;end if;
  end loop;
  foreach fn in array array['create_integration_draft(uuid,uuid,uuid,text,text,text,text)','archive_integration_draft(uuid,uuid,uuid)','list_integration_drafts(uuid,uuid,text)'] loop
   if has_function_privilege(r,'public.'||fn,'EXECUTE') is distinct from (r='authenticated') then raise exception 'RPC grant %',fn;end if;
  end loop;
 end loop;
 if (select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname like '%integration%draft%')<>4 then raise exception 'Unexpected RPC';end if;
end $$;
rollback;
select 'F16.01 optional QSS drafts, roles, tenant isolation, immutable disconnected state and audit passed' as result;
