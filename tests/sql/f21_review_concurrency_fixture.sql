\set ON_ERROR_STOP on
begin;
set local timezone = 'UTC';
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000003291','pc-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000003292','pc-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000003293','pc-worker-a@example.test',now()),
('00000000-0000-4000-8000-000000003294','pc-worker-a2@example.test',now()),
('00000000-0000-4000-8000-000000003295','pc-worker-b@example.test',now()),
('00000000-0000-4000-8000-000000003296','pc-admin@example.test',now()),
('00000000-0000-4000-8000-000000003297','pc-hr@example.test',now()),
('00000000-0000-4000-8000-000000003298','pc-supervisor@example.test',now()),
('00000000-0000-4000-8000-000000003299','pc-auditor@example.test',now());
set local role service_role;
select set_config('pc.a',public.provision_organization('90000000-0000-4000-8000-000000003291','Consolidation A','00000000-0000-4000-8000-000000003291')::text,true);
select set_config('pc.b',public.provision_organization('90000000-0000-4000-8000-000000003292','Consolidation B','00000000-0000-4000-8000-000000003292')::text,true);
reset role;
select set_config('pc.d',(current_date-10)::text,true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('pc.a')::uuid,'00000000-0000-4000-8000-000000003293','guard'),
(current_setting('pc.a')::uuid,'00000000-0000-4000-8000-000000003294','guard'),
(current_setting('pc.b')::uuid,'00000000-0000-4000-8000-000000003295','guard'),
(current_setting('pc.a')::uuid,'00000000-0000-4000-8000-000000003296','admin'),
(current_setting('pc.a')::uuid,'00000000-0000-4000-8000-000000003297','hr'),
(current_setting('pc.a')::uuid,'00000000-0000-4000-8000-000000003298','supervisor'),
(current_setting('pc.a')::uuid,'00000000-0000-4000-8000-000000003299','auditor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000003291',current_setting('pc.a')::uuid,'Synthetic A'),
('91000000-0000-4000-8000-000000003292',current_setting('pc.b')::uuid,'Synthetic B');
insert into public.sites(id,organization_id,client_id,name) values
('92000000-0000-4000-8000-000000003291',current_setting('pc.a')::uuid,'91000000-0000-4000-8000-000000003291','Synthetic site A'),
('92000000-0000-4000-8000-000000003292',current_setting('pc.b')::uuid,'91000000-0000-4000-8000-000000003292','Synthetic site B');
insert into public.posts(id,organization_id,site_id,name) values
('93000000-0000-4000-8000-000000003291',current_setting('pc.a')::uuid,'92000000-0000-4000-8000-000000003291','Synthetic post A'),
('93000000-0000-4000-8000-000000003292',current_setting('pc.b')::uuid,'92000000-0000-4000-8000-000000003292','Synthetic post B');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003291',true);
do $$ declare a uuid:=current_setting('pc.a')::uuid;d date:=current_setting('pc.d')::date;
begin
 update public.organization_modules set enabled=true where organization_id=a and module_key='prepayroll';
 perform public.upsert_personnel_profile(a,'00000000-0000-4000-8000-000000003293','PC-1','Fictitious guard 1');
 perform public.upsert_personnel_profile(a,'00000000-0000-4000-8000-000000003294','PC-2','Fictitious guard 2');
 perform set_config('pc.period',public.create_prepayroll_period(a,d,d+1,gen_random_uuid())::text,true);
 perform set_config('pc.next',public.create_prepayroll_period(a,d+1,d+2,gen_random_uuid())::text,true);
 perform set_config('pc.empty',public.create_prepayroll_period(a,d+2,d+3,gen_random_uuid())::text,true);
 perform set_config('pc.page',public.create_prepayroll_period(a,d+3,d+4,gen_random_uuid())::text,true);
 perform set_config('pc.future',public.create_prepayroll_period(a,current_date+2,current_date+3,gen_random_uuid())::text,true);
 perform set_config('pc.today',public.create_prepayroll_period(a,current_date-1,current_date+1,gen_random_uuid())::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003292',true);
do $$ declare b uuid:=current_setting('pc.b')::uuid;d date:=current_setting('pc.d')::date;
begin
 update public.organization_modules set enabled=true where organization_id=b and module_key='prepayroll';
 perform public.upsert_personnel_profile(b,'00000000-0000-4000-8000-000000003295','PC-3','Fictitious guard B');
 perform set_config('pc.foreign',public.create_prepayroll_period(b,d,d+1,gen_random_uuid())::text,true);
end $$;
reset role;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003291',true);
-- Two synthetic shifts: one confirmed and one missing both marks.
do $$ declare a uuid:=current_setting('pc.a')::uuid; d date:=current_setting('pc.d')::date;
 g uuid:='00000000-0000-4000-8000-000000003293'; o uuid:='00000000-0000-4000-8000-000000003291';
 s uuid:='92000000-0000-4000-8000-000000003291'; p uuid:='93000000-0000-4000-8000-000000003291';
 i uuid:='a1000000-0000-4000-8000-000000000001'; j uuid:='a1000000-0000-4000-8000-000000000002';
begin
 insert into sv_private.work_shifts(id,organization_id,site_id,post_id,user_id,starts_at,ends_at,time_zone,grace_minutes,created_by)
 values(i,a,s,p,g,d::timestamp at time zone 'UTC',(d+time '01:00') at time zone 'UTC','UTC',5,o),
 (j,a,s,p,g,(d+1)::timestamp at time zone 'UTC',(d+1+time '01:00') at time zone 'UTC','UTC',5,o);
 insert into sv_private.attendance_events(organization_id,shift_id,user_id,kind,request_id,recorded_at,location_status,source)
 values(a,i,g,'in',gen_random_uuid(),d::timestamp at time zone 'UTC','not_configured','online'),
 (a,i,g,'out',gen_random_uuid(),(d+time '01:00') at time zone 'UTC','not_configured','online');
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003291',true);
select set_config('pr.r',public.create_prepayroll_revision(current_setting('pc.a')::uuid,current_setting('pc.period')::uuid,gen_random_uuid())::text,true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003296',true);
select public.decide_prepayroll_revision(current_setting('pc.a')::uuid,current_setting('pc.period')::uuid,current_setting('pr.r')::uuid,'reviewed',gen_random_uuid());
reset role;
select current_setting('pc.a'),current_setting('pc.period'),current_setting('pr.r');
commit;
