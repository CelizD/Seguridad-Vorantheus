\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000001591','auto-race-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000001592','auto-race-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000001593','auto-race-guard@example.test',now()),
('00000000-0000-4000-8000-000000001594','auto-race-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000001595','auto-race-supervisor@example.test',now());
set local role service_role;
select set_config('visitors.a',public.provision_organization('90000000-0000-4000-8000-000000001591','Automation A','00000000-0000-4000-8000-000000001591')::text,true);
select set_config('visitors.b',public.provision_organization('90000000-0000-4000-8000-000000001592','Automation B','00000000-0000-4000-8000-000000001592')::text,true);
reset role;
select set_config('visitors.site','92000000-0000-4000-8000-000000001591',true);
select set_config('visitors.other_site','92000000-0000-4000-8000-000000001592',true);
select set_config('visitors.bsite','92000000-0000-4000-8000-000000001593',true);
select set_config('visitors.post','93000000-0000-4000-8000-000000001591',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000001593','guard'),
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000001594','guard'),
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000001595','supervisor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000001591',current_setting('visitors.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000001592',current_setting('visitors.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('visitors.site')::uuid,current_setting('visitors.a')::uuid,'91000000-0000-4000-8000-000000001591','Site A1'),
(current_setting('visitors.other_site')::uuid,current_setting('visitors.a')::uuid,'91000000-0000-4000-8000-000000001591','Site A2'),
(current_setting('visitors.bsite')::uuid,current_setting('visitors.b')::uuid,'91000000-0000-4000-8000-000000001592','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('visitors.post')::uuid,current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000001592',current_setting('visitors.a')::uuid,current_setting('visitors.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000001593',current_setting('visitors.b')::uuid,current_setting('visitors.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000001595'),
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000001593'),
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000001594');
update public.organization_members set role='admin' where organization_id=current_setting('visitors.a')::uuid and user_id='00000000-0000-4000-8000-000000001594';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001591',true);
update public.organization_modules set enabled=true where organization_id=current_setting('visitors.a')::uuid and module_key in ('automation','monitoring');
select set_config('f15.dup',public.create_automation_rule(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,gen_random_uuid(),'DUP','coverage_gap',1,'review_preview','simulation')::text,true);
select set_config('f15.arch',public.create_automation_rule(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,gen_random_uuid(),'ARCH','coverage_gap',1,'review_preview','simulation')::text,true);
select set_config('f15.stale',public.create_automation_rule(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,gen_random_uuid(),'STALE','coverage_gap',1,'review_preview','simulation')::text,true);
reset role;
select current_setting('visitors.a')||'|'||current_setting('visitors.site')||'|'||current_setting('f15.dup')||'|'||current_setting('f15.arch')||'|'||current_setting('f15.stale');
commit;
