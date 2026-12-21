\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000991','vlink-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000992','vlink-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000993','vlink-guard@example.test',now()),
('00000000-0000-4000-8000-000000000994','vlink-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000995','vlink-supervisor@example.test',now());
set local role service_role;
select set_config('visitors.a',public.provision_organization('90000000-0000-4000-8000-000000000991','Patrol A','00000000-0000-4000-8000-000000000991')::text,true);
select set_config('visitors.b',public.provision_organization('90000000-0000-4000-8000-000000000992','Patrol B','00000000-0000-4000-8000-000000000992')::text,true);
reset role;
select set_config('visitors.site','92000000-0000-4000-8000-000000000991',true);
select set_config('visitors.other_site','92000000-0000-4000-8000-000000000992',true);
select set_config('visitors.bsite','92000000-0000-4000-8000-000000000993',true);
select set_config('visitors.post','93000000-0000-4000-8000-000000000991',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000000993','guard'),
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000000994','guard'),
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000000995','supervisor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000991',current_setting('visitors.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000992',current_setting('visitors.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('visitors.site')::uuid,current_setting('visitors.a')::uuid,'91000000-0000-4000-8000-000000000991','Site A1'),
(current_setting('visitors.other_site')::uuid,current_setting('visitors.a')::uuid,'91000000-0000-4000-8000-000000000991','Site A2'),
(current_setting('visitors.bsite')::uuid,current_setting('visitors.b')::uuid,'91000000-0000-4000-8000-000000000992','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('visitors.post')::uuid,current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000000992',current_setting('visitors.a')::uuid,current_setting('visitors.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000000993',current_setting('visitors.b')::uuid,current_setting('visitors.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000000995'),
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000000993'),
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000000994');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
reset role;
insert into public.posts(id,organization_id,site_id,name) values('93000000-0000-4000-8000-000000000994',current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'Other entrance');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
do $$
declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;p uuid:=current_setting('visitors.post')::uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');k uuid:=gen_random_uuid();i uuid;j uuid;o uuid;c uuid;n uuid;rec jsonb;actor uuid:='00000000-0000-4000-8000-000000000993';
begin
 perform public.upsert_personnel_profile(a,actor,'VEH-93','Guard fictitious');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('vi.shift',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);
 actor:='00000000-0000-4000-8000-000000000994';perform public.upsert_personnel_profile(a,actor,'VEH-94','Other guard');perform public.set_personnel_post(a,actor,'93000000-0000-4000-8000-000000000994',true);
 perform set_config('vi.other_shift',public.schedule_work_shift(a,actor,'93000000-0000-4000-8000-000000000994',t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);

 actor:='00000000-0000-4000-8000-000000000995';perform public.upsert_personnel_profile(a,actor,'VEH-95','Supervisor synthetic');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('vi.relief',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);
 update public.organization_modules set enabled=true where organization_id=a and module_key='vehicles';
 i:=public.register_vehicle(a,si,gen_random_uuid(),'VEH-1','ABC-123','MX','BC','car','employee');
 j:=public.register_vehicle(a,si,gen_random_uuid(),'VEH-2','XYZ-456','MX','BC','truck','supplier');
 o:=public.register_vehicle(a,current_setting('visitors.other_site')::uuid,gen_random_uuid(),'VEH-3','OTH-1','MX','BC','van','company');
 c:=public.register_vehicle(a,si,gen_random_uuid(),'VEH-4','RET-1','MX','BC','car','employee');
 perform public.retire_vehicle(a,si,c);
 perform set_config('vh.car',i::text,true);perform set_config('vh.truck',j::text,true);
end $$;

do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;p uuid:=current_setting('visitors.post')::uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');r uuid;
begin
 perform public.register_vehicle(a,si,gen_random_uuid(),'LINK-1','LNK-1','MX','BC','car','visitor');
 perform public.register_vehicle(a,si,gen_random_uuid(),'LINK-2','LNK-2','MX','BC','car','visitor');
 perform public.register_vehicle(a,si,gen_random_uuid(),'LINK-3','LNK-3','MX','BC','car','visitor');
 update public.organization_modules set enabled=true where organization_id=a and module_key='preregistration';
 r:=public.create_visitor_preregistration(a,si,p,gen_random_uuid(),'Scheduled synthetic','meeting',t-interval '5 minutes',t+interval '1 hour','UTC');
 perform set_config('vh.inv',public.issue_visitor_invitation(a,si,r,gen_random_uuid())->>'reference',true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000993',true);
select public.submit_attendance_operation(current_setting('visitors.a')::uuid,current_setting('vi.shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000994',true);
select public.submit_attendance_operation(current_setting('visitors.a')::uuid,current_setting('vi.other_shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000995',true);
select public.submit_attendance_operation(current_setting('visitors.a')::uuid,current_setting('vi.relief')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000993',true);
select set_config('vh.visit',public.confirm_visitor_arrival(current_setting('visitors.a')::uuid,current_setting('vi.shift')::uuid,current_setting('vh.inv')::uuid,gen_random_uuid(),true)::text,true);
select set_config('vh.manual',public.register_visitor_entry(current_setting('visitors.a')::uuid,current_setting('vi.shift')::uuid,gen_random_uuid(),'Manual synthetic','meeting')::text,true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000994',true);
select set_config('vh.other_visit',public.register_visitor_entry(current_setting('visitors.a')::uuid,current_setting('vi.other_shift')::uuid,gen_random_uuid(),'Other post synthetic','meeting')::text,true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000993',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('vi.shift')::uuid;v uuid:=current_setting('vh.visit')::uuid;k uuid:=gen_random_uuid();m uuid;
begin
 if public.validate_vehicle_access(a,s,'LNK1','MX','BC',null)->>'status' is distinct from 'visitor_required' then raise exception 'Missing visitor rule';end if;
 if public.validate_vehicle_access(a,s,'LNK1','MX','BC',current_setting('vh.other_visit')::uuid)->>'status' is distinct from 'unavailable' then raise exception 'Cross post visit disclosed';end if;
 if public.validate_vehicle_access(a,s,'OTH1','MX','BC',v)->>'status' is distinct from 'unavailable' then raise exception 'Foreign vehicle disclosed';end if;
 if public.validate_vehicle_access(a,s,'LNK1','MX','BC',v)->>'status' is distinct from 'eligible' then raise exception 'Valid visitor not eligible';end if;
 begin perform public.register_vehicle_entry(a,s,k,'LNK1','MX','BC',true);raise exception 'Legacy bypass accepted';exception when invalid_parameter_value then null;end;
 begin perform public.register_vehicle_entry_linked(a,s,k,'LNK1','MX','BC',true,current_setting('vh.other_visit')::uuid);raise exception 'Cross post link accepted';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.register_vehicle_entry_linked(a,s,k,'LNK1','MX','BC',true,gen_random_uuid());raise exception 'Forged visitor accepted';exception when object_not_in_prerequisite_state then null;end;
 m:=public.register_vehicle_entry_linked(a,s,k,'LNK1','MX','BC',true,v);
 if m is null or public.register_vehicle_entry_linked(a,s,k,'LNK1','MX','BC',true,v) is distinct from m then raise exception 'Link replay failed';end if;
 begin perform public.register_vehicle_entry_linked(a,s,k,'LNK1','MX','BC',true,current_setting('vh.manual')::uuid);raise exception 'Changed link accepted';exception when invalid_parameter_value then null;end;
 if not exists(select 1 from public.list_shift_vehicle_links(a,s,0) where movement_id=m and visitor_visit_id=v and access_validation='visitor_confirmed') then raise exception 'Missing link';end if;
 if public.validate_vehicle_access(a,s,'LNK2','MX','BC',v)->>'status' is distinct from 'unavailable' then raise exception 'Duplicate visitor link preview';end if;
 begin perform public.register_vehicle_entry_linked(a,s,gen_random_uuid(),'LNK2','MX','BC',true,v);raise exception 'Duplicate visitor link accepted';exception when object_not_in_prerequisite_state then null;end;
 perform public.register_visitor_exit(a,s,v,gen_random_uuid());
 if public.validate_vehicle_access(a,s,'LNK2','MX','BC',v)->>'status' is distinct from 'unavailable' then raise exception 'Departed visitor accepted';end if;
 if public.register_vehicle_entry_linked(a,s,k,'LNK1','MX','BC',true,v) is distinct from m then raise exception 'Receipt lost after visitor exit';end if;
 perform set_config('vh.move',m::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000995',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('vi.relief')::uuid;
begin
 perform public.register_vehicle_exit(a,s,current_setting('vh.move')::uuid,gen_random_uuid(),true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000993',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('vi.shift')::uuid;v uuid:=current_setting('vh.manual')::uuid;m uuid;
begin
 if public.validate_vehicle_access(a,s,'LNK2','MX','BC',v)->>'status' is distinct from 'eligible' then raise exception 'Manual visit ineligible';end if;
 m:=public.register_vehicle_entry_linked(a,s,gen_random_uuid(),'LNK2','MX','BC',true,v);
 if m is null then raise exception 'Manual visit link absent';end if;
 perform public.register_vehicle_exit(a,s,m,gen_random_uuid(),true);
 if public.validate_vehicle_access(a,s,'LNK3','MX','BC',v)->>'status' is distinct from 'eligible' then raise exception 'Second preview unavailable';end if;
 perform public.register_visitor_exit(a,s,v,gen_random_uuid());
 begin perform public.register_vehicle_entry_linked(a,s,gen_random_uuid(),'LNK3','MX','BC',true,v);raise exception 'Stale preview accepted';exception when object_not_in_prerequisite_state then null;end;
 m:=public.register_vehicle_entry(a,s,gen_random_uuid(),'ABC123','MX','BC',true);
 if not exists(select 1 from public.list_shift_vehicle_links(a,s,0) where movement_id=m and visitor_visit_id is null and access_validation='catalog_confirmed') then raise exception 'Nonvisitor path broken';end if;
 perform public.register_vehicle_exit(a,s,m,gen_random_uuid(),true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000994',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('vi.other_shift')::uuid;
begin
 begin perform public.validate_vehicle_access(a,current_setting('vi.shift')::uuid,'LNK1','MX','BC',null);raise exception 'Other shift preview';exception when insufficient_privilege then null;end;
 if exists(select 1 from public.list_shift_vehicle_links(a,s,0)) then raise exception 'Other post leak';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
update public.organization_modules set enabled=false where organization_id=current_setting('visitors.a')::uuid and module_key='vehicles';
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000993',true);
do $$ begin
 begin perform public.validate_vehicle_access(current_setting('visitors.a')::uuid,current_setting('vi.shift')::uuid,'LNK1','MX','BC',null);raise exception 'Disabled access validation';exception when insufficient_privilege then null;end;
end $$;
set constraints all immediate;
reset role;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;m uuid:=current_setting('vh.move')::uuid;
begin
 if not exists(select 1 from sv_private.vehicle_movements x join sv_private.visitor_visits v on v.id=x.visitor_visit_id and v.organization_id=x.organization_id and v.site_id=x.site_id and v.post_id=x.post_id where x.id=m and v.preregistration_id is not null and x.exited_at is not null) then raise exception 'History link missing';end if;
 if (select count(*) from sv_private.vehicle_movements where organization_id=a)<>3 or (select count(*) from sv_private.audit_events where organization_id=a and entity_type='vehicle_movement' and action='entry')<>3 then raise exception 'Unexpected writes';end if;
 if not exists(select 1 from sv_private.audit_events where entity_id=m::text and action='entry' and details->>'visitor_visit_id'=current_setting('vh.visit') and details->>'access_validation'='visitor_confirmed') or exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='vehicle_movement' and (details-'site_id'-'post_id'-'shift_id'-'vehicle_id'-'visitor_visit_id'-'access_validation')<>'{}'::jsonb) then raise exception 'Audit contract';end if;
 begin update sv_private.vehicle_movements set visitor_visit_id=null,access_validation='catalog_confirmed' where id=m;raise exception 'Link mutable';exception when object_not_in_prerequisite_state then null;end;
 if has_function_privilege('anon','public.validate_vehicle_access(uuid,uuid,text,text,text,uuid)','EXECUTE') or has_function_privilege('service_role','public.register_vehicle_entry_linked(uuid,uuid,uuid,text,text,text,boolean,uuid)','EXECUTE') or has_function_privilege('authenticated','sv_private.register_vehicle_entry_checked(uuid,uuid,uuid,text,text,text,boolean,uuid)','EXECUTE') then raise exception 'Unexpected grants';end if;
end $$;
rollback;
select 'F12.03 vehicle access and visitor link checks passed' as result;
