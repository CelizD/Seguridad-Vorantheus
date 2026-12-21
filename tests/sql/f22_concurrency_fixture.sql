\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000003491','f22-race-owner@example.test',now()),
('00000000-0000-4000-8000-000000003493','f22-race-admin@example.test',now());
set local role service_role;
select set_config('fcr.org',public.provision_organization('90000000-0000-4000-8000-000000003491','Synthetic F22 race','00000000-0000-4000-8000-000000003491')::text,true);
reset role;
insert into public.organization_members(organization_id,user_id,role) values(current_setting('fcr.org')::uuid,'00000000-0000-4000-8000-000000003493','admin');
insert into public.clients(id,organization_id,name) values('91000000-0000-4000-8000-000000003491',current_setting('fcr.org')::uuid,'Synthetic race client');
update public.organization_modules set enabled=true where organization_id=current_setting('fcr.org')::uuid and module_key='commercial';
select current_setting('fcr.org')||'|91000000-0000-4000-8000-000000003491';
commit;
