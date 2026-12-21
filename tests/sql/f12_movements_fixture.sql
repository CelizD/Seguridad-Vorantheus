\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000891','veh-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000892','veh-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000893','veh-guard@example.test',now()),
('00000000-0000-4000-8000-000000000894','veh-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000895','veh-supervisor@example.test',now());
set local role service_role;
select set_config('visitors.a',public.provision_organization('90000000-0000-4000-8000-000000000891','Patrol A','00000000-0000-4000-8000-000000000891')::text,true);
select set_config('visitors.b',public.provision_organization('90000000-0000-4000-8000-000000000892','Patrol B','00000000-0000-4000-8000-000000000892')::text,true);
reset role;
select set_config('visitors.site','92000000-0000-4000-8000-000000000891',true);
select set_config('visitors.other_site','92000000-0000-4000-8000-000000000892',true);
select set_config('visitors.bsite','92000000-0000-4000-8000-000000000893',true);
select set_config('visitors.post','93000000-0000-4000-8000-000000000891',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000000893','guard'),
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000000894','guard'),
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000000895','supervisor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000891',current_setting('visitors.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000892',current_setting('visitors.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('visitors.site')::uuid,current_setting('visitors.a')::uuid,'91000000-0000-4000-8000-000000000891','Site A1'),
(current_setting('visitors.other_site')::uuid,current_setting('visitors.a')::uuid,'91000000-0000-4000-8000-000000000891','Site A2'),
(current_setting('visitors.bsite')::uuid,current_setting('visitors.b')::uuid,'91000000-0000-4000-8000-000000000892','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('visitors.post')::uuid,current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000000892',current_setting('visitors.a')::uuid,current_setting('visitors.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000000893',current_setting('visitors.b')::uuid,current_setting('visitors.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000000895'),
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000000893'),
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000000894');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000891',true);
reset role;
insert into public.posts(id,organization_id,site_id,name) values('93000000-0000-4000-8000-000000000894',current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'Other entrance');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000891',true);
do $$
declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;p uuid:=current_setting('visitors.post')::uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');k uuid:=gen_random_uuid();i uuid;j uuid;o uuid;c uuid;n uuid;rec jsonb;actor uuid:='00000000-0000-4000-8000-000000000893';
begin
 perform public.upsert_personnel_profile(a,actor,'VEH-93','Guard fictitious');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('vi.shift',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);
 actor:='00000000-0000-4000-8000-000000000894';perform public.upsert_personnel_profile(a,actor,'VEH-94','Other guard');perform public.set_personnel_post(a,actor,'93000000-0000-4000-8000-000000000894',true);
 perform set_config('vi.other_shift',public.schedule_work_shift(a,actor,'93000000-0000-4000-8000-000000000894',t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);

 actor:='00000000-0000-4000-8000-000000000895';perform public.upsert_personnel_profile(a,actor,'VEH-95','Supervisor synthetic');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('vi.relief',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);
 update public.organization_modules set enabled=true where organization_id=a and module_key='vehicles';
 i:=public.register_vehicle(a,si,gen_random_uuid(),'VEH-1','ABC-123','MX','BC','car','employee');
 j:=public.register_vehicle(a,si,gen_random_uuid(),'VEH-2','XYZ-456','MX','BC','truck','supplier');
 o:=public.register_vehicle(a,current_setting('visitors.other_site')::uuid,gen_random_uuid(),'VEH-3','OTH-1','MX','BC','van','company');
 c:=public.register_vehicle(a,si,gen_random_uuid(),'VEH-4','RET-1','MX','BC','car','employee');
 perform public.retire_vehicle(a,si,c);
 perform set_config('vh.car',i::text,true);perform set_config('vh.truck',j::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000893',true);
select public.submit_attendance_operation(current_setting('visitors.a')::uuid,current_setting('vi.shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000894',true);
select public.submit_attendance_operation(current_setting('visitors.a')::uuid,current_setting('vi.other_shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000895',true);
select public.submit_attendance_operation(current_setting('visitors.a')::uuid,current_setting('vi.relief')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
reset role;
select concat_ws('|',current_setting('visitors.a'),current_setting('visitors.site'),current_setting('vi.shift'),current_setting('vi.other_shift'),current_setting('vi.relief'),current_setting('vh.car'),current_setting('vh.truck'));
commit;
