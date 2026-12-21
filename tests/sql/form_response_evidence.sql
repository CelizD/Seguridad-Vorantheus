\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000391','fe-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000392','fe-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000393','fe-guard@example.test',now()),
('00000000-0000-4000-8000-000000000394','fe-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000395','fe-supervisor@example.test',now()),
('00000000-0000-4000-8000-000000000396','fe-monitor@example.test',now()),
('00000000-0000-4000-8000-000000000397','fe-client@example.test',now());
set local role service_role;
select set_config('hp.a',public.provision_organization('90000000-0000-4000-8000-000000000391','Patrol A','00000000-0000-4000-8000-000000000391')::text,true);
select set_config('hp.b',public.provision_organization('90000000-0000-4000-8000-000000000392','Patrol B','00000000-0000-4000-8000-000000000392')::text,true);
reset role;
select set_config('hp.site','92000000-0000-4000-8000-000000000391',true);
select set_config('hp.other_site','92000000-0000-4000-8000-000000000392',true);
select set_config('hp.bsite','92000000-0000-4000-8000-000000000393',true);
select set_config('hp.post','93000000-0000-4000-8000-000000000391',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000393','guard'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000394','admin'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000395','supervisor'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000396','monitor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000391',current_setting('hp.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000392',current_setting('hp.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('hp.site')::uuid,current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000391','Site A1'),
(current_setting('hp.other_site')::uuid,current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000391','Site A2'),
(current_setting('hp.bsite')::uuid,current_setting('hp.b')::uuid,'91000000-0000-4000-8000-000000000392','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('hp.post')::uuid,current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000000392',current_setting('hp.a')::uuid,current_setting('hp.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000000393',current_setting('hp.b')::uuid,current_setting('hp.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000395'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000393'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000394'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000396');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000391',true);
select set_config('ft.fields','[{"key":"name","label":"Identificador","type":"text","required":true,"min":2,"max":8},{"key":"notes","label":"Observaciones","type":"long_text","required":false,"max":20},{"key":"score","label":"Puntuación","type":"number","required":true,"min":0,"max":10},{"key":"checked","label":"Revisado","type":"boolean","required":true},{"key":"date","label":"Fecha","type":"date","required":true},{"key":"result","label":"Resultado","type":"select","required":true,"options":["Conforme","Observación"]}]',true);
select set_config('ft.answers','{"name":"AB","score":0,"checked":false,"date":"2024-02-29","result":"Conforme"}',true);
select set_config('fe.jpeg','/9j/2wBDAAYEBQYFBAYGBQYHBwYIChAKCgkJChQODwwQFxQYGBcUFhYaHSUfGhsjHBYWICwgIyYnKSopGR8tMC0oMCUoKSj/2wBDAQcHBwoIChMKChMoGhYaKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCj/wAARCABQAFADASIAAhEBAxEB/8QAFQABAQAAAAAAAAAAAAAAAAAAAAf/xAAUEAEAAAAAAAAAAAAAAAAAAAAA/8QAFQEBAQAAAAAAAAAAAAAAAAAAAAb/xAAUEQEAAAAAAAAAAAAAAAAAAAAA/9oADAMBAAIRAxEAPwCXAKJMgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAP//Z',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;i uuid;v uuid;k uuid:=gen_random_uuid();f jsonb:=current_setting('ft.fields')::jsonb;ans jsonb:=current_setting('ft.answers')::jsonb;
begin
 update public.organization_modules set enabled=true where organization_id=a and module_key='forms';
 i:=public.create_form_template(a,si,'EVIDENCE','Evidencia',f);perform public.publish_form_template(a,si,i,0);
 v:=(public.get_form_template(a,si,i,1)->>'version_id')::uuid;
 perform public.assign_form(a,si,i,v,'00000000-0000-4000-8000-000000000393',k);
 perform set_config('fe.i',i::text,true);perform set_config('fe.v',v::text,true);perform set_config('fe.k',k::text,true);
 perform set_config('fe.owner',public.submit_form_response(a,si,i,v,gen_random_uuid(),ans)->>'response_id',true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000393',true);
select set_config('fe.guard',public.submit_assigned_form(current_setting('hp.a')::uuid,current_setting('fe.k')::uuid,current_setting('ft.answers')::jsonb)->>'response_id',true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000395',true);
select set_config('fe.supervisor',public.submit_form_response(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,current_setting('fe.i')::uuid,current_setting('fe.v')::uuid,gen_random_uuid(),current_setting('ft.answers')::jsonb)->>'response_id',true);
reset role;
set local role service_role;
select public.configure_patrol_evidence_key(repeat('11',32));
reset role;
do $$ declare a text:=current_setting('hp.a');si text:=current_setting('hp.site');r text:=current_setting('fe.guard');sha text:=encode(sha256(decode(current_setting('fe.jpeg'),'base64')),'hex');req text;actor text;i integer;
begin
 for i in 1..6 loop
  req:=gen_random_uuid()::text;actor:='00000000-0000-4000-8000-000000000'||case when i=5 then '391' else '393' end;
  perform set_config('fe.req'||i,req,true);
  perform set_config('fe.sig'||i,sv_private.patrol_evidence_mac('form-photo|'||actor||'|'||a||'|'||si||'|'||r||'|'||req||'|1|'||sha),true);
 end loop;
 perform set_config('fe.conflict',sv_private.patrol_evidence_mac('form-photo|00000000-0000-4000-8000-000000000393|'||a||'|'||si||'|'||r||'|'||current_setting('fe.req1')||'|0|'||sha),true);
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000393',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;r uuid:=current_setting('fe.guard')::uuid;other uuid:=current_setting('fe.owner')::uuid;img text:=current_setting('fe.jpeg');j jsonb;i integer;
begin
 if (select count(*) from public.list_form_responses(a,si,null,null))<>1 or public.get_form_response(a,si,r)->'answers' is distinct from current_setting('ft.answers')::jsonb then raise exception 'Guard own response missing';end if;
 begin perform public.get_form_response(a,si,other);raise exception 'Guard saw another response';exception when insufficient_privilege then null;end;
 begin perform public.list_form_response_photos(a,si,other);raise exception 'Guard saw another evidence list';exception when insufficient_privilege then null;end;
 begin perform public.export_form_response(a,si,r);raise exception 'Guard exported response';exception when insufficient_privilege then null;end;
 begin perform public.save_form_response_photo(a,si,r,current_setting('fe.req1')::uuid,img,1,repeat('0',64));raise exception 'Invalid MAC accepted';exception when insufficient_privilege then null;end;
 j:=public.save_form_response_photo(a,si,r,current_setting('fe.req1')::uuid,img,1,current_setting('fe.sig1'));
 if j->>'slot' is distinct from '1' or public.save_form_response_photo(a,si,r,current_setting('fe.req1')::uuid,img,1,current_setting('fe.sig1')) is distinct from j then raise exception 'Photo retry mismatch';end if;
 perform set_config('fe.photo',j->>'photo_id',true);
 begin perform public.save_form_response_photo(a,si,r,current_setting('fe.req1')::uuid,img,0,current_setting('fe.conflict'));raise exception 'Conflicting evidence accepted';exception when unique_violation then null;end;
 for i in 2..3 loop
  perform public.save_form_response_photo(a,si,r,current_setting('fe.req'||i)::uuid,img,1,current_setting('fe.sig'||i));
 end loop;
 begin perform public.save_form_response_photo(a,si,r,current_setting('fe.req4')::uuid,img,1,current_setting('fe.sig4'));raise exception 'Quota bypass';exception when object_not_in_prerequisite_state then null;end;
 if (select count(*) from public.list_form_response_photos(a,si,r))<>3 then raise exception 'Evidence count';end if;
end $$;
reset role;
do $$ declare a text:=current_setting('hp.a');si text:=current_setting('hp.site');r text:=current_setting('fe.guard');p text:=current_setting('fe.photo');actor text;
begin
 foreach actor in array array['391','393','395','392'] loop
  perform set_config('fe.read'||actor,sv_private.patrol_evidence_mac('form-read|00000000-0000-4000-8000-000000000'||actor||'|'||a||'|'||si||'|'||r||'|'||p),true);
 end loop;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000391',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;r uuid:=current_setting('fe.guard')::uuid;p uuid:=current_setting('fe.photo')::uuid;j jsonb;
begin
 if (select count(*) from public.list_form_responses(a,si,null,null))<>3 then raise exception 'Manager list incomplete';end if;
 if decode(public.get_form_response_photo(a,si,r,p,current_setting('fe.read391'))->>'jpeg_b64','base64') is distinct from decode(current_setting('fe.jpeg'),'base64') then raise exception 'Download incorrect';end if;
 begin perform public.save_form_response_photo(a,si,r,current_setting('fe.req5')::uuid,current_setting('fe.jpeg'),1,current_setting('fe.sig5'));raise exception 'Manager attached to another actor response';exception when insufficient_privilege then null;end;
 j:=public.export_form_response(a,si,r);
 if j->>'format' is distinct from 'vorantheus-form-response-v1' or j->'response'->'answers' is distinct from current_setting('ft.answers')::jsonb or jsonb_array_length(j->'evidence')<>3 or j::text like '%jpeg_b64%' then raise exception 'Export incorrect';end if;
 begin perform public.get_form_response(a,current_setting('hp.other_site')::uuid,r);raise exception 'Cross site response';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000395',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;r uuid:=current_setting('fe.guard')::uuid;p uuid:=current_setting('fe.photo')::uuid;
begin
 if (select count(*) from public.list_form_responses(a,si,null,null))<>1 then raise exception 'Supervisor list leaked';end if;
 begin perform public.get_form_response_photo(a,si,r,p,current_setting('fe.read395'));raise exception 'Supervisor downloaded another response';exception when insufficient_privilege then null;end;
 begin perform public.export_form_response(a,si,current_setting('fe.supervisor')::uuid);raise exception 'Supervisor exported own response';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000392',true);
do $$ begin
 begin perform public.get_form_response_photo(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,current_setting('fe.guard')::uuid,current_setting('fe.photo')::uuid,current_setting('fe.read392'));raise exception 'Cross tenant download';exception when insufficient_privilege then null;end;
end $$;
reset role;
delete from public.site_assignments where organization_id=current_setting('hp.a')::uuid and site_id=current_setting('hp.site')::uuid and user_id='00000000-0000-4000-8000-000000000393';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000393',true);
do $$ begin
 begin perform public.get_form_response(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,current_setting('fe.guard')::uuid);raise exception 'Revoked read accepted';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('hp.a')::uuid;
begin
 if (select count(*) from sv_private.form_response_photos where organization_id=a)<>3 then raise exception 'Photo count';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and action='export' and entity_type='form_response')<>1 or (select count(*) from sv_private.audit_events where organization_id=a and entity_type='form_response_photo')<>3 then raise exception 'Audit count';end if;
 if exists(select 1 from sv_private.audit_events where organization_id=a and action='export' and (details-'site_id'-'format'-'evidence_count')<>'{}'::jsonb) then raise exception 'Export leaked content';end if;
 begin update sv_private.form_response_photos set redactions=0 where organization_id=a;raise exception 'Evidence update allowed';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.form_response_photos where organization_id=a;raise exception 'Evidence deletion allowed';exception when object_not_in_prerequisite_state then null;end;
 if has_table_privilege('authenticated','sv_private.form_response_photos','SELECT,INSERT,UPDATE,DELETE') or has_table_privilege('service_role','sv_private.form_response_photos','SELECT,INSERT,UPDATE,DELETE') or has_function_privilege('anon','public.export_form_response(uuid,uuid,uuid)','EXECUTE') or has_function_privilege('service_role','public.get_form_response_photo(uuid,uuid,uuid,uuid,text)','EXECUTE') then raise exception 'Unexpected privileges';end if;
end $$;
rollback;
select 'F10.04 form response evidence checks passed' as result;
