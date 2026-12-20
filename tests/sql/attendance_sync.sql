\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000081','sync-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000082','sync-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000083','sync-guard-a@example.test',now()),
('00000000-0000-4000-8000-000000000084','sync-guard-b@example.test',now()),
('00000000-0000-4000-8000-000000000085','sync-supervisor@example.test',now());
set local role service_role;
select set_config('sync.a',public.provision_organization('90000000-0000-4000-8000-000000000081','Sync A','00000000-0000-4000-8000-000000000081')::text,true);
select set_config('sync.b',public.provision_organization('90000000-0000-4000-8000-000000000082','Sync B','00000000-0000-4000-8000-000000000082')::text,true);
reset role;
select set_config('sync.g','00000000-0000-4000-8000-000000000083',true);
select set_config('sync.site','92000000-0000-4000-8000-000000000081',true);
select set_config('sync.post','93000000-0000-4000-8000-000000000081',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('sync.a')::uuid,current_setting('sync.g')::uuid,'guard'),
(current_setting('sync.b')::uuid,'00000000-0000-4000-8000-000000000084','guard'),
(current_setting('sync.a')::uuid,'00000000-0000-4000-8000-000000000085','supervisor');
insert into public.clients(id,organization_id,name) values ('91000000-0000-4000-8000-000000000081',current_setting('sync.a')::uuid,'Client A');
insert into public.sites(id,organization_id,client_id,name) values(current_setting('sync.site')::uuid,current_setting('sync.a')::uuid,'91000000-0000-4000-8000-000000000081','Site A');
insert into public.posts(id,organization_id,site_id,name) values(current_setting('sync.post')::uuid,current_setting('sync.a')::uuid,current_setting('sync.site')::uuid,'Gate A');
insert into public.site_assignments(organization_id,site_id,user_id) values(current_setting('sync.a')::uuid,current_setting('sync.site')::uuid,current_setting('sync.g')::uuid);
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000081',true);
do $$
declare a uuid:=current_setting('sync.a')::uuid;g uuid:=current_setting('sync.g')::uuid;p uuid:=current_setting('sync.post')::uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');
begin
 perform public.upsert_personnel_profile(a,g,'G-81','Guard A');perform public.set_personnel_post(a,g,p,true);
 perform public.set_attendance_location(a,current_setting('sync.site')::uuid,32.5,-117,100);
 perform set_config('sync.first',public.schedule_work_shift(a,g,p,t-interval '20 minutes',t+interval '10 minutes','UTC',10)::text,true);
 perform set_config('sync.second',public.schedule_work_shift(a,g,p,t+interval '10 minutes',t+interval '2 hours','UTC',10)::text,true);
 perform set_config('sync.cancel',public.schedule_work_shift(a,g,p,t+interval '2 hours',t+interval '3 hours','UTC',10)::text,true);
 perform public.cancel_work_shift(a,current_setting('sync.cancel')::uuid);
end $$;
select set_config('sync.capture',(date_trunc('milliseconds',clock_timestamp())-interval '10 minutes')::text,true);
select set_config('sync.out',(date_trunc('milliseconds',clock_timestamp())-interval '5 minutes')::text,true);
select set_config('request.jwt.claim.sub',current_setting('sync.g'),true);
do $$
declare a uuid:=current_setting('sync.a')::uuid;sh uuid:=current_setting('sync.first')::uuid;c timestamptz:=current_setting('sync.capture')::timestamptz;r record;rr record;
begin
 select * into r from public.submit_attendance_operation(a,sh,'in','94000000-0000-4000-8000-000000000081',c,false);
 if r.status<>'pending_review' or r.event_id is not null or r.captured_at<>c or r.received_at<=c or r.user_id<>auth.uid() then raise exception 'Offline evidence not staged';end if;
 select * into rr from public.submit_attendance_operation(a,sh,'in','94000000-0000-4000-8000-000000000081',c,false);
 if rr.received_at<>r.received_at or rr.status<>r.status then raise exception 'Replay changed receipt';end if;
 begin perform public.submit_attendance_operation(a,sh,'in','94000000-0000-4000-8000-000000000081',c+interval '1 second',false);raise exception 'Altered payload accepted';exception when invalid_parameter_value then null;end;
 begin perform public.submit_attendance_operation(a,sh,'out','94000000-0000-4000-8000-000000000081',c,false);raise exception 'Reused operation ID';exception when invalid_parameter_value then null;end;
 begin perform public.submit_attendance_operation(a,sh,'in','94000000-0000-4000-8000-000000000082',c,false,32.5,-117,10);raise exception 'Offline GPS accepted';exception when invalid_parameter_value then null;end;
 select * into rr from public.submit_attendance_operation(a,sh,'out','94000000-0000-4000-8000-000000000082',current_setting('sync.out')::timestamptz,false);
 if rr.status<>'pending_review' then raise exception 'Provisional exit lost';end if;
 select * into rr from public.submit_attendance_operation(a,sh,'in','94000000-0000-4000-8000-000000000088',c,false);
 if rr.status<>'conflict' or rr.reason<>'already_pending' then raise exception 'Duplicate provisional evidence not surfaced';end if;
 if (select check_in_at from public.list_work_shifts(a,current_date-1,current_date+1,true) where shift_id=sh) is not null then raise exception 'Offline evidence became official';end if;
 begin perform public.submit_attendance_operation(current_setting('sync.b')::uuid,sh,'in','94000000-0000-4000-8000-000000000083',c,false);raise exception 'Cross tenant submission';exception when insufficient_privilege then null;end;
 begin perform public.list_attendance_operations(a,false);raise exception 'Broad guard access';exception when insufficient_privilege then null;end;
 begin perform public.submit_attendance(a,sh,'in','94000000-0000-4000-8000-000000000083');raise exception 'Old write path available';exception when insufficient_privilege then null;end;
 begin perform 1 from sv_private.attendance_operations;raise exception 'Direct read';exception when insufficient_privilege then null;end;
 perform set_config('sync.inop',(select operation_id::text from public.list_attendance_operations(a,true) where request_id='94000000-0000-4000-8000-000000000081'),true);
 perform set_config('sync.outop',(select operation_id::text from public.list_attendance_operations(a,true) where request_id='94000000-0000-4000-8000-000000000082'),true);
 begin perform public.review_attendance_operation(a,current_setting('sync.inop')::uuid,true);raise exception 'Guard approval';exception when insufficient_privilege then null;end;
 select * into rr from public.submit_attendance_operation(a,current_setting('sync.cancel')::uuid,'in','94000000-0000-4000-8000-000000000083',c,false);
 if rr.status<>'conflict' or rr.reason<>'cancelled' then raise exception 'Cancelled conflict not persisted';end if;
 select * into rr from public.submit_attendance_operation(a,current_setting('sync.second')::uuid,'in','94000000-0000-4000-8000-000000000084',clock_timestamp()+interval '2 hours',false);
 if rr.status<>'conflict' or rr.reason<>'clock' then raise exception 'Future clock not flagged';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000085',true);
do $$
begin
 if exists(select 1 from public.list_attendance_operations(current_setting('sync.a')::uuid,false)) then raise exception 'Unassigned supervisor sees receipts';end if;
end $$;
reset role;
insert into public.site_assignments(organization_id,site_id,user_id) values(current_setting('sync.a')::uuid,current_setting('sync.site')::uuid,'00000000-0000-4000-8000-000000000085');
set local role authenticated;
do $$
begin
 if (select count(*) from public.list_attendance_operations(current_setting('sync.a')::uuid,false))<>5 then raise exception 'Supervisor scope failed';end if;
 begin perform public.review_attendance_operation(current_setting('sync.a')::uuid,current_setting('sync.inop')::uuid,true);raise exception 'Supervisor approval';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000081',true);
do $$
declare a uuid:=current_setting('sync.a')::uuid;sh uuid:=current_setting('sync.first')::uuid;op1 uuid:=current_setting('sync.inop')::uuid;op2 uuid:=current_setting('sync.outop')::uuid;r record;
begin
 if public.review_attendance_operation(a,op2,true)<>'conflict' then raise exception 'Exit approved without entry';end if;
 if (select reason from public.list_attendance_operations(a,false) where operation_id=op2)<>'entry_required' then raise exception 'Wrong conflict reason';end if;
 if public.review_attendance_operation(a,op1,true)<>'confirmed' or public.review_attendance_operation(a,op1,true)<>'confirmed' then raise exception 'Entry review not idempotent';end if;
 if public.review_attendance_operation(a,op2,true)<>'confirmed' then raise exception 'Exit conflict not resolved';end if;
 select * into r from public.list_work_shifts(a,current_date-1,current_date+1,false) where shift_id=sh;
 if r.shift_status<>'completed' or r.in_source<>'offline_reviewed' or r.out_source<>'offline_reviewed' or r.check_in_at<>current_setting('sync.capture')::timestamptz or r.in_received_at<=r.check_in_at or r.in_location<>'missing' then raise exception 'Reviewed attendance provenance failed';end if;
 if public.review_attendance_operation(a,(select operation_id from public.list_attendance_operations(a,false) where reason='cancelled'),true)<>'conflict' then raise exception 'Cancelled approval';end if;
 if public.review_attendance_operation(a,(select operation_id from public.list_attendance_operations(a,false) where reason='clock'),false)<>'rejected' then raise exception 'Rejection failed';end if;
end $$;
select set_config('request.jwt.claim.sub',current_setting('sync.g'),true);
do $$
declare a uuid:=current_setting('sync.a')::uuid;sh uuid:=current_setting('sync.second')::uuid;c timestamptz:=date_trunc('milliseconds',clock_timestamp());r record;rr record;
begin
 select * into r from public.submit_attendance_operation(a,sh,'in','94000000-0000-4000-8000-000000000085',c,true,32.5,-117,10);
 if r.status<>'confirmed' or r.event_id is null then raise exception 'Live operation not confirmed';end if;
 select * into rr from public.submit_attendance_operation(a,sh,'in','94000000-0000-4000-8000-000000000085',c,false);
 if rr.event_id<>r.event_id or rr.received_at<>r.received_at then raise exception 'Lost live receipt failed';end if;
 select * into rr from public.submit_attendance_operation(a,sh,'in','94000000-0000-4000-8000-000000000086',c,true,0,0,10);
 if rr.status<>'conflict' or rr.reason<>'already_marked' then raise exception 'Duplicate not surfaced';end if;
 select * into rr from public.submit_attendance_operation(a,sh,'out','94000000-0000-4000-8000-000000000087',date_trunc('milliseconds',clock_timestamp()),true);
 if rr.status<>'confirmed' then raise exception 'Live checkout failed';end if;
 select * into rr from public.submit_attendance_operation(a,current_setting('sync.first')::uuid,'in','94000000-0000-4000-8000-000000000081',current_setting('sync.capture')::timestamptz,false);
 if rr.status<>'confirmed' or rr.reason<>'reviewed' then raise exception 'Approved receipt replay failed';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000082',true);
do $$
begin
 if exists(select 1 from public.list_attendance_operations(current_setting('sync.b')::uuid,false)) then raise exception 'Cross tenant receipts';end if;
 begin perform public.review_attendance_operation(current_setting('sync.b')::uuid,current_setting('sync.inop')::uuid,true);raise exception 'Cross tenant review';exception when invalid_parameter_value then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000081',true);
select public.update_organization_member(current_setting('sync.a')::uuid,current_setting('sync.g')::uuid,'guard','suspended');
select set_config('request.jwt.claim.sub',current_setting('sync.g'),true);
do $$
begin
 begin perform public.submit_attendance_operation(current_setting('sync.a')::uuid,current_setting('sync.first')::uuid,'in','94000000-0000-4000-8000-000000000081',current_setting('sync.capture')::timestamptz,false);raise exception 'Suspended replay';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$
begin
 if (select count(*) from sv_private.attendance_events)<>4 or (select count(*) from sv_private.attendance_operations)<>8 then raise exception 'Duplicates or missing operations';end if;
 if (select count(*) from sv_private.attendance_events where source='offline_reviewed')<>2 then raise exception 'Offline provenance not saved';end if;
 if not exists(select 1 from sv_private.audit_events where entity_type='attendance_operations' and details->>'status'='confirmed') then raise exception 'Missing review audit';end if;
 if exists(select 1 from sv_private.audit_events where entity_type='attendance_operations' and (details ? 'latitude' or details ? 'longitude' or details ? 'captured_at')) then raise exception 'Private evidence leaked to audit';end if;
end $$;
set local role anon;
do $$begin begin perform public.list_attendance_operations(current_setting('sync.a')::uuid,true);raise exception 'Anonymous access';exception when insufficient_privilege then null;end;end $$;
reset role;
rollback;
select 'F02.04 attendance sync, review, conflicts and idempotency passed' as result;
