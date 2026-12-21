\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000091','handover-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000092','handover-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000093','handover-guard@example.test',now()),
('00000000-0000-4000-8000-000000000094','handover-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000095','handover-supervisor@example.test',now());
set local role service_role;
select set_config('handover.a',public.provision_organization('90000000-0000-4000-8000-000000000091','Patrol A','00000000-0000-4000-8000-000000000091')::text,true);
select set_config('handover.b',public.provision_organization('90000000-0000-4000-8000-000000000092','Patrol B','00000000-0000-4000-8000-000000000092')::text,true);
reset role;
select set_config('handover.site','92000000-0000-4000-8000-000000000091',true);
select set_config('handover.other_site','92000000-0000-4000-8000-000000000092',true);
select set_config('handover.bsite','92000000-0000-4000-8000-000000000093',true);
select set_config('handover.post','93000000-0000-4000-8000-000000000091',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('handover.a')::uuid,'00000000-0000-4000-8000-000000000093','guard'),
(current_setting('handover.a')::uuid,'00000000-0000-4000-8000-000000000094','guard'),
(current_setting('handover.a')::uuid,'00000000-0000-4000-8000-000000000095','supervisor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000091',current_setting('handover.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000092',current_setting('handover.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('handover.site')::uuid,current_setting('handover.a')::uuid,'91000000-0000-4000-8000-000000000091','Site A1'),
(current_setting('handover.other_site')::uuid,current_setting('handover.a')::uuid,'91000000-0000-4000-8000-000000000091','Site A2'),
(current_setting('handover.bsite')::uuid,current_setting('handover.b')::uuid,'91000000-0000-4000-8000-000000000092','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('handover.post')::uuid,current_setting('handover.a')::uuid,current_setting('handover.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000000092',current_setting('handover.a')::uuid,current_setting('handover.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000000093',current_setting('handover.b')::uuid,current_setting('handover.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('handover.a')::uuid,current_setting('handover.site')::uuid,'00000000-0000-4000-8000-000000000095'),
(current_setting('handover.a')::uuid,current_setting('handover.site')::uuid,'00000000-0000-4000-8000-000000000093'),
(current_setting('handover.a')::uuid,current_setting('handover.site')::uuid,'00000000-0000-4000-8000-000000000094');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$
declare a uuid:=current_setting('handover.a')::uuid;g uuid:='00000000-0000-4000-8000-000000000093';post uuid:=current_setting('handover.post')::uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');
begin
 perform public.upsert_personnel_profile(a,g,'HND-93','Guard Fictitious');
 perform public.set_personnel_post(a,g,post,true);
 perform set_config('handover.shift',public.schedule_work_shift(a,g,post,t-interval '30 minutes',t+interval '1 hour','UTC',5)::text,true);
 g:='00000000-0000-4000-8000-000000000094';
 perform public.upsert_personnel_profile(a,g,'HND-94','Second Guard');perform public.set_personnel_post(a,g,post,true);
 perform set_config('handover.second_shift',public.schedule_work_shift(a,g,post,t-interval '10 minutes',t+interval '2 hours','UTC',5)::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
do $$
declare a uuid:=current_setting('handover.a')::uuid;s uuid:=current_setting('handover.shift')::uuid;n uuid:=current_setting('handover.second_shift')::uuid;r uuid:=gen_random_uuid();h uuid;
begin
 begin perform public.prepare_shift_handover(a,s,n,r);raise exception 'Unconfirmed outgoing';exception when object_not_in_prerequisite_state then null;end;
 perform public.submit_attendance_operation(a,s,'in',gen_random_uuid(),clock_timestamp(),true);
 if not exists(select 1 from public.list_handover_candidates(a,s) where shift_id=n) then raise exception 'Eligible incoming missing';end if;
 perform public.append_logbook_entry(a,s,gen_random_uuid(),'routine','Synthetic log');
 perform public.register_visitor_entry(a,s,gen_random_uuid(),'Synthetic Visitor','other');
 perform public.report_incident(a,s,gen_random_uuid(),'access','medium','Synthetic incident','Synthetic details');
 h:=public.prepare_shift_handover(a,s,n,r);
 if public.prepare_shift_handover(a,s,n,r) is distinct from h then raise exception 'Preparation replay';end if;
 if exists(select 1 from public.list_handover_candidates(a,s)) then raise exception 'Already paired candidate';end if;
 begin perform public.prepare_shift_handover(a,s,n,gen_random_uuid());raise exception 'Duplicate handover';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.acknowledge_shift_handover(a,s,h,gen_random_uuid());raise exception 'Outgoing acknowledges own handover';exception when insufficient_privilege then null;end;
 if not exists(select 1 from public.list_shift_handovers(a,null,true,0) where handover_id=h and logbook_count=1 and open_visitor_count=1 and open_incident_count=1 and received_at is null) then raise exception 'Snapshot';end if;
 perform set_config('handover.id',h::text,true);
 perform public.submit_attendance_operation(a,s,'out',gen_random_uuid(),clock_timestamp(),true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000094',true);
do $$
declare a uuid:=current_setting('handover.a')::uuid;n uuid:=current_setting('handover.second_shift')::uuid;h uuid:=current_setting('handover.id')::uuid;r uuid:=gen_random_uuid();v timestamptz;
begin
 begin perform public.acknowledge_shift_handover(a,n,h,r);raise exception 'Unconfirmed incoming';exception when object_not_in_prerequisite_state then null;end;
 perform public.submit_attendance_operation(a,n,'in',gen_random_uuid(),clock_timestamp(),true);
 v:=public.acknowledge_shift_handover(a,n,h,r);
 if v is null or public.acknowledge_shift_handover(a,n,h,r) is distinct from v then raise exception 'Receipt replay';end if;
 begin perform public.acknowledge_shift_handover(a,n,h,gen_random_uuid());raise exception 'Duplicate receipt';exception when object_not_in_prerequisite_state then null;end;
 if not exists(select 1 from public.list_shift_handovers(a,null,true,0) where handover_id=h and received_at=v) then raise exception 'Incoming receipt list';end if;
 begin perform 1 from sv_private.shift_handovers;raise exception 'Direct read';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$ begin
 if (select count(*) from public.list_shift_handovers(current_setting('handover.a')::uuid,current_setting('handover.site')::uuid,false,0))<>1 then raise exception 'Supervisor scope';end if;
 begin perform public.list_shift_handovers(current_setting('handover.a')::uuid,current_setting('handover.other_site')::uuid,false,0);raise exception 'Other site';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000092',true);
do $$ begin
 begin perform public.list_shift_handovers(current_setting('handover.a')::uuid,current_setting('handover.site')::uuid,false,0);raise exception 'Foreign tenant';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ begin
 if (select count(*) from sv_private.shift_handovers where organization_id=current_setting('handover.a')::uuid and received_at is not null)<>1 then raise exception 'Final receipt';end if;
end $$;
rollback;
