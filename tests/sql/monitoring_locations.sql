\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000091','hp-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000092','hp-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000093','hp-guard@example.test',now()),
('00000000-0000-4000-8000-000000000094','hp-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000095','hp-supervisor@example.test',now()),
('00000000-0000-4000-8000-000000000096','hp-monitor@example.test',now());
set local role service_role;
select set_config('hp.a',public.provision_organization('90000000-0000-4000-8000-000000000091','Patrol A','00000000-0000-4000-8000-000000000091')::text,true);
select set_config('hp.b',public.provision_organization('90000000-0000-4000-8000-000000000092','Patrol B','00000000-0000-4000-8000-000000000092')::text,true);
reset role;
select set_config('hp.site','92000000-0000-4000-8000-000000000091',true);
select set_config('hp.other_site','92000000-0000-4000-8000-000000000092',true);
select set_config('hp.bsite','92000000-0000-4000-8000-000000000093',true);
select set_config('hp.post','93000000-0000-4000-8000-000000000091',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000093','guard'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000094','guard'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000095','supervisor'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000096','monitor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000091',current_setting('hp.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000092',current_setting('hp.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('hp.site')::uuid,current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000091','Site A1'),
(current_setting('hp.other_site')::uuid,current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000091','Site A2'),
(current_setting('hp.bsite')::uuid,current_setting('hp.b')::uuid,'91000000-0000-4000-8000-000000000092','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('hp.post')::uuid,current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000000092',current_setting('hp.a')::uuid,current_setting('hp.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000000093',current_setting('hp.b')::uuid,current_setting('hp.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000095'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000093'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000094'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000096');
set local role service_role;
select public.configure_patrol_evidence_key(repeat('11',32));
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$
declare a uuid:=current_setting('hp.a')::uuid;g uuid:='00000000-0000-4000-8000-000000000093';post uuid:=current_setting('hp.post')::uuid;si uuid:=current_setting('hp.site')::uuid;p1 uuid;p2 uuid;r uuid;v uuid;q uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');
begin
 perform public.upsert_personnel_profile(a,g,'HP-93','Guard Fictitious');
 perform public.set_personnel_post(a,g,post,true);
 perform set_config('hp.shift',public.schedule_work_shift(a,g,post,t-interval '30 minutes',t+interval '1 hour','UTC',5)::text,true);
 g:='00000000-0000-4000-8000-000000000094';
 perform public.upsert_personnel_profile(a,g,'HP-94','Second Guard');perform public.set_personnel_post(a,g,post,true);
 perform set_config('hp.second_shift',public.schedule_work_shift(a,g,post,t-interval '10 minutes',t+interval '2 hours','UTC',5)::text,true);
 p1:=public.save_patrol_point(a,si,null,null,'F05-1','Gate','',32.5,-117,500);
 select code into q from public.patrol_print_codes(a,si,array[p1]);perform set_config('hp.q1',q::text,true);
 p2:=public.save_patrol_point(a,si,null,null,'F05-2','Warehouse','',null,null,null);
 r:=public.save_patrol_route(a,si,post,null,null,'F05 route',60,array[p1,p2]);select revision_id into v from public.list_patrol_routes(a,si) where route_id=r;
 perform public.set_patrol_route_enabled(a,si,r,v,true);
 perform set_config('hp.patrolroute',r::text,true);perform set_config('hp.patrolrev',v::text,true);perform set_config('hp.patrolrun',gen_random_uuid()::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
do $$
declare a uuid:=current_setting('hp.a')::uuid;s uuid:=current_setting('hp.shift')::uuid;n uuid:=current_setting('hp.second_shift')::uuid;
begin
 perform public.submit_attendance_operation(a,s,'in',gen_random_uuid(),clock_timestamp(),true);
 perform public.start_patrol_run(a,s,current_setting('hp.patrolroute')::uuid,current_setting('hp.patrolrev')::uuid,current_setting('hp.patrolrun')::uuid);
 perform public.sync_patrol_visit(a,current_setting('hp.patrolrun')::uuid,1,current_setting('hp.q1')::uuid,gen_random_uuid(),32.50024,-117.00024,7,clock_timestamp(),false);
 perform public.register_visitor_entry(a,s,gen_random_uuid(),'Synthetic visitor','other');
 perform public.report_incident(a,s,gen_random_uuid(),'access','medium','Synthetic incident','Synthetic incident description');
end $$;


select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000094',true);
select public.submit_attendance_operation(current_setting('hp.a')::uuid,current_setting('hp.second_shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
do $$ begin
 begin perform public.monitoring_locations(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,0);raise exception 'Guard location access';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000096',true);
do $$
declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;r record;
begin
 if (select count(*) from public.monitoring_locations(a,si,0))<>2 then raise exception 'Missing confirmed shift';end if;
 select * into strict r from public.monitoring_locations(a,si,0) x where x.shift_id=current_setting('hp.shift')::uuid;
 if r.sample_state<>'recent' or r.latitude is distinct from 32.500::numeric or r.longitude is distinct from -117.000::numeric or r.accuracy_m is distinct from 7 then raise exception 'Incorrect coarse sample: %',to_jsonb(r);end if;
 if not exists(select 1 from public.monitoring_locations(a,si,0) x where x.shift_id=current_setting('hp.second_shift')::uuid and x.sample_state='no_scan' and x.latitude is null and x.longitude is null) then raise exception 'Missing scan invented location';end if;
 begin perform public.monitoring_locations(a,current_setting('hp.other_site')::uuid,0);raise exception 'Unassigned site';exception when insufficient_privilege then null;end;
 begin perform public.monitoring_locations(current_setting('hp.b')::uuid,current_setting('hp.bsite')::uuid,0);raise exception 'Cross tenant';exception when insufficient_privilege then null;end;
 begin perform public.monitoring_locations(a,si,1);raise exception 'Invalid offset';exception when invalid_parameter_value then null;end;
end $$;
reset role;
-- Privileged test fixtures only: simulate deferred, stale and inaccurate samples.
update sv_private.patrol_visits set capture_source='deferred' where run_id=current_setting('hp.patrolrun')::uuid;
set local role authenticated;
do $$ begin
 if not exists(select 1 from public.monitoring_locations(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,0) x where x.shift_id=current_setting('hp.shift')::uuid and x.sample_state='deferred_or_legacy' and x.latitude is null and x.longitude is null and x.accuracy_m is null) then raise exception 'Deferred coordinates exposed';end if;
end $$;
reset role;
update sv_private.patrol_visits set capture_source='live',captured_at=clock_timestamp()-interval '61 minutes' where run_id=current_setting('hp.patrolrun')::uuid;
set local role authenticated;
do $$ begin
 if not exists(select 1 from public.monitoring_locations(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,0) x where x.shift_id=current_setting('hp.shift')::uuid and x.sample_state='stale' and x.latitude is null) then raise exception 'Stale sample exposed';end if;
end $$;
reset role;
update sv_private.patrol_visits set captured_at=clock_timestamp(),accuracy_m=101 where run_id=current_setting('hp.patrolrun')::uuid;
set local role authenticated;
do $$ begin
 if not exists(select 1 from public.monitoring_locations(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,0) x where x.shift_id=current_setting('hp.shift')::uuid and x.sample_state='imprecise' and x.latitude is null) then raise exception 'Imprecise sample exposed';end if;
end $$;
-- Real checkout removes the shift and its sample.
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
select public.submit_attendance_operation(current_setting('hp.a')::uuid,current_setting('hp.shift')::uuid,'out',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000096',true);
do $$ begin
 if exists(select 1 from public.monitoring_locations(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,0) x where x.shift_id=current_setting('hp.shift')::uuid) then raise exception 'Closed shift exposed';end if;
end $$;
reset role;
delete from public.site_assignments where organization_id=current_setting('hp.a')::uuid and user_id='00000000-0000-4000-8000-000000000096';
set local role authenticated;
do $$ begin
 begin perform public.monitoring_locations(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,0);raise exception 'Revoked assignment';exception when insufficient_privilege then null;end;
end $$;
reset role;
update public.organization_modules set enabled=false where organization_id=current_setting('hp.a')::uuid and module_key='monitoring';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$ begin
 begin perform public.monitoring_locations(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,0);raise exception 'Disabled module';exception when insufficient_privilege then null;end;
end $$;
reset role;
set local role anon;
do $$ begin
 begin perform public.monitoring_locations(null,null,0);raise exception 'Anonymous access';exception when insufficient_privilege then null;end;
end $$;
reset role;
rollback;
select 'F06.02 location privacy checks passed' as result;
