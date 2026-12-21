\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000081','f09race-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000082','f09race-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000083','f09race-guard@example.test',now()),
('00000000-0000-4000-8000-000000000084','f09race-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000085','f09race-supervisor@example.test',now()),
('00000000-0000-4000-8000-000000000086','f09race-monitor@example.test',now()),
('00000000-0000-4000-8000-000000000087','f09race-client@example.test',now());
set local role service_role;
select set_config('hp.a',public.provision_organization('90000000-0000-4000-8000-000000000081','Race supervision A','00000000-0000-4000-8000-000000000081')::text,true);
select set_config('hp.b',public.provision_organization('90000000-0000-4000-8000-000000000082','Race supervision B','00000000-0000-4000-8000-000000000082')::text,true);
reset role;
select set_config('hp.site','92000000-0000-4000-8000-000000000081',true);
select set_config('hp.other_site','92000000-0000-4000-8000-000000000082',true);
select set_config('hp.bsite','92000000-0000-4000-8000-000000000083',true);
select set_config('hp.post','93000000-0000-4000-8000-000000000081',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000083','guard'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000084','admin'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000085','supervisor'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000086','monitor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000081',current_setting('hp.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000082',current_setting('hp.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('hp.site')::uuid,current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000081','Site A1'),
(current_setting('hp.other_site')::uuid,current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000081','Site A2'),
(current_setting('hp.bsite')::uuid,current_setting('hp.b')::uuid,'91000000-0000-4000-8000-000000000082','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('hp.post')::uuid,current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000000082',current_setting('hp.a')::uuid,current_setting('hp.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000000083',current_setting('hp.b')::uuid,current_setting('hp.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000085'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000083'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000084'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000086');
insert into auth.users(id,email,email_confirmed_at) values('00000000-0000-4000-8000-000000000088','f09race-supervisor2@example.test',now());
insert into public.organization_members(organization_id,user_id,role) values(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000088','supervisor');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000088'),
(current_setting('hp.a')::uuid,current_setting('hp.other_site')::uuid,'00000000-0000-4000-8000-000000000085');
set local role service_role;
select public.configure_patrol_evidence_key(repeat('11',32));
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000081',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;sup uuid:='00000000-0000-4000-8000-000000000085';t timestamp:=clock_timestamp() at time zone 'UTC';r uuid;f uuid;
begin
 update public.organization_modules set enabled=true where organization_id=a and module_key='supervision';
 perform public.plan_supervision_visit(a,si,sup,'98000000-0000-4000-8000-000000000001',t-interval '1 minute',t+interval '1 hour','UTC');
 r:=public.submit_supervision(a,si,gen_random_uuid(),'ok','issue','ok','issue','ok');
 f:=public.create_supervision_finding(a,si,r,'uniform','high','Race correction');
 perform public.transition_supervision_finding(a,si,f,gen_random_uuid(),'assign','Initial action',sup,t+interval '1 day','UTC',0);
 perform set_config('race.photo_finding',public.create_supervision_finding(a,si,r,'equipment','medium','Race photo quota')::text,true);
end $$;
reset role;
select set_config('race.jpeg','/9j/2wBDAAYEBQYFBAYGBQYHBwYIChAKCgkJChQODwwQFxQYGBcUFhYaHSUfGhsjHBYWICwgIyYnKSopGR8tMC0oMCUoKSj/2wBDAQcHBwoIChMKChMoGhYaKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCj/wAARCABQAFADASIAAhEBAxEB/8QAFQABAQAAAAAAAAAAAAAAAAAAAAf/xAAUEAEAAAAAAAAAAAAAAAAAAAAA/8QAFQEBAQAAAAAAAAAAAAAAAAAAAAb/xAAUEQEAAAAAAAAAAAAAAAAAAAAA/9oADAMBAAIRAxEAPwCXAKJMgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAP//Z',true);
do $$ declare a text:=current_setting('hp.a');si text:=current_setting('hp.site');f text:=current_setting('race.photo_finding');sha text:=encode(sha256(decode(current_setting('race.jpeg'),'base64')),'hex');req text;i integer;
begin
 for i in 1..2 loop
  req:=gen_random_uuid()::text;
  perform set_config('race.req'||i,req,true);
  perform set_config('race.sig'||i,sv_private.patrol_evidence_mac('supervision-photo|00000000-0000-4000-8000-000000000081|'||a||'|'||si||'|'||f||'|0|'||req||'|1|'||sha),true);
 end loop;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000081',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;f uuid:=current_setting('race.photo_finding')::uuid;i integer;
begin
 for i in 1..2 loop
  perform public.save_supervision_finding_photo(a,si,f,0,current_setting('race.req'||i)::uuid,current_setting('race.jpeg'),1,current_setting('race.sig'||i));
 end loop;
end $$;
commit;
