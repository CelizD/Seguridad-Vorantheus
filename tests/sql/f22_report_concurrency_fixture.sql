\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000003791','f22-report-race-owner@example.test',now()),
('00000000-0000-4000-8000-000000003793','f22-report-race-admin@example.test',now());
set local role service_role;
select set_config('fcr.org',public.provision_organization('90000000-0000-4000-8000-000000003791','Synthetic F22 report race','00000000-0000-4000-8000-000000003791')::text,true);
reset role;
insert into public.organization_members(organization_id,user_id,role) values(current_setting('fcr.org')::uuid,'00000000-0000-4000-8000-000000003793','admin');
insert into public.clients(id,organization_id,name) values('91000000-0000-4000-8000-000000003791',current_setting('fcr.org')::uuid,'Synthetic race client');
update public.organization_modules set enabled=true where organization_id=current_setting('fcr.org')::uuid and module_key='commercial';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003791',true);
select set_config('fcr.ref',public.register_commercial_service_reference(current_setting('fcr.org')::uuid,'91000000-0000-4000-8000-000000003791','DRAFT-REF','guarding',gen_random_uuid())::text,true);
select set_config('fcr.proposal',public.create_commercial_proposal(current_setting('fcr.org')::uuid,'91000000-0000-4000-8000-000000003791',current_setting('fcr.ref')::uuid,'DRAFT-01',1,100,'MXN','month',((clock_timestamp() at time zone 'UTC')::date+30),gen_random_uuid())::text,true);
select public.create_commercial_proposal(current_setting('fcr.org')::uuid,'91000000-0000-4000-8000-000000003791',current_setting('fcr.ref')::uuid,'DRAFT-0'||i,1,100,'MXN','month',((clock_timestamp() at time zone 'UTC')::date+30),gen_random_uuid()) from generate_series(2,5) i;
select current_setting('fcr.org')||'|91000000-0000-4000-8000-000000003791';
commit;
