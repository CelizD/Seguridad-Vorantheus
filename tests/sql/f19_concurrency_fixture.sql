\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000002391','p19-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000002392','p19-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000002393','p19-guard@example.test',now()),
('00000000-0000-4000-8000-000000002394','p19-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000002395','p19-supervisor@example.test',now()),
('00000000-0000-4000-8000-000000002396','p19-admin@example.test',now());
set local role service_role;
select set_config('p19.a',public.provision_organization('90000000-0000-4000-8000-000000002391','Patrol A','00000000-0000-4000-8000-000000002391')::text,true);
select set_config('p19.b',public.provision_organization('90000000-0000-4000-8000-000000002392','Patrol B','00000000-0000-4000-8000-000000002392')::text,true);
reset role;
select set_config('p19.site','92000000-0000-4000-8000-000000002391',true);
select set_config('p19.other_site','92000000-0000-4000-8000-000000002392',true);
select set_config('p19.bsite','92000000-0000-4000-8000-000000002393',true);
select set_config('p19.post','93000000-0000-4000-8000-000000002391',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('p19.a')::uuid,'00000000-0000-4000-8000-000000002393','guard'),
(current_setting('p19.a')::uuid,'00000000-0000-4000-8000-000000002394','guard'),
(current_setting('p19.a')::uuid,'00000000-0000-4000-8000-000000002395','supervisor'),
(current_setting('p19.a')::uuid,'00000000-0000-4000-8000-000000002396','admin');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000002391',current_setting('p19.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000002392',current_setting('p19.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('p19.site')::uuid,current_setting('p19.a')::uuid,'91000000-0000-4000-8000-000000002391','Site A1'),
(current_setting('p19.other_site')::uuid,current_setting('p19.a')::uuid,'91000000-0000-4000-8000-000000002391','Site A2'),
(current_setting('p19.bsite')::uuid,current_setting('p19.b')::uuid,'91000000-0000-4000-8000-000000002392','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('p19.post')::uuid,current_setting('p19.a')::uuid,current_setting('p19.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000002392',current_setting('p19.a')::uuid,current_setting('p19.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000002393',current_setting('p19.b')::uuid,current_setting('p19.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('p19.a')::uuid,current_setting('p19.site')::uuid,'00000000-0000-4000-8000-000000002395'),
(current_setting('p19.a')::uuid,current_setting('p19.site')::uuid,'00000000-0000-4000-8000-000000002393'),
(current_setting('p19.a')::uuid,current_setting('p19.site')::uuid,'00000000-0000-4000-8000-000000002394');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002391',true);
reset role;
insert into public.posts(id,organization_id,site_id,name) values('93000000-0000-4000-8000-000000002394',current_setting('p19.a')::uuid,current_setting('p19.site')::uuid,'Other entrance');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002391',true);
do $$
declare a uuid:=current_setting('p19.a')::uuid;si uuid:=current_setting('p19.site')::uuid;p uuid:=current_setting('p19.post')::uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');k uuid:=gen_random_uuid();i uuid;j uuid;o uuid;c uuid;n uuid;rec jsonb;actor uuid:='00000000-0000-4000-8000-000000002393';
begin
 perform public.upsert_personnel_profile(a,actor,'P19-93','Guard fictitious');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('p19.shift',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);
 actor:='00000000-0000-4000-8000-000000002394';perform public.upsert_personnel_profile(a,actor,'P19-94','Other guard');perform public.set_personnel_post(a,actor,'93000000-0000-4000-8000-000000002394',true);
 perform set_config('p19.other_shift',public.schedule_work_shift(a,actor,'93000000-0000-4000-8000-000000002394',t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);

 actor:='00000000-0000-4000-8000-000000002395';perform public.upsert_personnel_profile(a,actor,'P19-95','Supervisor synthetic');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('p19.relief',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);


 update public.organization_modules set enabled=true where organization_id=a and module_key='parcels';
 i:=public.register_parcel_receiving_point(a,si,p,gen_random_uuid());
 perform set_config('p19.point',i::text,true);
end $$;

select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002393',true);
select public.submit_attendance_operation(current_setting('p19.a')::uuid,current_setting('p19.shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002394',true);
select public.submit_attendance_operation(current_setting('p19.a')::uuid,current_setting('p19.other_shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002395',true);
select public.submit_attendance_operation(current_setting('p19.a')::uuid,current_setting('p19.relief')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002393',true);
do $$ declare a uuid:=current_setting('p19.a')::uuid;s uuid:=current_setting('p19.shift')::uuid;i integer;
begin
 for i in 1..2 loop
  perform set_config('p19.receipt'||i,public.record_parcel_receipt(a,s,gen_random_uuid(),'box','unknown','AREA-01','carrier_label','DOC-1',true)::text,true);
 end loop;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002391',true);
do $$ declare a uuid:=current_setting('p19.a')::uuid;s uuid:=current_setting('p19.site')::uuid;i integer;
begin
 for i in 1..2 loop
  perform set_config('p19.pass'||i,public.create_parcel_delivery_authorization(a,s,current_setting('p19.receipt'||i)::uuid,gen_random_uuid(),60)::text,true);
 end loop;
end $$;
reset role;
select current_setting('p19.a'),current_setting('p19.shift'),current_setting('p19.relief'),current_setting('p19.pass1'),current_setting('p19.pass2');
commit;
