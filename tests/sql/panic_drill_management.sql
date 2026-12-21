\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000001091','pdrill-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000001092','pdrill-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000001093','pdrill-guard@example.test',now()),
('00000000-0000-4000-8000-000000001094','pdrill-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000001095','pdrill-supervisor@example.test',now());
set local role service_role;
select set_config('visitors.a',public.provision_organization('90000000-0000-4000-8000-000000001091','Patrol A','00000000-0000-4000-8000-000000001091')::text,true);
select set_config('visitors.b',public.provision_organization('90000000-0000-4000-8000-000000001092','Patrol B','00000000-0000-4000-8000-000000001092')::text,true);
reset role;
select set_config('visitors.site','92000000-0000-4000-8000-000000001091',true);
select set_config('visitors.other_site','92000000-0000-4000-8000-000000001092',true);
select set_config('visitors.bsite','92000000-0000-4000-8000-000000001093',true);
select set_config('visitors.post','93000000-0000-4000-8000-000000001091',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000001093','guard'),
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000001094','guard'),
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000001095','supervisor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000001091',current_setting('visitors.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000001092',current_setting('visitors.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('visitors.site')::uuid,current_setting('visitors.a')::uuid,'91000000-0000-4000-8000-000000001091','Site A1'),
(current_setting('visitors.other_site')::uuid,current_setting('visitors.a')::uuid,'91000000-0000-4000-8000-000000001091','Site A2'),
(current_setting('visitors.bsite')::uuid,current_setting('visitors.b')::uuid,'91000000-0000-4000-8000-000000001092','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('visitors.post')::uuid,current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000001092',current_setting('visitors.a')::uuid,current_setting('visitors.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000001093',current_setting('visitors.b')::uuid,current_setting('visitors.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000001095'),
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000001093'),
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000001094');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001091',true);
reset role;
insert into public.posts(id,organization_id,site_id,name) values('93000000-0000-4000-8000-000000001094',current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'Other entrance');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001091',true);
do $$
declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;p uuid:=current_setting('visitors.post')::uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');k uuid:=gen_random_uuid();i uuid;j uuid;o uuid;c uuid;n uuid;rec jsonb;actor uuid:='00000000-0000-4000-8000-000000001093';
begin
 perform public.upsert_personnel_profile(a,actor,'VEH-93','Guard fictitious');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('vi.shift',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);
 actor:='00000000-0000-4000-8000-000000001094';perform public.upsert_personnel_profile(a,actor,'VEH-94','Other guard');perform public.set_personnel_post(a,actor,'93000000-0000-4000-8000-000000001094',true);
 perform set_config('vi.other_shift',public.schedule_work_shift(a,actor,'93000000-0000-4000-8000-000000001094',t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);

 actor:='00000000-0000-4000-8000-000000001095';perform public.upsert_personnel_profile(a,actor,'VEH-95','Supervisor synthetic');perform public.set_personnel_post(a,actor,p,true);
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
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001093',true);
select public.submit_attendance_operation(current_setting('visitors.a')::uuid,current_setting('vi.shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001094',true);
select public.submit_attendance_operation(current_setting('visitors.a')::uuid,current_setting('vi.other_shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001095',true);
select public.submit_attendance_operation(current_setting('visitors.a')::uuid,current_setting('vi.relief')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001093',true);
select set_config('vh.visit',public.confirm_visitor_arrival(current_setting('visitors.a')::uuid,current_setting('vi.shift')::uuid,current_setting('vh.inv')::uuid,gen_random_uuid(),true)::text,true);
select set_config('vh.manual',public.register_visitor_entry(current_setting('visitors.a')::uuid,current_setting('vi.shift')::uuid,gen_random_uuid(),'Manual synthetic','meeting')::text,true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001094',true);
select set_config('vh.other_visit',public.register_visitor_entry(current_setting('visitors.a')::uuid,current_setting('vi.other_shift')::uuid,gen_random_uuid(),'Other post synthetic','meeting')::text,true);
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001091',true);
update public.organization_modules set enabled=true where organization_id=current_setting('visitors.a')::uuid and module_key='panic_drills';
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001093',true);
select set_config('pd.drill',public.record_panic_drill(current_setting('visitors.a')::uuid,current_setting('vi.shift')::uuid,gen_random_uuid(),'simulation',true)->>'drill_id',true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001095',true);
select set_config('pd.self',public.record_panic_drill(current_setting('visitors.a')::uuid,current_setting('vi.relief')::uuid,gen_random_uuid(),'simulation',true)->>'drill_id',true);
reset role;
insert into auth.users(id,email,email_confirmed_at) values('00000000-0000-4000-8000-000000001096','pdrill-monitor@example.test',now());
insert into public.organization_members(organization_id,user_id,role) values(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000001096','monitor');
insert into public.site_assignments(organization_id,site_id,user_id) values(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000001096');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001093',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;d uuid:=current_setting('pd.drill')::uuid;
begin
 begin perform public.list_panic_drill_queue(a,si,'all',0);raise exception 'Guard queue';exception when insufficient_privilege then null;end;
 begin perform public.transition_panic_drill(a,si,d,gen_random_uuid(),'pending','acknowledged',null,'simulation',true);raise exception 'Guard acknowledged';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001095',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;d uuid:=current_setting('pd.self')::uuid;
begin
 if not exists(select 1 from public.list_panic_drill_queue(a,si,'pending',0) where drill_id=d and not can_manage and acknowledged_at is null) then raise exception 'Self acknowledgement UI scope';end if;
 begin perform public.transition_panic_drill(a,si,d,gen_random_uuid(),'pending','acknowledged',null,'simulation',true);raise exception 'Self acknowledgement';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001092',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;d uuid:=current_setting('pd.drill')::uuid;
begin
 begin perform public.list_panic_drill_queue(a,si,'all',0);raise exception 'Foreign queue';exception when insufficient_privilege then null;end;
 begin perform public.transition_panic_drill(a,si,d,gen_random_uuid(),'pending','acknowledged',null,'simulation',true);raise exception 'Foreign transition';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001096',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;d uuid:=current_setting('pd.drill')::uuid;k uuid:=gen_random_uuid();r jsonb;
begin
 if (select count(*) from public.list_panic_drill_queue(a,si,'pending',0))<>2 or not exists(select 1 from public.list_panic_drill_queue(a,si,'pending',0) where drill_id=d and can_manage and acknowledged_at is null and closed_at is null) then raise exception 'Pending queue';end if;
 begin perform public.list_panic_drill_queue(a,current_setting('visitors.other_site')::uuid,'all',0);raise exception 'Unassigned queue';exception when insufficient_privilege then null;end;
 begin perform public.transition_panic_drill(a,current_setting('visitors.other_site')::uuid,d,k,'pending','acknowledged',null,'simulation',true);raise exception 'Wrong site transition';exception when insufficient_privilege then null;end;
 begin perform public.transition_panic_drill(a,si,d,k,'pending','acknowledged',null,'live',true);raise exception 'Live mode';exception when invalid_parameter_value then null;end;
 begin perform public.transition_panic_drill(a,si,d,k,'pending','acknowledged',null,'simulation',false);raise exception 'Implicit acknowledgement';exception when invalid_parameter_value then null;end;
 begin perform public.transition_panic_drill(a,si,d,k,'pending','closed','completed','simulation',true);raise exception 'Skipped acknowledgement';exception when invalid_parameter_value then null;end;
 begin perform public.transition_panic_drill(a,si,d,k,'acknowledged','closed','completed','simulation',true);raise exception 'Stale close';exception when object_not_in_prerequisite_state then null;end;
 begin
  r:=public.transition_panic_drill(a,si,d,k,'pending','acknowledged',null,'simulation',true);
  if r->>'dispatch' is distinct from 'not_supported' or r->>'transition' is distinct from 'acknowledged' then raise exception 'Unsafe receipt';end if;
  raise exception 'Rollback' using errcode='P1320';
 exception when sqlstate 'P1320' then null;end;
 if not exists(select 1 from public.list_panic_drill_queue(a,si,'pending',0) where drill_id=d) then raise exception 'Rollback did not restore state';end if;
 perform set_config('pd.request',k::text,true);
end $$;
reset role;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;
begin
 if exists(select 1 from sv_private.panic_drill_events where organization_id=a) or exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='panic_drill' and action in ('acknowledged','closed')) then raise exception 'Rollback left transition or audit';end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001096',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;d uuid:=current_setting('pd.drill')::uuid;k uuid:=current_setting('pd.request')::uuid;r jsonb;
begin
 r:=public.transition_panic_drill(a,si,d,k,'pending','acknowledged',null,'simulation',true);
 if r is distinct from public.transition_panic_drill(a,si,d,k,'pending','acknowledged',null,'simulation',true) then raise exception 'Retry mismatch';end if;
 begin perform public.transition_panic_drill(a,si,current_setting('pd.self')::uuid,k,'pending','acknowledged',null,'simulation',true);raise exception 'Changed request accepted';exception when invalid_parameter_value then null;end;
 if not exists(select 1 from public.list_panic_drill_queue(a,si,'acknowledged',0) where drill_id=d and acknowledged_at>=recorded_at and closed_at is null) then raise exception 'Acknowledgement absent';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001095',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;d uuid:=current_setting('pd.drill')::uuid;k uuid:=gen_random_uuid();r jsonb;
begin
 begin perform public.transition_panic_drill(a,si,d,gen_random_uuid(),'pending','acknowledged',null,'simulation',true);raise exception 'Duplicate recognition';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.transition_panic_drill(a,si,d,k,'acknowledged','closed','invalid','simulation',true);raise exception 'Bad outcome';exception when invalid_parameter_value then null;end;
 r:=public.transition_panic_drill(a,si,d,k,'acknowledged','closed','needs_review','simulation',true);
 if r is distinct from public.transition_panic_drill(a,si,d,k,'acknowledged','closed','needs_review','simulation',true) or r->>'dispatch'<>'not_supported' then raise exception 'Close replay';end if;
 begin perform public.transition_panic_drill(a,si,d,k,'acknowledged','closed','completed','simulation',true);raise exception 'Changed outcome';exception when invalid_parameter_value then null;end;
 if not exists(select 1 from public.list_panic_drill_queue(a,si,'closed',0) where drill_id=d and status='closed' and outcome='needs_review' and closed_at>=acknowledged_at and not can_manage) then raise exception 'Closed state';end if;
end $$;
reset role;
delete from public.site_assignments where organization_id=current_setting('visitors.a')::uuid and site_id=current_setting('visitors.site')::uuid and user_id='00000000-0000-4000-8000-000000001096';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001096',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;
begin
 begin perform public.list_panic_drill_queue(a,si,'all',0);raise exception 'Revoked assignment read';exception when insufficient_privilege then null;end;
 begin perform public.transition_panic_drill(a,si,current_setting('pd.drill')::uuid,current_setting('pd.request')::uuid,'pending','acknowledged',null,'simulation',true);raise exception 'Revoked retry';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001091',true);
update public.organization_modules set enabled=false where organization_id=current_setting('visitors.a')::uuid and module_key='panic_drills';
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;
begin
 begin perform public.list_panic_drill_queue(a,si,'all',0);raise exception 'Disabled queue';exception when insufficient_privilege then null;end;
 begin perform public.transition_panic_drill(a,si,current_setting('pd.self')::uuid,gen_random_uuid(),'pending','acknowledged',null,'simulation',true);raise exception 'Disabled transition';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;d uuid:=current_setting('pd.drill')::uuid;r text;f text;priv text;
begin
 if (select count(*) from sv_private.panic_drill_events where organization_id=a)<>2 or (select count(*) from sv_private.audit_events where organization_id=a and entity_type='panic_drill' and action in ('acknowledged','closed'))<>2 then raise exception 'Non-atomic audit';end if;
 if not exists(select 1 from sv_private.panic_drill_events c join sv_private.panic_drill_events e on e.id=c.ack_event_id and e.drill_id=c.drill_id and e.kind='acknowledged' where c.drill_id=d and c.kind='closed') then raise exception 'Missing acknowledgement receipt';end if;
 begin update sv_private.panic_drill_events set outcome='completed' where drill_id=d and kind='closed';raise exception 'Mutable closure';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.panic_drill_events where drill_id=d and kind='closed';raise exception 'Deleted closure';exception when object_not_in_prerequisite_state then null;end;
 begin
  insert into sv_private.panic_drill_events(organization_id,drill_id,actor_user_id,request_id,kind,outcome,ack_event_id)
  values(a,current_setting('pd.self')::uuid,'00000000-0000-4000-8000-000000001091',gen_random_uuid(),'closed','completed',(select id from sv_private.panic_drill_events where drill_id=d and kind='acknowledged'));
  raise exception 'Cross-drill recognition accepted';
 exception when foreign_key_violation then null;end;
 if not exists(select 1 from pg_class where oid='sv_private.panic_drill_events'::regclass and relrowsecurity) then raise exception 'Missing RLS';end if;
 foreach r in array array['anon','authenticated','service_role'] loop
  foreach priv in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
   if has_table_privilege(r,'sv_private.panic_drill_events',priv) then raise exception 'Direct grant';end if;
  end loop;
  if has_any_column_privilege(r,'sv_private.panic_drill_events','SELECT,INSERT,UPDATE,REFERENCES') or has_function_privilege(r,'sv_private.panic_drill_queue_access(uuid,uuid)','EXECUTE') then raise exception 'Unexpected grant';end if;
 end loop;
 foreach f in array array['list_panic_drill_queue(uuid,uuid,text,integer)','transition_panic_drill(uuid,uuid,uuid,uuid,text,text,text,text,boolean)'] loop
  if not has_function_privilege('authenticated','public.'||f,'EXECUTE') or has_function_privilege('anon','public.'||f,'EXECUTE') or has_function_privilege('service_role','public.'||f,'EXECUTE') then raise exception 'RPC grant %',f;end if;
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) setting(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
 end loop;
end $$;
rollback;
select 'F13.02 drill queue, human acknowledgement, closure and security passed' as result;
