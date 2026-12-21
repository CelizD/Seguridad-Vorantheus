\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000591','frace-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000592','frace-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000593','frace-guard@example.test',now()),
('00000000-0000-4000-8000-000000000594','frace-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000595','frace-supervisor@example.test',now()),
('00000000-0000-4000-8000-000000000596','frace-monitor@example.test',now()),
('00000000-0000-4000-8000-000000000597','frace-client@example.test',now());
set local role service_role;
select set_config('hp.a',public.provision_organization('90000000-0000-4000-8000-000000000591','Patrol A','00000000-0000-4000-8000-000000000591')::text,true);
select set_config('hp.b',public.provision_organization('90000000-0000-4000-8000-000000000592','Patrol B','00000000-0000-4000-8000-000000000592')::text,true);
reset role;
select set_config('hp.site','92000000-0000-4000-8000-000000000591',true);
select set_config('hp.other_site','92000000-0000-4000-8000-000000000592',true);
select set_config('hp.bsite','92000000-0000-4000-8000-000000000593',true);
select set_config('hp.post','93000000-0000-4000-8000-000000000591',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000593','guard'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000594','admin'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000595','supervisor'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000596','monitor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000591',current_setting('hp.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000592',current_setting('hp.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('hp.site')::uuid,current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000591','Site A1'),
(current_setting('hp.other_site')::uuid,current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000591','Site A2'),
(current_setting('hp.bsite')::uuid,current_setting('hp.b')::uuid,'91000000-0000-4000-8000-000000000592','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('hp.post')::uuid,current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000000592',current_setting('hp.a')::uuid,current_setting('hp.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000000593',current_setting('hp.b')::uuid,current_setting('hp.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000595'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000593'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000594'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000596');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000591',true);
select set_config('ft.fields','[{"key":"name","label":"Identificador","type":"text","required":true,"min":2,"max":8},{"key":"notes","label":"Observaciones","type":"long_text","required":false,"max":20},{"key":"score","label":"Puntuación","type":"number","required":true,"min":0,"max":10},{"key":"checked","label":"Revisado","type":"boolean","required":true},{"key":"date","label":"Fecha","type":"date","required":true},{"key":"result","label":"Resultado","type":"select","required":true,"options":["Conforme","Observación"]}]',true);
select set_config('ft.answers','{"name":"AB","score":0,"checked":false,"date":"2024-02-29","result":"Conforme"}',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;i uuid;v uuid;f jsonb:=current_setting('ft.fields')::jsonb;ans jsonb:=current_setting('ft.answers')::jsonb;guard uuid:='00000000-0000-4000-8000-000000000593';
begin
 update public.organization_modules set enabled=true where organization_id=a and module_key='forms';
 i:=public.create_form_template(a,si,'RACE','Version 1',f);perform public.publish_form_template(a,si,i,0);v:=(public.get_form_template(a,si,i,1)->>'version_id')::uuid;
 perform public.create_form_template(a,si,'RACE-DRAFT','Draft',f);
 perform public.assign_form(a,si,i,v,guard,'98000000-0000-4000-8000-000000000591');
 perform public.assign_form(a,si,i,v,guard,'98000000-0000-4000-8000-000000000592');
 perform public.assign_form(a,si,i,v,guard,'98000000-0000-4000-8000-000000000593');
 perform set_config('race.response',public.submit_form_response(a,si,i,v,'98000000-0000-4000-8000-000000000594',ans)->>'response_id',true);
end $$;
reset role;
set local role service_role;
select public.configure_patrol_evidence_key(repeat('11',32));
reset role;
select set_config('race.jpeg','/9j/2wBDAAYEBQYFBAYGBQYHBwYIChAKCgkJChQODwwQFxQYGBcUFhYaHSUfGhsjHBYWICwgIyYnKSopGR8tMC0oMCUoKSj/2wBDAQcHBwoIChMKChMoGhYaKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCj/wAARCABQAFADASIAAhEBAxEB/8QAFQABAQAAAAAAAAAAAAAAAAAAAAf/xAAUEAEAAAAAAAAAAAAAAAAAAAAA/8QAFQEBAQAAAAAAAAAAAAAAAAAAAAb/xAAUEQEAAAAAAAAAAAAAAAAAAAAA/9oADAMBAAIRAxEAPwCXAKJMgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAP//Z',true);
do $$ declare a text:=current_setting('hp.a');si text:=current_setting('hp.site');r text:=current_setting('race.response');sha text:=encode(sha256(decode(current_setting('race.jpeg'),'base64')),'hex');req text;i integer;
begin
 for i in 1..2 loop
  req:='98000000-0000-4000-8000-00000000060'||i;
  perform set_config('race.req'||i,req,true);
  perform set_config('race.sig'||i,sv_private.patrol_evidence_mac('form-photo|00000000-0000-4000-8000-000000000591|'||a||'|'||si||'|'||r||'|'||req||'|1|'||sha),true);
 end loop;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000591',true);
do $$ declare i integer;
begin
 for i in 1..2 loop
  perform public.save_form_response_photo(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,current_setting('race.response')::uuid,current_setting('race.req'||i)::uuid,current_setting('race.jpeg'),1,current_setting('race.sig'||i));
 end loop;
end $$;
reset role;
commit;
