\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000001791','f17-owner@example.test',now()),
('00000000-0000-4000-8000-000000001792','f17-admin@example.test',now()),
('00000000-0000-4000-8000-000000001793','f17-guard@example.test',now()),
('00000000-0000-4000-8000-000000001794','f17-foreign-owner@example.test',now());
set local role service_role;
select set_config('f17.org',public.provision_organization('90000000-0000-4000-8000-000000001791','F17 synthetic A','00000000-0000-4000-8000-000000001791')::text,true);
select set_config('f17.foreign',public.provision_organization('90000000-0000-4000-8000-000000001794','F17 synthetic B','00000000-0000-4000-8000-000000001794')::text,true);
reset role;
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('f17.org')::uuid,'00000000-0000-4000-8000-000000001792','admin'),
(current_setting('f17.org')::uuid,'00000000-0000-4000-8000-000000001793','guard');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000001791',current_setting('f17.org')::uuid,'Synthetic A'),
('91000000-0000-4000-8000-000000001794',current_setting('f17.foreign')::uuid,'Synthetic B');
insert into public.sites(id,organization_id,client_id,name) values
('92000000-0000-4000-8000-000000001791',current_setting('f17.org')::uuid,'91000000-0000-4000-8000-000000001791','Synthetic A'),
('92000000-0000-4000-8000-000000001794',current_setting('f17.foreign')::uuid,'91000000-0000-4000-8000-000000001794','Synthetic B');
update public.organization_modules set enabled=true where organization_id=current_setting('f17.org')::uuid and module_key in ('indicators','equipment','monitoring');
select current_setting('f17.org');
commit;
