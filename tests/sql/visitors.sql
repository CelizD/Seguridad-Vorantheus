\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000091','visitor-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000092','visitor-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000093','visitor-guard@example.test',now()),
('00000000-0000-4000-8000-000000000094','visitor-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000095','visitor-supervisor@example.test',now());
set local role service_role;
select set_config('visitors.a',public.provision_organization('90000000-0000-4000-8000-000000000091','Patrol A','00000000-0000-4000-8000-000000000091')::text,true);
select set_config('visitors.b',public.provision_organization('90000000-0000-4000-8000-000000000092','Patrol B','00000000-0000-4000-8000-000000000092')::text,true);
reset role;
select set_config('visitors.site','92000000-0000-4000-8000-000000000091',true);
select set_config('visitors.other_site','92000000-0000-4000-8000-000000000092',true);
select set_config('visitors.bsite','92000000-0000-4000-8000-000000000093',true);
select set_config('visitors.post','93000000-0000-4000-8000-000000000091',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000000093','guard'),
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000000094','guard'),
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000000095','supervisor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000091',current_setting('visitors.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000092',current_setting('visitors.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('visitors.site')::uuid,current_setting('visitors.a')::uuid,'91000000-0000-4000-8000-000000000091','Site A1'),
(current_setting('visitors.other_site')::uuid,current_setting('visitors.a')::uuid,'91000000-0000-4000-8000-000000000091','Site A2'),
(current_setting('visitors.bsite')::uuid,current_setting('visitors.b')::uuid,'91000000-0000-4000-8000-000000000092','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('visitors.post')::uuid,current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000000092',current_setting('visitors.a')::uuid,current_setting('visitors.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000000093',current_setting('visitors.b')::uuid,current_setting('visitors.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000000095'),
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000000093'),
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000000094');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$
declare a uuid:=current_setting('visitors.a')::uuid;g uuid:='00000000-0000-4000-8000-000000000093';post uuid:=current_setting('visitors.post')::uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');
begin
 perform public.upsert_personnel_profile(a,g,'VIS-93','Guard Fictitious');
 perform public.set_personnel_post(a,g,post,true);
 perform set_config('visitors.shift',public.schedule_work_shift(a,g,post,t-interval '30 minutes',t+interval '2 hours','UTC',5)::text,true);
 g:='00000000-0000-4000-8000-000000000094';
 perform public.upsert_personnel_profile(a,g,'VIS-94','Second Guard');perform public.set_personnel_post(a,g,post,true);
 perform set_config('visitors.second_shift',public.schedule_work_shift(a,g,post,t-interval '30 minutes',t+interval '2 hours','UTC',5)::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
do $$
declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.shift')::uuid;r uuid:=gen_random_uuid();x uuid;out_req uuid:=gen_random_uuid();exit_time timestamptz;
begin
 begin perform public.register_visitor_entry(a,s,r,'Synthetic Person','meeting');raise exception 'Unconfirmed shift';exception when object_not_in_prerequisite_state then null;end;
 perform public.submit_attendance_operation(a,s,'in',gen_random_uuid(),clock_timestamp(),true);
 x:=public.register_visitor_entry(a,s,r,'Synthetic Person','meeting');
 if public.register_visitor_entry(a,s,r,'Synthetic Person','meeting') is distinct from x then raise exception 'Entry replay';end if;
 begin perform public.register_visitor_entry(a,s,r,'Different Person','meeting');raise exception 'Changed replay';exception when invalid_parameter_value then null;end;
 begin perform public.register_visitor_entry(a,s,gen_random_uuid(),'  ','meeting');raise exception 'Blank name';exception when invalid_parameter_value then null;end;
 if (select count(*) from public.list_visitors_on_shift(a,s,0))<>1 then raise exception 'Open visitors';end if;
 begin perform public.list_site_visitors(a,current_setting('visitors.site')::uuid,'all',0);raise exception 'Guard team list';exception when insufficient_privilege then null;end;
 begin perform public.register_visitor_entry(current_setting('visitors.b')::uuid,s,gen_random_uuid(),'Synthetic','meeting');raise exception 'Cross tenant entry';exception when insufficient_privilege then null;end;
 begin perform 1 from sv_private.visitor_visits;raise exception 'Direct read';exception when insufficient_privilege then null;end;
 exit_time:=public.register_visitor_exit(a,s,x,out_req);
 if exit_time is null or public.register_visitor_exit(a,s,x,out_req) is distinct from exit_time then raise exception 'Exit replay';end if;
 begin perform public.register_visitor_exit(a,s,x,gen_random_uuid());raise exception 'Double exit';exception when object_not_in_prerequisite_state then null;end;
 if exists(select 1 from public.list_visitors_on_shift(a,s,0)) then raise exception 'Exited visit listed';end if;
 perform set_config('visitors.rollover_visit',public.register_visitor_entry(a,s,gen_random_uuid(),'Rollover Synthetic','delivery')::text,true);
 perform public.submit_attendance_operation(a,s,'out',gen_random_uuid(),clock_timestamp(),true);
 begin perform public.register_visitor_entry(a,s,gen_random_uuid(),'Late','other');raise exception 'Closed shift';exception when object_not_in_prerequisite_state then null;end;
 if public.register_visitor_exit(a,s,x,out_req) is distinct from exit_time then raise exception 'Late exit receipt';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000094',true);
do $$
declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.second_shift')::uuid;x uuid:=current_setting('visitors.rollover_visit')::uuid;
begin
 perform public.submit_attendance_operation(a,s,'in',gen_random_uuid(),clock_timestamp(),true);
 if not exists(select 1 from public.list_visitors_on_shift(a,s,0) where visit_id=x) then raise exception 'Visit unavailable at handover';end if;
 begin perform public.register_visitor_exit(a,current_setting('visitors.shift')::uuid,x,gen_random_uuid());raise exception 'Spoofed shift';exception when insufficient_privilege then null;end;
 perform public.register_visitor_exit(a,s,x,gen_random_uuid());
 if exists(select 1 from public.list_visitors_on_shift(a,s,0)) then raise exception 'Handover exit not applied';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$
declare a uuid:=current_setting('visitors.a')::uuid;
begin
 if (select count(*) from public.list_site_visitors(a,current_setting('visitors.site')::uuid,'closed',0))<>2 then raise exception 'Supervisor scope';end if;
 begin perform public.list_site_visitors(a,current_setting('visitors.other_site')::uuid,'all',0);raise exception 'Other site';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000092',true);
do $$ begin
 begin perform public.list_site_visitors(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'all',0);raise exception 'Cross company';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ begin
 if (select count(*) from sv_private.visitor_visits where organization_id=current_setting('visitors.a')::uuid)<>2 then raise exception 'Duplicate visit';end if;
 if (select count(*) from sv_private.audit_events where organization_id=current_setting('visitors.a')::uuid and entity_type='visitor_visits')<>4 or exists(select 1 from sv_private.audit_events where details::text like '%Synthetic Person%') then raise exception 'Audit privacy/replay';end if;
end $$;
rollback;
