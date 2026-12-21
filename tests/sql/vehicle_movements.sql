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
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('vi.shift')::uuid;
begin
 begin perform public.register_vehicle_entry(a,s,gen_random_uuid(),'ABC123','MX','BC',true);raise exception 'Unconfirmed shift';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.list_shift_vehicle_presence(a,s,0);raise exception 'Unconfirmed list';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000893',true);
select public.submit_attendance_operation(current_setting('visitors.a')::uuid,current_setting('vi.shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000894',true);
select public.submit_attendance_operation(current_setting('visitors.a')::uuid,current_setting('vi.other_shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000895',true);
select public.submit_attendance_operation(current_setting('visitors.a')::uuid,current_setting('vi.relief')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000893',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('vi.shift')::uuid;k uuid:=gen_random_uuid();m uuid;x uuid;
begin
 begin perform public.register_vehicle_entry(a,s,k,'ABC123','MX','BC',false);raise exception 'Missing confirmation';exception when invalid_parameter_value then null;end;
 begin perform public.register_vehicle_entry(a,s,k,'OTH1','MX','BC',true);raise exception 'Foreign site vehicle';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.register_vehicle_entry(a,s,k,'RET1','MX','BC',true);raise exception 'Retired vehicle';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.register_vehicle_entry(a,s,k,'UNKNOWN','MX','BC',true);raise exception 'Unknown vehicle';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.register_vehicle_entry(a,current_setting('vi.other_shift')::uuid,k,'ABC123','MX','BC',true);raise exception 'Forged shift';exception when insufficient_privilege then null;end;
 m:=public.register_vehicle_entry(a,s,k,'abc- 123','mx','bc',true);
 if m is null or public.register_vehicle_entry(a,s,k,'ABC123','MX','BC',true) is distinct from m then raise exception 'Replay failed';end if;
 begin perform public.register_vehicle_entry(a,s,k,'XYZ456','MX','BC',true);raise exception 'Changed replay accepted';exception when invalid_parameter_value then null;end;
 begin perform public.register_vehicle_entry(a,s,gen_random_uuid(),'ABC123','MX','BC',true);raise exception 'Duplicate open entry';exception when object_not_in_prerequisite_state then null;end;
 if not exists(select 1 from public.list_shift_vehicle_presence(a,s,0) where movement_id=m and plate='ABC123' and vehicle_type='car') then raise exception 'Presence missing';end if;
 perform set_config('vh.move',m::text,true);perform set_config('vh.entry_req',k::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000894',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('vi.other_shift')::uuid;m uuid:=current_setting('vh.move')::uuid;
begin
 if exists(select 1 from public.list_shift_vehicle_presence(a,s,0)) then raise exception 'Cross post presence';end if;
 begin perform public.register_vehicle_exit(a,s,m,gen_random_uuid(),true);raise exception 'Cross post exit';exception when insufficient_privilege then null;end;
 begin perform public.register_vehicle_entry(a,s,gen_random_uuid(),'ABC123','MX','BC',true);raise exception 'Cross post duplicate';exception when object_not_in_prerequisite_state then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000891',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;
begin
 begin perform public.retire_vehicle(a,si,current_setting('vh.car')::uuid);raise exception 'Retirement while present';exception when object_not_in_prerequisite_state then null;end;
 update public.organization_modules set enabled=false where organization_id=a and module_key='vehicles';
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000895',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('vi.relief')::uuid;
begin
 begin perform public.register_vehicle_exit(a,s,current_setting('vh.move')::uuid,gen_random_uuid(),true);raise exception 'Disabled exit';exception when insufficient_privilege then null;end;
 begin perform public.list_shift_vehicle_presence(a,s,0);raise exception 'Disabled list';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000891',true);
update public.organization_modules set enabled=true where organization_id=current_setting('visitors.a')::uuid and module_key='vehicles';
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000895',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('vi.relief')::uuid;m uuid:=current_setting('vh.move')::uuid;k uuid:=gen_random_uuid();t timestamptz;
begin
 if not exists(select 1 from public.list_shift_vehicle_presence(a,s,0) where movement_id=m) then raise exception 'Handover presence';end if;
 begin perform public.register_vehicle_exit(a,s,m,k,false);raise exception 'Exit confirmation required';exception when invalid_parameter_value then null;end;
 t:=public.register_vehicle_exit(a,s,m,k,true);
 if t is null or public.register_vehicle_exit(a,s,m,k,true) is distinct from t then raise exception 'Exit retry failed';end if;
 if exists(select 1 from public.list_shift_vehicle_presence(a,s,0)) then raise exception 'Stale presence';end if;
 begin perform public.register_vehicle_exit(a,s,m,gen_random_uuid(),true);raise exception 'Duplicate exit';exception when object_not_in_prerequisite_state then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000893',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('vi.shift')::uuid;m uuid;
begin
 if public.register_vehicle_entry(a,s,current_setting('vh.entry_req')::uuid,'ABC123','MX','BC',true) is distinct from current_setting('vh.move')::uuid then raise exception 'Original receipt lost';end if;
 m:=public.register_vehicle_entry(a,s,gen_random_uuid(),'ABC123','MX','BC',true);
 if m is null or m=current_setting('vh.move')::uuid then raise exception 'Reentry failed';end if;
 perform public.register_vehicle_exit(a,s,m,gen_random_uuid(),true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000891',true);
select public.retire_vehicle(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('vh.car')::uuid);
set constraints all immediate;
reset role;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;m uuid:=current_setting('vh.move')::uuid;
begin
 if (select count(*) from sv_private.vehicle_movements where organization_id=a)<>2 or exists(select 1 from sv_private.vehicle_movements where organization_id=a and exited_at is null) or exists(select 1 from sv_private.vehicles where organization_id=a and open_movement_id is not null) then raise exception 'Ledger inconsistency';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='vehicle_movement')<>4 or exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='vehicle_movement' and (details-'site_id'-'post_id'-'shift_id'-'vehicle_id'-'visitor_visit_id'-'access_validation')<>'{}'::jsonb) then raise exception 'Audit count or disclosure';end if;
 begin update sv_private.vehicle_movements set exited_at=null,exit_shift_id=null,exit_user_id=null,exit_request=null where id=m;raise exception 'Closed movement reopened';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.vehicle_movements where id=m;raise exception 'History deleted';exception when object_not_in_prerequisite_state then null;end;
 if has_table_privilege('authenticated','sv_private.vehicle_movements','SELECT,INSERT,UPDATE,DELETE') or has_table_privilege('service_role','sv_private.vehicle_movements','SELECT,INSERT,UPDATE,DELETE') or has_function_privilege('anon','public.register_vehicle_entry(uuid,uuid,uuid,text,text,text,boolean)','EXECUTE') or has_function_privilege('service_role','public.register_vehicle_exit(uuid,uuid,uuid,uuid,boolean)','EXECUTE') then raise exception 'Unexpected grants';end if;
end $$;
rollback;
select 'F12.02 vehicle movements checks passed' as result;
