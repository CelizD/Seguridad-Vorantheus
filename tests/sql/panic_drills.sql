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
reset role;
-- Explicit opt-in, actor and scope, immutable simulation, idempotence and rollback.
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000993',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('vi.shift')::uuid;
begin
 if (select enabled from public.organization_modules where organization_id=a and module_key='panic_drills') is distinct from false then raise exception 'Drills must default off';end if;
 begin perform public.record_panic_drill(a,s,gen_random_uuid(),'simulation',true);raise exception 'Disabled drill accepted';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key='panic_drills';
 if (select enabled from public.organization_modules where organization_id=a and module_key='panic_drills') is distinct from false then raise exception 'Guard enabled module';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
update public.organization_modules set enabled=true where organization_id=current_setting('visitors.a')::uuid and module_key='panic_drills';
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('vi.shift')::uuid;
begin
 begin perform public.record_panic_drill(a,s,gen_random_uuid(),'simulation',true);raise exception 'Owner impersonated guard';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000993',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('vi.shift')::uuid;k uuid:=gen_random_uuid();r jsonb;
begin
 begin perform public.record_panic_drill(a,s,k,'live',true);raise exception 'Live alert accepted';exception when invalid_parameter_value then null;end;
 begin perform public.record_panic_drill(a,s,k,'simulation',false);raise exception 'Unconfirmed drill';exception when invalid_parameter_value then null;end;
 begin perform public.record_panic_drill(a,current_setting('vi.other_shift')::uuid,k,'simulation',true);raise exception 'Foreign shift';exception when insufficient_privilege then null;end;
 begin perform public.record_panic_drill(current_setting('visitors.b')::uuid,s,k,'simulation',true);raise exception 'Foreign tenant';exception when insufficient_privilege then null;end;
 begin
  r:=public.record_panic_drill(a,s,k,'simulation',true);
  if r->>'mode' is distinct from 'simulation' or r->>'dispatch' is distinct from 'not_supported' or r->>'drill_id' is null then raise exception 'Unsafe receipt';end if;
  raise exception 'Force rollback' using errcode='P1310';
 exception when sqlstate 'P1310' then null;end;
 perform set_config('pd.request',k::text,true);
end $$;
reset role;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;
begin
 if exists(select 1 from sv_private.panic_drills where organization_id=a) or exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='panic_drill') then raise exception 'Rollback left drill or audit';end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000993',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('vi.shift')::uuid;k uuid:=current_setting('pd.request')::uuid;r jsonb;
begin
 r:=public.record_panic_drill(a,s,k,'simulation',true);
 if r->>'dispatch' is distinct from 'not_supported' or r is distinct from public.record_panic_drill(a,s,k,'simulation',true) or (r-array['drill_id','mode','recorded_at','dispatch'])<>'{}'::jsonb then raise exception 'Incorrect receipt';end if;
 perform set_config('pd.id',r->>'drill_id',true);
 begin perform public.record_panic_drill(a,s,gen_random_uuid(),'simulation',true);raise exception 'Second drill same shift';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.list_panic_drills(a,current_setting('visitors.site')::uuid,0);raise exception 'Guard history';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000995',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;
begin
 if (select count(*) from public.list_panic_drills(a,si,0) where drill_id=current_setting('pd.id')::uuid and mode='simulation')<>1 then raise exception 'Scoped history missing';end if;
 begin perform public.list_panic_drills(a,current_setting('visitors.other_site')::uuid,0);raise exception 'Unassigned site';exception when insufficient_privilege then null;end;
 begin perform public.list_panic_drills(a,si,-1);raise exception 'Bad pagination';exception when invalid_parameter_value then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000992',true);
do $$ begin
 begin perform public.list_panic_drills(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,0);raise exception 'Foreign history';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
update public.organization_modules set enabled=false where organization_id=current_setting('visitors.a')::uuid and module_key='panic_drills';
do $$ begin
 begin perform public.list_panic_drills(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,0);raise exception 'Disabled history';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000994',true);
do $$ begin
 begin perform public.record_panic_drill(current_setting('visitors.a')::uuid,current_setting('vi.other_shift')::uuid,gen_random_uuid(),'simulation',true);raise exception 'Disabled write';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;d uuid:=current_setting('pd.id')::uuid;f text;r text;priv text;
begin
 if (select count(*) from sv_private.panic_drills where organization_id=a)<>1 or (select count(*) from sv_private.audit_events where organization_id=a and entity_type='panic_drill' and details->>'mode'='simulation')<>1 then raise exception 'Duplicate receipt or audit';end if;
 if not exists(select 1 from sv_private.panic_drills where id=d and organization_id=a and site_id=current_setting('visitors.site')::uuid and post_id=current_setting('visitors.post')::uuid and shift_id=current_setting('vi.shift')::uuid and actor_user_id='00000000-0000-4000-8000-000000000993') then raise exception 'Incorrect scope';end if;
 begin update sv_private.panic_drills set mode='live' where id=d;raise exception 'Drill mutable';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.panic_drills where id=d;raise exception 'Drill deleted';exception when object_not_in_prerequisite_state then null;end;
 if not exists(select 1 from pg_class where oid='sv_private.panic_drills'::regclass and relrowsecurity) then raise exception 'Missing RLS';end if;
 foreach r in array array['anon','authenticated','service_role'] loop
  foreach priv in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
   if has_table_privilege(r,'sv_private.panic_drills',priv) then raise exception 'Direct table grant % %',r,priv;end if;
  end loop;
  if has_any_column_privilege(r,'sv_private.panic_drills','SELECT,INSERT,UPDATE,REFERENCES') then raise exception 'Column grant %',r;end if;
  if has_function_privilege(r,'sv_private.seed_panic_drills_module()','EXECUTE') or has_function_privilege(r,'sv_private.guard_panic_drill()','EXECUTE') then raise exception 'Private helper grant %',r;end if;
 end loop;
 foreach f in array array['record_panic_drill(uuid,uuid,uuid,text,boolean)','list_panic_drills(uuid,uuid,integer)'] loop
  if not has_function_privilege('authenticated','public.'||f,'EXECUTE') or has_function_privilege('anon','public.'||f,'EXECUTE') or has_function_privilege('service_role','public.'||f,'EXECUTE') then raise exception 'RPC grant %',f;end if;
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) setting(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
 end loop;
end $$;
rollback;
select 'F13.01 panic drill isolation, simulation-only and audit passed' as result;
