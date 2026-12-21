\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000291','fd-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000292','fd-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000293','fd-guard@example.test',now()),
('00000000-0000-4000-8000-000000000294','fd-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000295','fd-supervisor@example.test',now()),
('00000000-0000-4000-8000-000000000296','fd-monitor@example.test',now()),
('00000000-0000-4000-8000-000000000297','fd-client@example.test',now());
set local role service_role;
select set_config('hp.a',public.provision_organization('90000000-0000-4000-8000-000000000291','Patrol A','00000000-0000-4000-8000-000000000291')::text,true);
select set_config('hp.b',public.provision_organization('90000000-0000-4000-8000-000000000292','Patrol B','00000000-0000-4000-8000-000000000292')::text,true);
reset role;
select set_config('hp.site','92000000-0000-4000-8000-000000000291',true);
select set_config('hp.other_site','92000000-0000-4000-8000-000000000292',true);
select set_config('hp.bsite','92000000-0000-4000-8000-000000000293',true);
select set_config('hp.post','93000000-0000-4000-8000-000000000291',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000293','guard'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000294','admin'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000295','supervisor'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000296','monitor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000291',current_setting('hp.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000292',current_setting('hp.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('hp.site')::uuid,current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000291','Site A1'),
(current_setting('hp.other_site')::uuid,current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000291','Site A2'),
(current_setting('hp.bsite')::uuid,current_setting('hp.b')::uuid,'91000000-0000-4000-8000-000000000292','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('hp.post')::uuid,current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000000292',current_setting('hp.a')::uuid,current_setting('hp.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000000293',current_setting('hp.b')::uuid,current_setting('hp.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000295'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000293'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000294'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000296');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000291',true);
select set_config('ft.fields','[{"key":"name","label":"Identificador","type":"text","required":true,"min":2,"max":8},{"key":"notes","label":"Observaciones","type":"long_text","required":false,"max":20},{"key":"score","label":"Puntuación","type":"number","required":true,"min":0,"max":10},{"key":"checked","label":"Revisado","type":"boolean","required":true},{"key":"date","label":"Fecha","type":"date","required":true},{"key":"result","label":"Resultado","type":"select","required":true,"options":["Conforme","Observación"]}]',true);
select set_config('ft.answers','{"name":"AB","score":0,"checked":false,"date":"2024-02-29","result":"Conforme"}',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;i uuid;v uuid;d uuid;f jsonb:=current_setting('ft.fields')::jsonb;k uuid:=gen_random_uuid();k2 uuid:=gen_random_uuid();k3 uuid:=gen_random_uuid();guard uuid:='00000000-0000-4000-8000-000000000293';sup uuid:='00000000-0000-4000-8000-000000000295';
begin
 update public.organization_modules set enabled=true where organization_id=a and module_key='forms';
 i:=public.create_form_template(a,si,'DIST','Distribución',f);
 d:=(public.get_form_template(a,si,i,1)->>'version_id')::uuid;
 begin perform public.assign_form(a,si,i,d,guard,k);raise exception 'Draft assigned';exception when insufficient_privilege then null;end;
 perform public.publish_form_template(a,si,i,0);v:=d;
 perform public.save_form_draft(a,si,i,1,'New version',jsonb_set(f,'{0,max}','12'::jsonb));
 if (select count(*) from public.list_form_recipients(a,si,null))<>2 then raise exception 'Wrong eligible recipients';end if;
 if public.assign_form(a,si,i,v,guard,k) is distinct from k or public.assign_form(a,si,i,v,guard,k) is distinct from k then raise exception 'Assignment replay failed';end if;
 begin perform public.assign_form(a,si,i,v,sup,k);raise exception 'Assignment conflict accepted';exception when unique_violation then null;end;
 begin perform public.assign_form(a,si,i,v,'00000000-0000-4000-8000-000000000296',gen_random_uuid());raise exception 'Monitor assigned';exception when insufficient_privilege then null;end;
 begin perform public.assign_form(a,si,i,v,'00000000-0000-4000-8000-000000000292',gen_random_uuid());raise exception 'Foreign recipient assigned';exception when insufficient_privilege then null;end;
 begin perform public.assign_form(a,current_setting('hp.other_site')::uuid,i,v,guard,gen_random_uuid());raise exception 'Unassigned site accepted';exception when insufficient_privilege then null;end;
 perform public.assign_form(a,si,i,v,sup,k2);
 perform public.assign_form(a,si,i,v,guard,k3);
 perform public.cancel_form_assignment(a,si,k3);perform public.cancel_form_assignment(a,si,k3);
 if (select count(*) from public.list_form_assignments(a,si,i,v,null))<>3 then raise exception 'Assignment count';end if;
 perform set_config('fd.i',i::text,true);perform set_config('fd.v',v::text,true);perform set_config('fd.k',k::text,true);perform set_config('fd.k2',k2::text,true);perform set_config('fd.k3',k3::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000293',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;i uuid:=current_setting('fd.i')::uuid;v uuid:=current_setting('fd.v')::uuid;k uuid:=current_setting('fd.k')::uuid;k2 uuid:=current_setting('fd.k2')::uuid;k3 uuid:=current_setting('fd.k3')::uuid;ans jsonb:=current_setting('ft.answers')::jsonb;r jsonb;
begin
 if (select count(*) from public.list_my_form_assignments(a,null))<>2 then raise exception 'Inbox leaked assignment';end if;
 if public.get_my_form_assignment(a,k)->'fields' is distinct from current_setting('ft.fields')::jsonb then raise exception 'Version not pinned';end if;
 if public.get_my_form_assignment(a,k3)->>'fields' is not null then raise exception 'Cancelled form fields leaked';end if;
 begin perform public.get_my_form_assignment(a,k2);raise exception 'Another recipient detail leaked';exception when insufficient_privilege then null;end;
 begin perform public.submit_assigned_form(a,k2,ans);raise exception 'Another recipient submitted';exception when insufficient_privilege then null;end;
 begin perform public.submit_assigned_form(a,k3,ans);raise exception 'Cancelled assignment submitted';exception when insufficient_privilege then null;end;
 begin perform public.submit_form_response(a,si,i,v,gen_random_uuid(),ans);raise exception 'Unassigned guard capture accepted';exception when insufficient_privilege then null;end;
 begin perform public.list_form_assignments(a,si,i,v,null);raise exception 'Guard listed assignments';exception when insufficient_privilege then null;end;
 begin perform public.assign_form(a,si,i,v,auth.uid(),gen_random_uuid());raise exception 'Guard assigned forms';exception when insufficient_privilege then null;end;
 begin perform public.cancel_form_assignment(a,si,k);raise exception 'Guard cancelled assignment';exception when insufficient_privilege then null;end;
 begin perform public.submit_assigned_form(a,k,ans||'{"date":"bad"}'::jsonb);raise exception 'Invalid data accepted';exception when invalid_parameter_value then null;end;
 r:=public.submit_assigned_form(a,k,ans);
 if r->>'version_id' is distinct from v::text or public.submit_assigned_form(a,k,ans) is distinct from r then raise exception 'Receipt replay failed';end if;
 begin perform public.submit_assigned_form(a,k,ans||'{"score":1}'::jsonb);raise exception 'Conflicting response accepted';exception when unique_violation then null;end;
 if public.get_my_form_assignment(a,k)->>'response_id' is distinct from r->>'response_id' or public.get_my_form_assignment(a,k)->>'status' is distinct from 'submitted' then raise exception 'Completion missing';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000291',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;k uuid:=current_setting('fd.k')::uuid;
begin
 begin perform public.cancel_form_assignment(a,si,k);raise exception 'Completed assignment cancelled';exception when object_not_in_prerequisite_state then null;end;
 if (select status from public.list_form_assignments(a,si,current_setting('fd.i')::uuid,current_setting('fd.v')::uuid,null) where assignment_id=k) is distinct from 'submitted' then raise exception 'Manager completion missing';end if;
 perform public.publish_form_template(a,si,current_setting('fd.i')::uuid,2);
end $$;
reset role;
delete from public.site_assignments where organization_id=current_setting('hp.a')::uuid and site_id=current_setting('hp.site')::uuid and user_id='00000000-0000-4000-8000-000000000295';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000295',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;k uuid:=current_setting('fd.k2')::uuid;ans jsonb:=current_setting('ft.answers')::jsonb;
begin
 if exists(select 1 from public.list_my_form_assignments(a,null)) then raise exception 'Revoked assignment visible';end if;
 begin perform public.get_my_form_assignment(a,k);raise exception 'Revoked detail visible';exception when insufficient_privilege then null;end;
 begin perform public.submit_assigned_form(a,k,ans);raise exception 'Revoked assignment submitted';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000292',true);
do $$ begin
 begin perform public.get_my_form_assignment(current_setting('hp.a')::uuid,current_setting('fd.k')::uuid);raise exception 'Foreign detail leaked';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('hp.a')::uuid;
begin
 if (select count(*) from sv_private.form_assignments where organization_id=a)<>3 or (select count(*) from sv_private.form_responses where organization_id=a)<>1 then raise exception 'Unexpected counts';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='form_assignment')<>4 or (select count(*) from sv_private.audit_events where organization_id=a and entity_type='form_response')<>1 then raise exception 'Unexpected audit counts';end if;
 if not exists(select 1 from sv_private.form_responses where organization_id=a and assignment_id=current_setting('fd.k')::uuid and version_id=current_setting('fd.v')::uuid and submitted_by='00000000-0000-4000-8000-000000000293') then raise exception 'Assignment response not pinned';end if;
 if exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='form_response' and (details-'site_id'-'template_id'-'version_id'-'assignment_id')<>'{}'::jsonb) then raise exception 'Answers leaked to audit';end if;
 if has_table_privilege('authenticated','sv_private.form_assignments','SELECT,INSERT,UPDATE,DELETE') or has_table_privilege('service_role','sv_private.form_assignments','SELECT,INSERT,UPDATE,DELETE') or has_function_privilege('anon','public.submit_assigned_form(uuid,uuid,jsonb)','EXECUTE') or has_function_privilege('service_role','public.assign_form(uuid,uuid,uuid,uuid,uuid,uuid)','EXECUTE') then raise exception 'Unexpected privileges';end if;
end $$;
rollback;
select 'F10.03 distribution checks passed' as result;
