\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000001881','f18-owner@example.test',now()),
('00000000-0000-4000-8000-000000001882','f18-admin@example.test',now()),
('00000000-0000-4000-8000-000000001883','f18-guard@example.test',now()),
('00000000-0000-4000-8000-000000001884','f18-supervisor@example.test',now()),
('00000000-0000-4000-8000-000000001885','f18-foreign@example.test',now());
set local role service_role;
select set_config('f18.org',public.provision_organization('90000000-0000-4000-8000-000000001881','F18 synthetic A','00000000-0000-4000-8000-000000001881')::text,true);
select set_config('f18.foreign',public.provision_organization('90000000-0000-4000-8000-000000001885','F18 synthetic B','00000000-0000-4000-8000-000000001885')::text,true);
reset role;
select set_config('f18.site','92000000-0000-4000-8000-000000001881',true);
select set_config('f18.other','92000000-0000-4000-8000-000000001885',true);
select set_config('f18.post','93000000-0000-4000-8000-000000001881',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('f18.org')::uuid,'00000000-0000-4000-8000-000000001882','admin'),
(current_setting('f18.org')::uuid,'00000000-0000-4000-8000-000000001883','guard'),
(current_setting('f18.org')::uuid,'00000000-0000-4000-8000-000000001884','supervisor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000001881',current_setting('f18.org')::uuid,'Synthetic A'),
('91000000-0000-4000-8000-000000001885',current_setting('f18.foreign')::uuid,'Synthetic B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('f18.site')::uuid,current_setting('f18.org')::uuid,'91000000-0000-4000-8000-000000001881','Synthetic A'),
(current_setting('f18.other')::uuid,current_setting('f18.foreign')::uuid,'91000000-0000-4000-8000-000000001885','Synthetic B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('f18.post')::uuid,current_setting('f18.org')::uuid,current_setting('f18.site')::uuid,'Synthetic post');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('f18.org')::uuid,current_setting('f18.site')::uuid,'00000000-0000-4000-8000-000000001883'),
(current_setting('f18.org')::uuid,current_setting('f18.site')::uuid,'00000000-0000-4000-8000-000000001884');
-- New organization defaults to opt-out.
do $$ begin
 if not exists(select 1 from public.organization_modules where organization_id=current_setting('f18.org')::uuid and module_key='asset_goods' and not enabled) then raise exception 'Missing disabled default';end if;
end $$;
update public.organization_modules set enabled=true where organization_id=current_setting('f18.org')::uuid and module_key='asset_goods';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001881',true);
do $$ declare a uuid:=current_setting('f18.org')::uuid;si uuid:=current_setting('f18.site')::uuid;p uuid:=current_setting('f18.post')::uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');u uuid;
begin
 u:='00000000-0000-4000-8000-000000001883';perform public.upsert_personnel_profile(a,u,'F18-83','Synthetic guard');perform public.set_personnel_post(a,u,p,true);
 perform set_config('f18.shift',public.schedule_work_shift(a,u,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);
 u:='00000000-0000-4000-8000-000000001884';perform public.upsert_personnel_profile(a,u,'F18-84','Synthetic supervisor');perform public.set_personnel_post(a,u,p,true);
 perform set_config('f18.relief',public.schedule_work_shift(a,u,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);
 perform set_config('f18.item',public.register_goods_item(a,si,gen_random_uuid(),'F18-REF','Synthetic reference','asset','piece')::text,true);
 perform set_config('f18.pass',public.create_goods_authorization(a,si,p,gen_random_uuid(),'F18-REF','exit',2,'internal_pass','F18-DOC',60)::text,true);
 perform set_config('f18.pass2',public.create_goods_authorization(a,si,p,gen_random_uuid(),'F18-REF','exit',2,'internal_pass','F18-DOC',60)::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001883',true);
select public.submit_attendance_operation(current_setting('f18.org')::uuid,current_setting('f18.shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001884',true);
select public.submit_attendance_operation(current_setting('f18.org')::uuid,current_setting('f18.relief')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
reset role;
select concat_ws('|',current_setting('f18.org'),current_setting('f18.shift'),current_setting('f18.relief'),current_setting('f18.pass'),current_setting('f18.pass2'));
commit;
