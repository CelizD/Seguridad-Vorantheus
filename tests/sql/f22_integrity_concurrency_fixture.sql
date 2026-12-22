\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000003891','f22-integrity-race-owner@example.test',now()),
('00000000-0000-4000-8000-000000003893','f22-integrity-race-admin@example.test',now());
set local role service_role;
select set_config('fcr.org',public.provision_organization('90000000-0000-4000-8000-000000003891','Synthetic F22 integrity race','00000000-0000-4000-8000-000000003891')::text,true);
reset role;
insert into public.organization_members(organization_id,user_id,role) values(current_setting('fcr.org')::uuid,'00000000-0000-4000-8000-000000003893','admin');
insert into public.clients(id,organization_id,name) values('91000000-0000-4000-8000-000000003891',current_setting('fcr.org')::uuid,'Synthetic race client');
update public.organization_modules set enabled=true where organization_id=current_setting('fcr.org')::uuid and module_key='commercial';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003891',true);
select set_config('fcr.ref',public.register_commercial_service_reference(current_setting('fcr.org')::uuid,'91000000-0000-4000-8000-000000003891','DRAFT-REF','guarding',gen_random_uuid())::text,true);
select set_config('fcr.proposal',public.create_commercial_proposal(current_setting('fcr.org')::uuid,'91000000-0000-4000-8000-000000003891',current_setting('fcr.ref')::uuid,'DRAFT-01',1,100,'MXN','month',((clock_timestamp() at time zone 'UTC')::date+30),gen_random_uuid())::text,true);
select current_setting('fcr.org')||'|91000000-0000-4000-8000-000000003891|'||current_setting('fcr.ref')||'|'||current_setting('fcr.proposal');
commit;
