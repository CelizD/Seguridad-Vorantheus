\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values ('00000000-0000-4000-8000-000000001691','integration-race-owner@example.test',now());
set local role service_role;
select set_config('f16.org',public.provision_organization('90000000-0000-4000-8000-000000001691','Integration Race','00000000-0000-4000-8000-000000001691')::text,true);
reset role;
insert into public.clients(id,organization_id,name) values ('91000000-0000-4000-8000-000000001691',current_setting('f16.org')::uuid,'Synthetic client');
insert into public.sites(id,organization_id,client_id,name) values
('92000000-0000-4000-8000-000000001691',current_setting('f16.org')::uuid,'91000000-0000-4000-8000-000000001691','One'),
('92000000-0000-4000-8000-000000001692',current_setting('f16.org')::uuid,'91000000-0000-4000-8000-000000001691','Two'),
('92000000-0000-4000-8000-000000001693',current_setting('f16.org')::uuid,'91000000-0000-4000-8000-000000001691','Three');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001691',true);
update public.organization_modules set enabled=true where organization_id=current_setting('f16.org')::uuid and module_key in ('integrations','equipment');
select set_config('f16.dup',public.create_integration_draft(current_setting('f16.org')::uuid,'92000000-0000-4000-8000-000000001691',gen_random_uuid(),'DUP','qss','maintenance_reference','sandbox')::text,true);
select set_config('f16.arch',public.create_integration_draft(current_setting('f16.org')::uuid,'92000000-0000-4000-8000-000000001692',gen_random_uuid(),'ARCH','qss','maintenance_reference','sandbox')::text,true);
select set_config('f16.stale',public.create_integration_draft(current_setting('f16.org')::uuid,'92000000-0000-4000-8000-000000001693',gen_random_uuid(),'STALE','qss','maintenance_reference','sandbox')::text,true);
select public.create_integration_site_mapping(current_setting('f16.org')::uuid,'92000000-0000-4000-8000-000000001691',current_setting('f16.dup')::uuid,gen_random_uuid(),'SIM-PLANT-A',1);
select public.create_integration_site_mapping(current_setting('f16.org')::uuid,'92000000-0000-4000-8000-000000001692',current_setting('f16.arch')::uuid,gen_random_uuid(),'SIM-PLANT-B',1);
select public.create_integration_site_mapping(current_setting('f16.org')::uuid,'92000000-0000-4000-8000-000000001693',current_setting('f16.stale')::uuid,gen_random_uuid(),'SIM-PLANT-C',1);
reset role;
select current_setting('f16.org')||'|'||current_setting('f16.dup')||'|'||current_setting('f16.arch')||'|'||current_setting('f16.stale');
commit;
