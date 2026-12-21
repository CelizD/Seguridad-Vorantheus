\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000191','fr-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000192','fr-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000193','fr-guard@example.test',now()),
('00000000-0000-4000-8000-000000000194','fr-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000195','fr-supervisor@example.test',now()),
('00000000-0000-4000-8000-000000000196','fr-monitor@example.test',now()),
('00000000-0000-4000-8000-000000000197','fr-client@example.test',now());
set local role service_role;
select set_config('hp.a',public.provision_organization('90000000-0000-4000-8000-000000000191','Patrol A','00000000-0000-4000-8000-000000000191')::text,true);
select set_config('hp.b',public.provision_organization('90000000-0000-4000-8000-000000000192','Patrol B','00000000-0000-4000-8000-000000000192')::text,true);
reset role;
select set_config('hp.site','92000000-0000-4000-8000-000000000191',true);
select set_config('hp.other_site','92000000-0000-4000-8000-000000000192',true);
select set_config('hp.bsite','92000000-0000-4000-8000-000000000193',true);
select set_config('hp.post','93000000-0000-4000-8000-000000000191',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000193','guard'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000194','admin'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000195','supervisor'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000196','monitor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000191',current_setting('hp.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000192',current_setting('hp.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('hp.site')::uuid,current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000191','Site A1'),
(current_setting('hp.other_site')::uuid,current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000191','Site A2'),
(current_setting('hp.bsite')::uuid,current_setting('hp.b')::uuid,'91000000-0000-4000-8000-000000000192','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('hp.post')::uuid,current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000000192',current_setting('hp.a')::uuid,current_setting('hp.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000000193',current_setting('hp.b')::uuid,current_setting('hp.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000195'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000193'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000194'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000196');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000191',true);
select set_config('ft.fields','[{"key":"name","label":"Identificador","type":"text","required":true,"min":2,"max":8},{"key":"notes","label":"Observaciones","type":"long_text","required":false,"max":20},{"key":"score","label":"Puntuación","type":"number","required":true,"min":0,"max":10},{"key":"checked","label":"Revisado","type":"boolean","required":true},{"key":"date","label":"Fecha","type":"date","required":true},{"key":"result","label":"Resultado","type":"select","required":true,"options":["Conforme","Observación"]}]',true);
select set_config('ft.answers','{"name":"AB","score":0,"checked":false,"date":"2024-02-29","result":"Conforme"}',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;i uuid;v uuid;d uuid;f jsonb:=current_setting('ft.fields')::jsonb;ans jsonb:=current_setting('ft.answers')::jsonb;
begin
 update public.organization_modules set enabled=true where organization_id=a and module_key='forms';
 i:=public.create_form_template(a,si,'CAPTURE','Captura',f);
 d:=(public.get_form_template(a,si,i,1)->>'version_id')::uuid;
 begin perform public.submit_form_response(a,si,i,d,gen_random_uuid(),ans);raise exception 'Draft accepted';exception when insufficient_privilege then null;end;
 perform public.publish_form_template(a,si,i,0);
 v:=(public.get_form_template(a,si,i,1)->>'version_id')::uuid;
 perform public.save_form_draft(a,si,i,1,'New version',jsonb_set(f,'{0,max}','12'::jsonb));
 perform set_config('fr.i',i::text,true);perform set_config('fr.v',v::text,true);
 perform set_config('fr.d',public.get_form_template(a,si,i,2)->>'version_id',true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000195',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;i uuid:=current_setting('fr.i')::uuid;v uuid:=current_setting('fr.v')::uuid;d uuid:=current_setting('fr.d')::uuid;ans jsonb:=current_setting('ft.answers')::jsonb;k uuid:=gen_random_uuid();r jsonb;bad jsonb;
begin
 foreach bad in array array[ans-'checked',ans||'{"checked":null}'::jsonb,ans||'{"name":"123456789"}'::jsonb,ans||'{"score":"1"}'::jsonb,ans||'{"date":"bad-date"}'::jsonb,ans||'{"date":"2023-02-29"}'::jsonb,ans||'{"extra":1}'::jsonb,'[]'::jsonb] loop
  begin perform public.submit_form_response(a,si,i,v,k,bad);raise exception 'Invalid answers accepted';exception when invalid_parameter_value then null;end;
 end loop;
 begin perform public.submit_form_response(a,si,i,v,null,ans);raise exception 'Null request accepted';exception when invalid_parameter_value then null;end;
 begin perform public.submit_form_response(a,si,i,d,k,ans);raise exception 'Draft accepted';exception when insufficient_privilege then null;end;
 begin perform public.submit_form_response(a,current_setting('hp.other_site')::uuid,i,v,k,ans);raise exception 'Unassigned site accepted';exception when insufficient_privilege then null;end;
 r:=public.submit_form_response(a,si,i,v,k,ans);
 if r->>'response_id' is null or r->>'version_id' is distinct from v::text or r->>'submitted_at' is null then raise exception 'Receipt invalid';end if;
 if public.submit_form_response(a,si,i,v,k,ans) is distinct from r then raise exception 'Retry changed receipt';end if;
 begin perform public.submit_form_response(a,si,i,v,k,ans||'{"score":1}'::jsonb);raise exception 'Conflicting retry accepted';exception when unique_violation then null;end;
 perform set_config('fr.k',k::text,true);perform set_config('fr.r',r->>'response_id',true);
end $$;
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;i uuid:=current_setting('fr.i')::uuid;v uuid:=current_setting('fr.v')::uuid;k uuid:=current_setting('fr.k')::uuid;ans jsonb:=current_setting('ft.answers')::jsonb;actor text;r jsonb;
begin
 foreach actor in array array['192','193','196','197'] loop
  perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000'||actor,true);
  begin perform public.submit_form_response(a,si,i,v,k,ans);raise exception 'Unauthorized capture %',actor;exception when insufficient_privilege then null;end;
 end loop;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000192',true);
 begin perform public.submit_form_response(current_setting('hp.b')::uuid,current_setting('hp.bsite')::uuid,i,v,k,ans);raise exception 'Cross tenant identifier accepted';exception when insufficient_privilege then null;end;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000191',true);
 r:=public.submit_form_response(a,si,i,v,k,ans);
 if r->>'response_id'=current_setting('fr.r') then raise exception 'Cross actor receipt leaked';end if;
 perform public.publish_form_template(a,si,i,2);
 begin perform public.submit_form_response(a,si,i,current_setting('fr.d')::uuid,k,ans);raise exception 'Version conflict accepted';exception when unique_violation then null;end;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000194',true);
 perform public.submit_form_response(a,si,i,current_setting('fr.d')::uuid,gen_random_uuid(),ans||'{"name":"123456789"}'::jsonb);
end $$;
reset role;
delete from public.site_assignments where organization_id=current_setting('hp.a')::uuid and site_id=current_setting('hp.site')::uuid and user_id='00000000-0000-4000-8000-000000000195';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000195',true);
do $$ begin
 begin perform public.submit_form_response(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,current_setting('fr.i')::uuid,current_setting('fr.v')::uuid,current_setting('fr.k')::uuid,current_setting('ft.answers')::jsonb);raise exception 'Revoked replay accepted';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000191',true);
update public.organization_modules set enabled=false where organization_id=current_setting('hp.a')::uuid and module_key='forms';
do $$ begin
 begin perform public.submit_form_response(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,current_setting('fr.i')::uuid,current_setting('fr.v')::uuid,gen_random_uuid(),current_setting('ft.answers')::jsonb);raise exception 'Disabled module accepted';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('hp.a')::uuid;
begin
 if (select count(*) from sv_private.form_responses where organization_id=a)<>3 then raise exception 'Unexpected response count';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='form_response')<>3 then raise exception 'Unexpected audit count';end if;
 if exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='form_response' and (details-'site_id'-'template_id'-'version_id')<>'{}'::jsonb) then raise exception 'Answers leaked to audit';end if;
 if not exists(select 1 from sv_private.form_responses where id=current_setting('fr.r')::uuid and submitted_by='00000000-0000-4000-8000-000000000195' and version_id=current_setting('fr.v')::uuid and answers=current_setting('ft.answers')::jsonb) then raise exception 'Response not pinned to actor and version';end if;
 begin update sv_private.form_responses set answers='{}' where organization_id=a;raise exception 'Response update permitted';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.form_responses where organization_id=a;raise exception 'Response delete permitted';exception when object_not_in_prerequisite_state then null;end;
 if has_table_privilege('authenticated','sv_private.form_responses','SELECT,INSERT,UPDATE,DELETE') or has_table_privilege('service_role','sv_private.form_responses','SELECT,INSERT,UPDATE,DELETE') or has_function_privilege('anon','public.submit_form_response(uuid,uuid,uuid,uuid,uuid,jsonb)','EXECUTE') or has_function_privilege('service_role','public.submit_form_response(uuid,uuid,uuid,uuid,uuid,jsonb)','EXECUTE') then raise exception 'Unexpected privileges';end if;
end $$;
rollback;
select 'F10.02 form response checks passed' as result;
