\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000071','shift-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000072','shift-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000073','shift-guard-a@example.test',now()),
('00000000-0000-4000-8000-000000000074','shift-guard-b@example.test',now()),
('00000000-0000-4000-8000-000000000075','shift-supervisor@example.test',now()),
('00000000-0000-4000-8000-000000000076','shift-second-guard@example.test',now());
set local role service_role;
select set_config('s.a',public.provision_organization('90000000-0000-4000-8000-000000000071','Shift A','00000000-0000-4000-8000-000000000071')::text,true);
select set_config('s.b',public.provision_organization('90000000-0000-4000-8000-000000000072','Shift B','00000000-0000-4000-8000-000000000072')::text,true);
reset role;
select set_config('s.g','00000000-0000-4000-8000-000000000073',true);
select set_config('s.g2','00000000-0000-4000-8000-000000000076',true);
select set_config('s.site','92000000-0000-4000-8000-000000000071',true);
select set_config('s.post','93000000-0000-4000-8000-000000000071',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('s.a')::uuid,current_setting('s.g')::uuid,'guard'),
(current_setting('s.b')::uuid,'00000000-0000-4000-8000-000000000074','guard'),
(current_setting('s.a')::uuid,'00000000-0000-4000-8000-000000000075','supervisor'),
(current_setting('s.a')::uuid,current_setting('s.g2')::uuid,'guard');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000071',current_setting('s.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000072',current_setting('s.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('s.site')::uuid,current_setting('s.a')::uuid,'91000000-0000-4000-8000-000000000071','Site A'),
('92000000-0000-4000-8000-000000000072',current_setting('s.b')::uuid,'91000000-0000-4000-8000-000000000072','Site B'),
('92000000-0000-4000-8000-000000000073',current_setting('s.a')::uuid,'91000000-0000-4000-8000-000000000071','Site A2');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('s.post')::uuid,current_setting('s.a')::uuid,current_setting('s.site')::uuid,'Gate A'),
('93000000-0000-4000-8000-000000000072',current_setting('s.b')::uuid,'92000000-0000-4000-8000-000000000072','Gate B'),
('93000000-0000-4000-8000-000000000073',current_setting('s.a')::uuid,'92000000-0000-4000-8000-000000000073','Gate A2');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('s.a')::uuid,current_setting('s.site')::uuid,current_setting('s.g')::uuid),
(current_setting('s.a')::uuid,current_setting('s.site')::uuid,current_setting('s.g2')::uuid),
(current_setting('s.a')::uuid,'92000000-0000-4000-8000-000000000073',current_setting('s.g2')::uuid),
(current_setting('s.b')::uuid,'92000000-0000-4000-8000-000000000072','00000000-0000-4000-8000-000000000074');
-- Check DST conversions as migration owner using the same helper the RPC uses.
do $$
begin
 if sv_private.shift_instant('2026-12-20 22:00','America/Tijuana')<>'2026-12-21 06:00+00'::timestamptz then raise exception 'Timezone conversion failed';end if;
 begin perform sv_private.shift_instant('2026-03-08 02:30','America/Tijuana');raise exception 'Skipped timestamp accepted';exception when invalid_parameter_value then null;end;
 begin perform sv_private.shift_instant('2026-11-01 01:30','America/Tijuana');raise exception 'Ambiguous timestamp accepted';exception when invalid_parameter_value then null;end;
 if sv_private.attendance_distance_m(0,0,0,0)<>0 or sv_private.attendance_distance_m(0,0,0,1) not between 111000 and 112000 then raise exception 'Distance calculation failed';end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000071',true);
do $$
declare a uuid:=current_setting('s.a')::uuid;b uuid:=current_setting('s.b')::uuid;g uuid:=current_setting('s.g')::uuid;g2 uuid:=current_setting('s.g2')::uuid;site uuid:=current_setting('s.site')::uuid;p uuid:=current_setting('s.post')::uuid;
 t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC'); d date:=(clock_timestamp() at time zone 'America/Tijuana')::date+2;
 v uuid;
begin
 perform public.upsert_personnel_profile(a,g,'G-71','Guard A');perform public.upsert_personnel_profile(a,g2,'G-72','Guard A2');
 perform public.set_personnel_post(a,g,p,true);perform public.set_personnel_post(a,g2,p,true);
 perform public.set_personnel_post(a,g2,'93000000-0000-4000-8000-000000000073',true);
 perform public.set_attendance_location(a,site,32.5,-117.0,100);
 begin perform public.set_attendance_location(a,site,91,-117,100);raise exception 'Bad latitude accepted';exception when invalid_parameter_value then null;end;
 begin perform public.set_attendance_location(a,'92000000-0000-4000-8000-000000000072',32.5,-117,100);raise exception 'Cross tenant rule';exception when invalid_parameter_value then null;end;
 begin perform public.schedule_work_shift(a,g,'93000000-0000-4000-8000-000000000072',t,t+interval '1 hour','UTC',10);raise exception 'Cross tenant assignment';exception when invalid_parameter_value then null;end;
 begin perform public.schedule_work_shift(a,g,p,t,t+interval '25 hour','UTC',10);raise exception 'Long shift accepted';exception when invalid_parameter_value then null;end;
 v:=public.schedule_work_shift(a,g,p,t-interval '20 minute',t+interval '30 minute','UTC',10);perform set_config('s.first',v::text,true);
 begin perform public.schedule_work_shift(a,g,p,t,t+interval '1 hour','UTC',10);raise exception 'Overlap accepted';exception when exclusion_violation then null;end;
 v:=public.schedule_work_shift(a,g,p,t+interval '30 minute',t+interval '3 hour','UTC',10);perform set_config('s.next',v::text,true);
 v:=public.schedule_work_shift(a,g,p,d+time '22:00',(d+1)+time '06:00','America/Tijuana',10);perform set_config('s.night',v::text,true);
 if (select extract(epoch from ends_at-starts_at)/3600 from public.list_work_shifts(a,d+1,d+1,false) where shift_id=v) is distinct from 8::numeric then raise exception 'Overnight query failed';end if;
 perform public.cancel_work_shift(a,v);
 if (select shift_status from public.list_work_shifts(a,d,d+1,false) where shift_id=v) is distinct from 'cancelled' then raise exception 'Cancellation failed';end if;
 v:=public.schedule_work_shift(a,g2,'93000000-0000-4000-8000-000000000073',t-interval '5 minute',t+interval '3 hour','UTC',10);perform set_config('s.other',v::text,true);
 -- Changing rule after scheduling must not alter existing shift evidence.
 perform public.set_attendance_location(a,site,0,0,25);
 if (select radius_m from public.list_attendance_locations(a) where site_id=site)<>25 then raise exception 'Location rule update';end if;
 begin perform public.list_work_shifts(b,current_date-1,current_date+1,false);raise exception 'Cross tenant history';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub',current_setting('s.g'),true);
do $$
declare a uuid:=current_setting('s.a')::uuid;s uuid:=current_setting('s.first')::uuid;n uuid:=current_setting('s.next')::uuid;r record;rr record;
begin
 if (select count(*) from public.list_work_shifts(a,current_date-1,current_date+1,true) where shift_status<>'cancelled')<>2 then raise exception 'Own scope failed';end if;
 begin perform public.list_work_shifts(a,current_date-1,current_date+1,false);raise exception 'Guard broad access';exception when insufficient_privilege then null;end;
 begin perform public.list_attendance_locations(a);raise exception 'Guard reference coordinates';exception when insufficient_privilege then null;end;
 begin perform public.submit_attendance(a,s,'out','94000000-0000-4000-8000-000000000071');raise exception 'Checkout without entry';exception when invalid_parameter_value then null;end;
 begin perform public.submit_attendance(a,current_setting('s.other')::uuid,'in','94000000-0000-4000-8000-000000000071');raise exception 'Other guard mark';exception when invalid_parameter_value then null;end;
 begin perform public.submit_attendance(a,s,'in','94000000-0000-4000-8000-000000000071',32.5,null,10);raise exception 'Partial sample';exception when invalid_parameter_value then null;end;
 select * into r from public.submit_attendance(a,s,'in','94000000-0000-4000-8000-000000000071',32.5,-117,10);
 if r.location_status<>'inside' or r.distance_m<>0 or r.accuracy_m<>10 then raise exception 'Inside evidence or snapshot failed';end if;
 select * into rr from public.submit_attendance(a,s,'in','94000000-0000-4000-8000-000000000071',0,0,10);
 if rr.event_id<>r.event_id or rr.recorded_at<>r.recorded_at or rr.location_status<>'inside' then raise exception 'Receipt replay changed';end if;
 select * into rr from public.submit_attendance(a,s,'in','94000000-0000-4000-8000-000000000072');
 if rr.event_id<>r.event_id then raise exception 'Duplicate second request';end if;
 begin perform public.submit_attendance(a,n,'in','94000000-0000-4000-8000-000000000073');raise exception 'Concurrent open shift allowed';exception when invalid_parameter_value then null;end;
 begin perform public.submit_attendance(a,s,'out','94000000-0000-4000-8000-000000000071');raise exception 'Reused request ID';exception when invalid_parameter_value then null;end;
 select * into rr from public.submit_attendance(a,s,'out','94000000-0000-4000-8000-000000000074',32.51,-117,10);
 if rr.location_status<>'outside' then raise exception 'Outside evidence failed';end if;
 select * into r from public.list_work_shifts(a,current_date-1,current_date+1,true) where shift_id=s;
 if r.shift_status<>'completed' or r.entry_status<>'late' or r.late_minutes<20 or r.worked_minutes is null then raise exception 'Attendance metrics failed';end if;
 select * into rr from public.submit_attendance(a,n,'in','94000000-0000-4000-8000-000000000075',32.5,-117,150);
 if rr.location_status<>'uncertain' then raise exception 'Poor accuracy allowed';end if;
 select * into rr from public.submit_attendance(a,n,'out','94000000-0000-4000-8000-000000000076');
 if rr.location_status<>'missing' then raise exception 'Missing evidence failed';end if;
 begin perform 1 from sv_private.attendance_events;raise exception 'Raw attendance table accessible';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub',current_setting('s.g2'),true);
do $$
declare r record;
begin
 select * into r from public.submit_attendance(current_setting('s.a')::uuid,current_setting('s.other')::uuid,'in','94000000-0000-4000-8000-000000000077');
 if r.location_status<>'not_configured' or r.distance_m is not null then raise exception 'Unconfigured location';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000075',true);
do $$
begin
 if exists(select 1 from public.list_work_shifts(current_setting('s.a')::uuid,current_date-1,current_date+1,false)) then raise exception 'Unassigned supervisor access';end if;
end $$;
reset role;
insert into public.site_assignments(organization_id,site_id,user_id) values(current_setting('s.a')::uuid,current_setting('s.site')::uuid,'00000000-0000-4000-8000-000000000075');
set local role authenticated;
do $$
begin
 if (select count(*) from public.list_work_shifts(current_setting('s.a')::uuid,current_date-1,current_date+1,false) where shift_status<>'cancelled')<>2 then raise exception 'Supervisor scope failed';end if;
 begin perform public.cancel_work_shift(current_setting('s.a')::uuid,current_setting('s.first')::uuid);raise exception 'Supervisor cancel';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000071',true);
do $$
declare a uuid:=current_setting('s.a')::uuid;g2 uuid:=current_setting('s.g2')::uuid;
begin
 begin perform public.cancel_work_shift(a,current_setting('s.first')::uuid);raise exception 'Cancel with marks';exception when invalid_parameter_value then null;end;
 perform public.update_organization_member(a,g2,'guard','suspended');
end $$;
select set_config('request.jwt.claim.sub',current_setting('s.g2'),true);
do $$
begin
 begin perform public.submit_attendance(current_setting('s.a')::uuid,current_setting('s.other')::uuid,'out','94000000-0000-4000-8000-000000000078');raise exception 'Suspended mark';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000071',true);
select public.update_organization_member(current_setting('s.a')::uuid,current_setting('s.g2')::uuid,'guard','active');
delete from public.site_assignments where organization_id=current_setting('s.a')::uuid and site_id='92000000-0000-4000-8000-000000000073' and user_id=current_setting('s.g2')::uuid;
select set_config('request.jwt.claim.sub',current_setting('s.g2'),true);
do $$
declare r record;
begin
 select * into r from public.submit_attendance(current_setting('s.a')::uuid,current_setting('s.other')::uuid,'out','94000000-0000-4000-8000-000000000079');
 if r.location_status<>'not_configured' then raise exception 'Cannot close own open shift after assignment withdrawal';end if;
end $$;
reset role;
-- Seed a historic no-show without waiting; application cannot backdate events.
insert into sv_private.work_shifts(organization_id,site_id,post_id,user_id,starts_at,ends_at,time_zone,grace_minutes,created_by)
values(current_setting('s.a')::uuid,current_setting('s.site')::uuid,current_setting('s.post')::uuid,current_setting('s.g')::uuid,now()-interval '30 hours',now()-interval '25 hours','UTC',10,'00000000-0000-4000-8000-000000000071');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000071',true);
do $$
begin
 if not exists(select 1 from public.list_work_shifts(current_setting('s.a')::uuid,current_date-3,current_date,false) where shift_status='absent') then raise exception 'Absent shift not derived';end if;
end $$;
reset role;
do $$
begin
 if (select count(*) from sv_private.attendance_events)<>6 then raise exception 'Duplicate/unexpected marks';end if;
 if exists(select 1 from sv_private.audit_events where entity_type in ('work_shifts','attendance_events','attendance_site_locations') and (details ? 'latitude' or details ? 'longitude' or details ? 'distance_m' or details ? 'accuracy_m' or details ? 'site_latitude' or details ? 'site_longitude')) then raise exception 'GPS leaked to audit';end if;
 if not exists(select 1 from sv_private.audit_events where entity_type='attendance_events') then raise exception 'Attendance audit missing';end if;
end $$;
set local role anon;
do $$
begin
 begin perform public.list_work_shifts(current_setting('s.a')::uuid,current_date-1,current_date+1,true);raise exception 'Anonymous history';exception when insufficient_privilege then null;end;
end $$;
reset role;
rollback;
select 'F02.03 scheduling, scopes, DST, attendance, receipt and GPS evidence passed' as result;
