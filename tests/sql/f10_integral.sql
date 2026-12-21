\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000491','fi-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000492','fi-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000493','fi-guard@example.test',now()),
('00000000-0000-4000-8000-000000000494','fi-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000495','fi-supervisor@example.test',now()),
('00000000-0000-4000-8000-000000000496','fi-monitor@example.test',now()),
('00000000-0000-4000-8000-000000000497','fi-client@example.test',now());
set local role service_role;
select set_config('hp.a',public.provision_organization('90000000-0000-4000-8000-000000000491','Patrol A','00000000-0000-4000-8000-000000000491')::text,true);
select set_config('hp.b',public.provision_organization('90000000-0000-4000-8000-000000000492','Patrol B','00000000-0000-4000-8000-000000000492')::text,true);
reset role;
select set_config('hp.site','92000000-0000-4000-8000-000000000491',true);
select set_config('hp.other_site','92000000-0000-4000-8000-000000000492',true);
select set_config('hp.bsite','92000000-0000-4000-8000-000000000493',true);
select set_config('hp.post','93000000-0000-4000-8000-000000000491',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000493','guard'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000494','admin'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000495','supervisor'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000496','monitor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000491',current_setting('hp.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000492',current_setting('hp.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('hp.site')::uuid,current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000491','Site A1'),
(current_setting('hp.other_site')::uuid,current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000491','Site A2'),
(current_setting('hp.bsite')::uuid,current_setting('hp.b')::uuid,'91000000-0000-4000-8000-000000000492','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('hp.post')::uuid,current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000000492',current_setting('hp.a')::uuid,current_setting('hp.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000000493',current_setting('hp.b')::uuid,current_setting('hp.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000495'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000493'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000494'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000496');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000491',true);
select set_config('ft.fields','[{"key":"name","label":"Identificador","type":"text","required":true,"min":2,"max":8},{"key":"notes","label":"Observaciones","type":"long_text","required":false,"max":20},{"key":"score","label":"Puntuación","type":"number","required":true,"min":0,"max":10},{"key":"checked","label":"Revisado","type":"boolean","required":true},{"key":"date","label":"Fecha","type":"date","required":true},{"key":"result","label":"Resultado","type":"select","required":true,"options":["Conforme","Observación"]}]',true);
select set_config('ft.answers','{"name":"AB","score":0,"checked":false,"date":"2024-02-29","result":"Conforme"}',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;i uuid;v uuid;k uuid:=gen_random_uuid();f jsonb:=current_setting('ft.fields')::jsonb;ans jsonb:=current_setting('ft.answers')::jsonb;
begin
 update public.organization_modules set enabled=true where organization_id=a and module_key='forms';
 i:=public.create_form_template(a,si,'INTEGRAL','Integral',f);perform public.publish_form_template(a,si,i,0);
 v:=(public.get_form_template(a,si,i,1)->>'version_id')::uuid;
 if public.validate_form_preview(a,si,i,1,ans||'{"date":"not-a-date"}'::jsonb) then raise exception 'Invalid date preview accepted';end if;
 perform public.assign_form(a,si,i,v,'00000000-0000-4000-8000-000000000495',k);
 perform public.save_form_draft(a,si,i,1,'Changed',jsonb_set(f,'{0,max}','12'::jsonb));perform public.publish_form_template(a,si,i,2);
 perform set_config('fi.i',i::text,true);perform set_config('fi.v',v::text,true);perform set_config('fi.k',k::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000495',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;i uuid:=current_setting('fi.i')::uuid;v uuid:=current_setting('fi.v')::uuid;k uuid:=current_setting('fi.k')::uuid;ans jsonb:=current_setting('ft.answers')::jsonb;direct jsonb;assigned jsonb;
begin
 -- The same UUID in both namespaces is safe and produces distinct immutable receipts.
 direct:=public.submit_form_response(a,si,i,v,k,ans);
 assigned:=public.submit_assigned_form(a,k,ans);
 if direct->>'response_id'=assigned->>'response_id' or public.submit_form_response(a,si,i,v,k,ans) is distinct from direct or public.submit_assigned_form(a,k,ans) is distinct from assigned then raise exception 'Identity namespace collision';end if;
 if public.get_form_response(a,si,(assigned->>'response_id')::uuid)->>'version_no' is distinct from '1' then raise exception 'Published version drift';end if;
 if public.get_my_form_assignment(a,k)->>'status' is distinct from 'submitted' then raise exception 'Assignment status missing';end if;
 perform set_config('fi.assigned',assigned->>'response_id',true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000491',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;r uuid:=current_setting('fi.assigned')::uuid;j jsonb;
begin
 if (select count(*) from public.list_form_responses(a,si,null,null))<>2 then raise exception 'Wrong response count';end if;
 j:=public.export_form_response(a,si,r);
 if j->'response'->'fields' is distinct from current_setting('ft.fields')::jsonb or j->'response'->'answers' is distinct from current_setting('ft.answers')::jsonb or j->'response'->>'assignment_id' is distinct from current_setting('fi.k') then raise exception 'Export changed original response';end if;
 begin perform public.cancel_form_assignment(a,si,current_setting('fi.k')::uuid);raise exception 'Completed assignment cancelled';exception when object_not_in_prerequisite_state then null;end;
 update public.organization_modules set enabled=false where organization_id=a and module_key='forms';
 begin perform public.export_form_response(a,si,r);raise exception 'Disabled module export';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('hp.a')::uuid;
begin
 begin update sv_private.form_assignments set assigned_to='00000000-0000-4000-8000-000000000493' where organization_id=a;raise exception 'Assignment identity mutable';exception when object_not_in_prerequisite_state then null;end;
 begin update sv_private.form_assignments set cancelled_at=clock_timestamp(),cancelled_by=assigned_by where organization_id=a;raise exception 'Completed assignment mutable';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.form_assignments where organization_id=a;raise exception 'Assignment deleted';exception when object_not_in_prerequisite_state then null;end;
 if (select count(*) from sv_private.form_responses where organization_id=a)<>2 or (select count(*) from sv_private.audit_events where organization_id=a and entity_type='form_response' and action='submit')<>2 or (select count(*) from sv_private.audit_events where organization_id=a and action='export')<>1 then raise exception 'Wrong audit/cardinality';end if;
end $$;
rollback;
select 'F10.05 integral version-to-export checks passed' as result;
