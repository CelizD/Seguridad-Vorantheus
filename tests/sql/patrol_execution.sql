\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000091','patrol-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000092','patrol-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000093','patrol-guard@example.test',now()),
('00000000-0000-4000-8000-000000000094','patrol-admin@example.test',now()),
('00000000-0000-4000-8000-000000000095','patrol-supervisor@example.test',now());
set local role service_role;
select set_config('patrol.a',public.provision_organization('90000000-0000-4000-8000-000000000091','Patrol A','00000000-0000-4000-8000-000000000091')::text,true);
select set_config('patrol.b',public.provision_organization('90000000-0000-4000-8000-000000000092','Patrol B','00000000-0000-4000-8000-000000000092')::text,true);
reset role;
select set_config('patrol.site','92000000-0000-4000-8000-000000000091',true);
select set_config('patrol.other_site','92000000-0000-4000-8000-000000000092',true);
select set_config('patrol.bsite','92000000-0000-4000-8000-000000000093',true);
select set_config('patrol.post','93000000-0000-4000-8000-000000000091',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('patrol.a')::uuid,'00000000-0000-4000-8000-000000000093','guard'),
(current_setting('patrol.a')::uuid,'00000000-0000-4000-8000-000000000094','admin'),
(current_setting('patrol.a')::uuid,'00000000-0000-4000-8000-000000000095','supervisor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000091',current_setting('patrol.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000092',current_setting('patrol.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('patrol.site')::uuid,current_setting('patrol.a')::uuid,'91000000-0000-4000-8000-000000000091','Site A1'),
(current_setting('patrol.other_site')::uuid,current_setting('patrol.a')::uuid,'91000000-0000-4000-8000-000000000091','Site A2'),
(current_setting('patrol.bsite')::uuid,current_setting('patrol.b')::uuid,'91000000-0000-4000-8000-000000000092','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('patrol.post')::uuid,current_setting('patrol.a')::uuid,current_setting('patrol.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000000092',current_setting('patrol.a')::uuid,current_setting('patrol.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000000093',current_setting('patrol.b')::uuid,current_setting('patrol.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('patrol.a')::uuid,current_setting('patrol.site')::uuid,'00000000-0000-4000-8000-000000000095'),
(current_setting('patrol.a')::uuid,current_setting('patrol.site')::uuid,'00000000-0000-4000-8000-000000000093');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$
declare a uuid:=current_setting('patrol.a')::uuid;site uuid:=current_setting('patrol.site')::uuid;post uuid:=current_setting('patrol.post')::uuid;
 g uuid:='00000000-0000-4000-8000-000000000093';p uuid;points uuid[]:=array[]::uuid[];r uuid;rev uuid;s uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');i integer;c uuid;
begin
 perform public.upsert_personnel_profile(a,g,'PAT-93','Guard Fictitious');perform public.set_personnel_post(a,g,post,true);
 s:=public.schedule_work_shift(a,g,post,t-interval '30 minutes',t+interval '2 hours','UTC',5);perform set_config('patrol.shift',s::text,true);
 for i in 1..5 loop
  p:=public.save_patrol_point(a,site,null,null,'P-'||i,'Point '||i,'Instruction '||i,case when i<5 then 32.5 end,case when i<5 then -117 end,case when i<5 then 50 end);
  points:=array_append(points,p);select code into c from public.patrol_print_codes(a,site,array[p]);
  perform set_config('patrol.point'||i,p::text,true);perform set_config('patrol.code'||i,c::text,true);
 end loop;
 r:=public.save_patrol_route(a,site,post,null,null,'Hourly route',15,points);
 select revision_id into rev from public.list_patrol_routes(a,site) where route_id=r;
 perform public.set_patrol_route_enabled(a,site,r,rev,true);
 perform set_config('patrol.route',r::text,true);perform set_config('patrol.rev',rev::text,true);
 r:=public.save_patrol_route(a,site,post,null,null,'Other route',60,array[points[1]]);
 select revision_id into rev from public.list_patrol_routes(a,site) where route_id=r;
 perform public.set_patrol_route_enabled(a,site,r,rev,true);
 perform set_config('patrol.route2',r::text,true);perform set_config('patrol.rev2',rev::text,true);
 p:=public.save_patrol_point(a,current_setting('patrol.other_site')::uuid,null,null,'P-X','Other site','',null,null,null);
 select code into c from public.patrol_print_codes(a,current_setting('patrol.other_site')::uuid,array[p]);
 perform set_config('patrol.other_code',c::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
do $$
declare a uuid:=current_setting('patrol.a')::uuid;s uuid:=current_setting('patrol.shift')::uuid;r uuid:=current_setting('patrol.route')::uuid;v uuid:=current_setting('patrol.rev')::uuid;
 run uuid:='95000000-0000-4000-8000-000000000001';r2 uuid:=current_setting('patrol.route2')::uuid;v2 uuid:=current_setting('patrol.rev2')::uuid;j jsonb;
begin
 if exists(select 1 from public.list_patrol_run_options(a)) then raise exception 'Options without entry';end if;
 begin perform public.start_patrol_run(a,s,r,v,run);raise exception 'Started without entry';exception when object_not_in_prerequisite_state then null;end;
 perform public.submit_attendance_operation(a,s,'in','95000000-0000-4000-8000-000000000101',clock_timestamp(),true);
 if (select count(*) from public.list_patrol_run_options(a) where can_start)<>2 then raise exception 'Active eligible route options';end if;
 begin perform public.start_patrol_run(a,s,r,v2,run);raise exception 'Route/revision mismatch';exception when serialization_failure then null;end;
 if public.start_patrol_run(a,s,r,v,run) is distinct from run or public.start_patrol_run(a,s,r,v,run) is distinct from run then raise exception 'Start replay';end if;
 if public.get_active_patrol_run(a) is distinct from run then raise exception 'Active run';end if;
 if exists(select 1 from public.list_patrol_run_options(a) where can_start or active_run_id is distinct from run) then raise exception 'Open-run list';end if;
 begin perform public.start_patrol_run(a,s,r2,v2,'95000000-0000-4000-8000-000000000002');raise exception 'Parallel run';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.start_patrol_run(a,s,r2,v2,run);raise exception 'Start request reused';exception when invalid_parameter_value then null;end;
 begin perform public.finish_patrol_run(a,run,'95000000-0000-4000-8000-000000000020',true);raise exception 'Completed without scans';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.visit_patrol_point(a,run,2,current_setting('patrol.code2')::uuid,'95000000-0000-4000-8000-000000000011',32.5,-117,5);raise exception 'Skipped step';exception when serialization_failure then null;end;
 begin perform public.visit_patrol_point(a,run,1,current_setting('patrol.code2')::uuid,'95000000-0000-4000-8000-000000000011',32.5,-117,5);raise exception 'Out-of-order QR';exception when invalid_parameter_value then null;end;
 begin perform public.visit_patrol_point(a,run,1,current_setting('patrol.other_code')::uuid,'95000000-0000-4000-8000-000000000011',32.5,-117,5);raise exception 'Other site QR';exception when invalid_parameter_value then null;end;
 begin perform public.visit_patrol_point(a,run,1,current_setting('patrol.code1')::uuid,'95000000-0000-4000-8000-000000000011',32.5,null,5);raise exception 'Partial GPS';exception when invalid_parameter_value then null;end;
 j:=public.get_patrol_run(a,run,true);
 if j->>'status' is distinct from 'in_progress' or jsonb_array_length(j->'steps')<>5 or (j->>'visited_points')::integer<>0 or j->'steps'->0->>'name' is distinct from 'Point 1' then raise exception 'Initial snapshot';end if;
 if j::text like '%"latitude"%' or j::text like '%"longitude"%' or j::text like '%'||current_setting('patrol.code1')||'%' then raise exception 'Raw coordinates or token leak';end if;
 begin perform 1 from sv_private.patrol_visits;raise exception 'Direct visit table';exception when insufficient_privilege then null;end;
 begin perform public.list_patrol_runs(a,false,current_date-7,current_date+1);raise exception 'Guard team list';exception when insufficient_privilege then null;end;
 begin perform public.get_patrol_run(current_setting('patrol.b')::uuid,run,true);raise exception 'Cross tenant read';exception when insufficient_privilege then null;end;
end $$;
-- Change the catalogue after start. The run continues with its snapshot; old QR is revoked.
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$
declare a uuid:=current_setting('patrol.a')::uuid;site uuid:=current_setting('patrol.site')::uuid;p uuid:=current_setting('patrol.point1')::uuid;c uuid;r3 uuid;v3 uuid;
begin
 perform public.save_patrol_point(a,site,p,1,'P-1-NEW','Changed name','Changed instructions',0,0,10);
 perform public.rotate_patrol_point_code(a,site,p,2);
 select code into c from public.patrol_print_codes(a,site,array[p]);perform set_config('patrol.new_code',c::text,true);
 perform public.save_patrol_route(a,site,current_setting('patrol.post')::uuid,current_setting('patrol.route')::uuid,current_setting('patrol.rev')::uuid,'Reordered',30,array[current_setting('patrol.point2')::uuid,p]);
 r3:=public.save_patrol_route(a,site,current_setting('patrol.post')::uuid,null,null,'Interruptible route',60,array[p]);
 select revision_id into v3 from public.list_patrol_routes(a,site) where route_id=r3;
 perform public.set_patrol_route_enabled(a,site,r3,v3,true);
 perform set_config('patrol.route3',r3::text,true);perform set_config('patrol.rev3',v3::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
do $$
declare a uuid:=current_setting('patrol.a')::uuid;run uuid:='95000000-0000-4000-8000-000000000001';q uuid:=current_setting('patrol.new_code')::uuid;v record;replay record;j jsonb;i integer;
begin
 begin perform public.visit_patrol_point(a,run,1,current_setting('patrol.code1')::uuid,'95000000-0000-4000-8000-000000000011',32.5,-117,5);raise exception 'Revoked QR';exception when invalid_parameter_value then null;end;
 select * into v from public.visit_patrol_point(a,run,1,q,'95000000-0000-4000-8000-000000000011',32.500001,-117,5);
 if v.step_position is distinct from 1 or v.location_status is distinct from 'inside' then raise exception 'Snapshot GPS failed';end if;
 select * into replay from public.visit_patrol_point(a,run,1,q,'95000000-0000-4000-8000-000000000011',0,0,1000);
 if replay.visit_id is distinct from v.visit_id or replay.recorded_at is distinct from v.recorded_at or replay.location_status is distinct from 'inside' then raise exception 'Scan replay mutated evidence';end if;
 begin perform public.visit_patrol_point(a,run,2,current_setting('patrol.code2')::uuid,'95000000-0000-4000-8000-000000000011',null,null,null);raise exception 'Scan request reused';exception when invalid_parameter_value then null;end;
 begin perform public.visit_patrol_point(a,run,1,q,'95000000-0000-4000-8000-000000000019',32.5,-117,5);raise exception 'Duplicate step';exception when serialization_failure then null;end;
 select * into v from public.visit_patrol_point(a,run,2,current_setting('patrol.code2')::uuid,'95000000-0000-4000-8000-000000000012',null,null,null);if v.location_status is distinct from 'missing' then raise exception 'Missing GPS';end if;
 select * into v from public.visit_patrol_point(a,run,3,current_setting('patrol.code3')::uuid,'95000000-0000-4000-8000-000000000013',32.51,-117,5);if v.location_status is distinct from 'outside' then raise exception 'Outside GPS';end if;
 select * into v from public.visit_patrol_point(a,run,4,current_setting('patrol.code4')::uuid,'95000000-0000-4000-8000-000000000014',32.5,-117,150);if v.location_status is distinct from 'uncertain' then raise exception 'GPS precision';end if;
 select * into v from public.visit_patrol_point(a,run,5,current_setting('patrol.code5')::uuid,'95000000-0000-4000-8000-000000000015',32.5,-117,5);if v.location_status is distinct from 'not_configured' then raise exception 'No reference';end if;
 if public.finish_patrol_run(a,run,'95000000-0000-4000-8000-000000000020',true) is distinct from 'completed' or public.finish_patrol_run(a,run,'95000000-0000-4000-8000-000000000020',true) is distinct from 'completed' then raise exception 'Finish or replay';end if;
 j:=public.get_patrol_run(a,run,true);
 if j->>'route_name' is distinct from 'Hourly route' or j->'steps'->0->>'name' is distinct from 'Point 1' or (j->>'unverified_points')::integer<>4 or (j->>'visited_points')::integer<>5 or j->>'status' is distinct from 'completed' then raise exception 'Historical detail';end if;
 if public.get_active_patrol_run(a) is not null then raise exception 'Completed remained active';end if;
 if (select can_start from public.list_patrol_run_options(a) where route_id=current_setting('patrol.route')::uuid) is distinct from false then raise exception 'Frequency not enforced';end if;
 begin perform public.start_patrol_run(a,current_setting('patrol.shift')::uuid,current_setting('patrol.route')::uuid,(select revision_id from public.list_patrol_run_options(a) where route_id=current_setting('patrol.route')::uuid),'95000000-0000-4000-8000-000000000004');raise exception 'Started before scheduled interval';exception when object_not_in_prerequisite_state then null;end;
 perform public.start_patrol_run(a,current_setting('patrol.shift')::uuid,current_setting('patrol.route3')::uuid,current_setting('patrol.rev3')::uuid,'95000000-0000-4000-8000-000000000003');
 if public.finish_patrol_run(a,'95000000-0000-4000-8000-000000000003','95000000-0000-4000-8000-000000000022',false) is distinct from 'incomplete'
 or public.finish_patrol_run(a,'95000000-0000-4000-8000-000000000003','95000000-0000-4000-8000-000000000022',false) is distinct from 'incomplete' then raise exception 'Interrupt and replay';end if;
 if public.get_patrol_run(a,'95000000-0000-4000-8000-000000000003',true)->>'close_reason' is distinct from 'interrupted' then raise exception 'Interrupt reason';end if;
 perform public.start_patrol_run(a,current_setting('patrol.shift')::uuid,current_setting('patrol.route2')::uuid,current_setting('patrol.rev2')::uuid,'95000000-0000-4000-8000-000000000002');
end $$;
-- Same-tenant supervisor may read only assigned site; cannot mutate another guard's run.
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$
declare a uuid:=current_setting('patrol.a')::uuid;run uuid:='95000000-0000-4000-8000-000000000001';
begin
 if (select count(*) from public.list_patrol_runs(a,false,current_date-7,current_date+1))<>3 or public.get_patrol_run(a,run,false) is null then raise exception 'Scoped supervisor history';end if;
 if public.get_patrol_run(a,run,true) is not null then raise exception 'Supervisor own scope';end if;
 begin perform public.finish_patrol_run(a,run,'95000000-0000-4000-8000-000000000021',false);raise exception 'Supervisor mutated another operator';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
do $$
declare a uuid:=current_setting('patrol.a')::uuid;s uuid:=current_setting('patrol.shift')::uuid;r2 uuid:='95000000-0000-4000-8000-000000000002';j jsonb;
begin
 if (select status from public.submit_attendance_operation(a,s,'out','95000000-0000-4000-8000-000000000102',clock_timestamp(),false)) is distinct from 'pending_review' then raise exception 'Offline checkout pending';end if;
 if public.get_active_patrol_run(a) is distinct from r2 then raise exception 'Unapproved checkout closed run';end if;
 -- Accepted attendance, not an unreviewed claim, bounds online patrol execution.
 perform public.visit_patrol_point(a,r2,1,current_setting('patrol.new_code')::uuid,'95000000-0000-4000-8000-000000000029',0,0,5);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$
declare a uuid:=current_setting('patrol.a')::uuid;op uuid;
begin
 select operation_id into op from public.list_attendance_operations(a,false) where request_id='95000000-0000-4000-8000-000000000102';
 if public.review_attendance_operation(a,op,true) is distinct from 'confirmed' then raise exception 'Approve pending checkout';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
do $$
declare a uuid:=current_setting('patrol.a')::uuid;r2 uuid:='95000000-0000-4000-8000-000000000002';j jsonb;
begin
 j:=public.get_patrol_run(a,r2,true);
 if (j->>'closed_at')::timestamptz<(j->'steps'->0->>'recorded_at')::timestamptz then raise exception 'Backdated patrol end before latest visit';end if;
 if j->>'status' is distinct from 'incomplete' or j->>'close_reason' is distinct from 'shift_closed' or j->>'closed_at' is null or (j->>'can_operate')::boolean then raise exception 'Checkout effective closure';end if;
 if public.get_active_patrol_run(a) is not null or exists(select 1 from public.list_patrol_run_options(a)) then raise exception 'Closed shift available';end if;
 begin perform public.visit_patrol_point(a,r2,1,current_setting('patrol.new_code')::uuid,'95000000-0000-4000-8000-000000000030',0,0,5);raise exception 'Visit after checkout';exception when object_not_in_prerequisite_state then null;end;
 if public.finish_patrol_run(a,r2,'95000000-0000-4000-8000-000000000031',false) is distinct from 'incomplete' then raise exception 'Cannot finalize incomplete';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000092',true);
do $$
declare b uuid:=current_setting('patrol.b')::uuid;
begin
 if exists(select 1 from public.list_patrol_runs(b,false,current_date-7,current_date+1)) or public.get_patrol_run(b,'95000000-0000-4000-8000-000000000001',false) is not null then raise exception 'Tenant history leak';end if;
end $$;
-- Revoking site scope cannot leave a broad read permission.
reset role;
delete from public.site_assignments where organization_id=current_setting('patrol.a')::uuid and user_id='00000000-0000-4000-8000-000000000095';
do $$
begin
 if exists(select 1 from sv_private.patrol_visits v where v.organization_id=current_setting('patrol.a')::uuid and v.run_id='95000000-0000-4000-8000-000000000001' and v.position=1 and (v.latitude is distinct from 32.50000 or v.longitude is distinct from -117.00000)) then raise exception 'GPS rounding or replay changed location';end if;
 if exists(select 1 from sv_private.audit_events e where e.entity_type in ('patrol_runs','patrol_visits') and e.organization_id=current_setting('patrol.a')::uuid and (e.details ?| array['latitude','longitude','qr_code_id','code','request_id'])) then raise exception 'Audit secret or coordinate leak';end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$
begin
 if exists(select 1 from public.list_patrol_runs(current_setting('patrol.a')::uuid,false,current_date-7,current_date+1)) or public.get_patrol_run(current_setting('patrol.a')::uuid,'95000000-0000-4000-8000-000000000001',false) is not null then raise exception 'Revoked supervisor scope';end if;
end $$;
rollback;
