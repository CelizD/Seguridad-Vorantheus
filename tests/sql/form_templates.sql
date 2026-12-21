\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000091','hp-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000092','hp-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000093','hp-guard@example.test',now()),
('00000000-0000-4000-8000-000000000094','hp-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000095','hp-supervisor@example.test',now()),
('00000000-0000-4000-8000-000000000096','hp-monitor@example.test',now()),
('00000000-0000-4000-8000-000000000097','hp-client@example.test',now());
set local role service_role;
select set_config('hp.a',public.provision_organization('90000000-0000-4000-8000-000000000091','Patrol A','00000000-0000-4000-8000-000000000091')::text,true);
select set_config('hp.b',public.provision_organization('90000000-0000-4000-8000-000000000092','Patrol B','00000000-0000-4000-8000-000000000092')::text,true);
reset role;
select set_config('hp.site','92000000-0000-4000-8000-000000000091',true);
select set_config('hp.other_site','92000000-0000-4000-8000-000000000092',true);
select set_config('hp.bsite','92000000-0000-4000-8000-000000000093',true);
select set_config('hp.post','93000000-0000-4000-8000-000000000091',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000093','guard'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000094','admin'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000095','supervisor'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000096','monitor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000091',current_setting('hp.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000092',current_setting('hp.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('hp.site')::uuid,current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000091','Site A1'),
(current_setting('hp.other_site')::uuid,current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000091','Site A2'),
(current_setting('hp.bsite')::uuid,current_setting('hp.b')::uuid,'91000000-0000-4000-8000-000000000092','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('hp.post')::uuid,current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000000092',current_setting('hp.a')::uuid,current_setting('hp.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000000093',current_setting('hp.b')::uuid,current_setting('hp.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000095'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000093'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000094'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000096');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
select set_config('ft.fields','[{"key":"name","label":"Identificador","type":"text","required":true,"min":2,"max":8},{"key":"notes","label":"Observaciones","type":"long_text","required":false,"max":20},{"key":"score","label":"Puntuación","type":"number","required":true,"min":0,"max":10},{"key":"checked","label":"Revisado","type":"boolean","required":true},{"key":"date","label":"Fecha","type":"date","required":true},{"key":"result","label":"Resultado","type":"select","required":true,"options":["Conforme","Observación"]}]',true);
select set_config('ft.answers','{"name":"AB","score":0,"checked":false,"date":"2024-02-29","result":"Conforme"}',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;other uuid:=current_setting('hp.other_site')::uuid;f jsonb:=current_setting('ft.fields')::jsonb;i uuid;invalid jsonb;
begin
 if (select enabled from public.organization_modules where organization_id=a and module_key='forms') is distinct from false then raise exception 'Forms must be opt-in';end if;
 begin perform public.list_form_templates(a,si,null);raise exception 'Disabled forms read';exception when insufficient_privilege then null;end;
 begin perform public.create_form_template(a,si,'FORM-1','Plantilla ficticia',f);raise exception 'Disabled forms create';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key='forms';
 perform public.grant_client_portal(a,'91000000-0000-4000-8000-000000000091','hp-client@example.test');
 foreach invalid in array array['[]'::jsonb,f||jsonb_build_array(f->0),jsonb_build_array((f->0)||'{"key":"constructor"}'::jsonb),jsonb_build_array((f->0)||'{"type":"html"}'::jsonb),jsonb_build_array((f->0)||'{"required":"true"}'::jsonb),jsonb_build_array((f->0)||'{"max":121}'::jsonb),jsonb_build_array((f->0)||'{"min":1.5}'::jsonb),jsonb_build_array((f->0)||'{"script":"x"}'::jsonb),jsonb_build_array((f->5)||'{"options":["A","A"]}'::jsonb)] loop
  begin perform public.create_form_template(a,si,'INVALID','Invalid',invalid);raise exception 'Invalid schema accepted %',invalid;exception when invalid_parameter_value then null;end;
 end loop;
 i:=public.create_form_template(a,si,'form-1','Plantilla ficticia',f);
 if public.create_form_template(a,si,'FORM-1','Plantilla ficticia',f) is distinct from i then raise exception 'Creation retry changed ID';end if;
 begin perform public.create_form_template(a,other,'FORM-1','Plantilla ficticia',f);raise exception 'Duplicate code across sites';exception when unique_violation then null;end;
 if public.get_form_template(a,si,i,null)->>'published' is distinct from 'false' then raise exception 'New template published unexpectedly';end if;
 if (select count(*) from public.list_form_templates(a,si,null))<>1 then raise exception 'Draft missing';end if;
 if not public.validate_form_preview(a,si,i,1,current_setting('ft.answers')::jsonb) then raise exception 'Valid preview rejected';end if;
 perform set_config('ft.template',i::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;i uuid:=current_setting('ft.template')::uuid;f jsonb:=current_setting('ft.fields')::jsonb;
begin
 if exists(select 1 from public.list_form_templates(a,si,null)) then raise exception 'Draft leaked to supervisor';end if;
 begin perform public.get_form_template(a,si,i,1);raise exception 'Draft detail leaked';exception when insufficient_privilege then null;end;
 begin perform public.validate_form_preview(a,si,i,1,current_setting('ft.answers')::jsonb);raise exception 'Draft preview leaked';exception when insufficient_privilege then null;end;
 begin perform public.create_form_template(a,si,'SUP','No',f);raise exception 'Supervisor created template';exception when insufficient_privilege then null;end;
 begin perform public.save_form_draft(a,si,i,0,'No',f);raise exception 'Supervisor edited template';exception when insufficient_privilege then null;end;
 begin perform public.publish_form_template(a,si,i,0);raise exception 'Supervisor published template';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000094',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;i uuid:=current_setting('ft.template')::uuid;f jsonb:=current_setting('ft.fields')::jsonb;
begin
 if public.save_form_draft(a,si,i,0,'Plantilla revisada',f)<>1 then raise exception 'Revision not incremented';end if;
 begin perform public.publish_form_template(a,si,i,0);raise exception 'Stale publication';exception when object_not_in_prerequisite_state then null;end;
 if public.publish_form_template(a,si,i,1)<>1 then raise exception 'Publication version wrong';end if;
 begin perform public.publish_form_template(a,si,i,2);raise exception 'Duplicate publication';exception when object_not_in_prerequisite_state then null;end;
 if public.save_form_draft(a,si,i,2,'Segunda versión',jsonb_set(f,'{0,max}','12'::jsonb))<>3 then raise exception 'New draft failed';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;i uuid:=current_setting('ft.template')::uuid;ans jsonb:=current_setting('ft.answers')::jsonb;bad jsonb;
begin
 if public.get_form_template(a,si,i,null)->>'version_no' is distinct from '1' or public.get_form_template(a,si,i,null)->>'name' is distinct from 'Plantilla revisada' then raise exception 'Draft masked publication';end if;
 if jsonb_array_length(public.get_form_template(a,si,i,null)->'versions')<>1 then raise exception 'Draft history leaked';end if;
 begin perform public.get_form_template(a,si,i,2);raise exception 'Second draft detail leaked';exception when insufficient_privilege then null;end;
 if not public.validate_form_preview(a,si,i,1,ans) then raise exception 'Published preview failed';end if;
 foreach bad in array array[ans-'checked',ans||'{"name":" "}'::jsonb,ans||'{"name":"123456789"}'::jsonb,ans||'{"score":"1"}'::jsonb,ans||'{"score":11}'::jsonb,ans||'{"checked":null}'::jsonb,ans||'{"date":"2023-02-29"}'::jsonb,ans||'{"date":"2101-01-01"}'::jsonb,ans||'{"result":"Other"}'::jsonb,ans||'{"extra":"x"}'::jsonb] loop
  if public.validate_form_preview(a,si,i,1,bad) then raise exception 'Invalid preview accepted %',bad;end if;
 end loop;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;i uuid:=current_setting('ft.template')::uuid;actor text;allowed boolean;
begin
 if public.publish_form_template(a,si,i,3)<>2 then raise exception 'Second publication failed';end if;
 if public.get_form_template(a,si,i,1)->'fields' is distinct from current_setting('ft.fields')::jsonb then raise exception 'Published version changed';end if;
 if public.get_form_template(a,si,i,null)->>'version_no' is distinct from '2' then raise exception 'Latest version wrong';end if;
 if public.validate_form_preview(a,si,i,1,current_setting('ft.answers')::jsonb||'{"name":"123456789"}'::jsonb) or not public.validate_form_preview(a,si,i,2,current_setting('ft.answers')::jsonb||'{"name":"123456789"}'::jsonb) then raise exception 'Validation not version-bound';end if;
 foreach actor in array array['091','092','093','094','095','096','097'] loop
  perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000'||actor,true);allowed:=actor in ('091','094','095');
  begin perform public.list_form_templates(a,si,null);if not allowed then raise exception 'Unauthorized list %',actor;end if;exception when insufficient_privilege then if allowed then raise;end if;end;
  begin perform public.get_form_template(a,si,i,null);if not allowed then raise exception 'Unauthorized detail %',actor;end if;exception when insufficient_privilege then if allowed then raise;end if;end;
  begin perform public.get_form_template(a,current_setting('hp.bsite')::uuid,i,null);raise exception 'Cross tenant form';exception when insufficient_privilege then null;end;
 end loop;
end $$;
reset role;
delete from public.site_assignments where organization_id=current_setting('hp.a')::uuid and site_id=current_setting('hp.site')::uuid and user_id='00000000-0000-4000-8000-000000000095';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;i uuid:=current_setting('ft.template')::uuid;
begin
 begin perform public.get_form_template(a,si,i,null);raise exception 'Revoked detail';exception when insufficient_privilege then null;end;
 begin perform public.validate_form_preview(a,si,i,1,current_setting('ft.answers')::jsonb);raise exception 'Revoked preview';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
update public.organization_modules set enabled=false where organization_id=current_setting('hp.a')::uuid and module_key='forms';
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;i uuid:=current_setting('ft.template')::uuid;
begin
 begin perform public.list_form_templates(a,si,null);raise exception 'Disabled read';exception when insufficient_privilege then null;end;
 begin perform public.save_form_draft(a,si,i,4,'No',current_setting('ft.fields')::jsonb);raise exception 'Disabled write';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('hp.a')::uuid;
begin
 begin update sv_private.form_template_versions set name='Modified' where organization_id=a and version_no=1;raise exception 'Published version changed directly';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.form_template_versions where organization_id=a and version_no=1;raise exception 'Published version deleted';exception when object_not_in_prerequisite_state then null;end;
 if (select count(*) from sv_private.form_templates where organization_id=a)<>1 or (select count(*) from sv_private.form_template_versions where organization_id=a and published_at is not null)<>2 then raise exception 'Wrong version count';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='form_template')<>5 then raise exception 'Wrong audit count';end if;
 if exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='form_template' and (details - 'site_id' - 'version' - 'revision')<>'{}'::jsonb) then raise exception 'Schema or answers leaked to audit';end if;
 if has_table_privilege('authenticated','sv_private.form_templates','SELECT,INSERT,UPDATE,DELETE') or has_table_privilege('authenticated','sv_private.form_template_versions','SELECT,INSERT,UPDATE,DELETE') or has_function_privilege('anon','public.get_form_template(uuid,uuid,uuid,integer)','EXECUTE') or has_function_privilege('service_role','public.save_form_draft(uuid,uuid,uuid,integer,text,jsonb)','EXECUTE') then raise exception 'Unexpected privileges';end if;
end $$;
rollback;
select 'F10.01 form template checks passed' as result;
