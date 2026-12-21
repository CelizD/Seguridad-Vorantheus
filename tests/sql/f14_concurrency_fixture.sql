\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000001491','integral-comm-race-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000001492','integral-comm-race-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000001493','integral-comm-race-guard@example.test',now()),
('00000000-0000-4000-8000-000000001494','integral-comm-race-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000001495','integral-comm-race-supervisor@example.test',now());
set local role service_role;
select set_config('visitors.a',public.provision_organization('90000000-0000-4000-8000-000000001491','Messages A','00000000-0000-4000-8000-000000001491')::text,true);
select set_config('visitors.b',public.provision_organization('90000000-0000-4000-8000-000000001492','Messages B','00000000-0000-4000-8000-000000001492')::text,true);
reset role;
select set_config('visitors.site','92000000-0000-4000-8000-000000001491',true);
select set_config('visitors.other_site','92000000-0000-4000-8000-000000001492',true);
select set_config('visitors.bsite','92000000-0000-4000-8000-000000001493',true);
select set_config('visitors.post','93000000-0000-4000-8000-000000001491',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000001493','guard'),
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000001494','guard'),
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000001495','supervisor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000001491',current_setting('visitors.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000001492',current_setting('visitors.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('visitors.site')::uuid,current_setting('visitors.a')::uuid,'91000000-0000-4000-8000-000000001491','Site A1'),
(current_setting('visitors.other_site')::uuid,current_setting('visitors.a')::uuid,'91000000-0000-4000-8000-000000001491','Site A2'),
(current_setting('visitors.bsite')::uuid,current_setting('visitors.b')::uuid,'91000000-0000-4000-8000-000000001492','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('visitors.post')::uuid,current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000001492',current_setting('visitors.a')::uuid,current_setting('visitors.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000001493',current_setting('visitors.b')::uuid,current_setting('visitors.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000001495'),
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000001493'),
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000001494');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001491',true);
update public.organization_modules set enabled=true where organization_id=current_setting('visitors.a')::uuid and module_key='communication';
select set_config('msg.a',public.create_communication_channel(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,gen_random_uuid(),'ARCHIVE-FIRST','operations')::text,true);
select set_config('msg.b',public.create_communication_channel(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,gen_random_uuid(),'ACK-FIRST','operations')::text,true);
select set_config('msg.c',public.create_communication_channel(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,gen_random_uuid(),'DUPLICATE','operations')::text,true);
select set_config('msg.aid',public.post_communication_message(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('msg.a')::uuid,gen_random_uuid(),'Archive first synthetic')->>'message_id',true);
select set_config('msg.bid',public.post_communication_message(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('msg.b')::uuid,gen_random_uuid(),'Ack first synthetic')->>'message_id',true);
select set_config('msg.cid',public.post_communication_message(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('msg.c')::uuid,gen_random_uuid(),'Duplicate synthetic')->>'message_id',true);
reset role;
select current_setting('visitors.a')||'|'||current_setting('visitors.site')||'|'||current_setting('msg.a')||'|'||current_setting('msg.b')||'|'||current_setting('msg.c')||'|'||current_setting('msg.aid')||'|'||current_setting('msg.bid')||'|'||current_setting('msg.cid');
commit;
