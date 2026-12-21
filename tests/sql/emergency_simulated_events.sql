\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000002691','es-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000002692','es-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000002693','es-guard@example.test',now()),
('00000000-0000-4000-8000-000000002694','es-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000002695','es-supervisor@example.test',now());
set local role service_role;
select set_config('es.a',public.provision_organization('90000000-0000-4000-8000-000000002691','Patrol A','00000000-0000-4000-8000-000000002691')::text,true);
select set_config('es.b',public.provision_organization('90000000-0000-4000-8000-000000002692','Patrol B','00000000-0000-4000-8000-000000002692')::text,true);
reset role;
select set_config('es.site','92000000-0000-4000-8000-000000002691',true);
select set_config('es.other_site','92000000-0000-4000-8000-000000002692',true);
select set_config('es.bsite','92000000-0000-4000-8000-000000002693',true);
select set_config('es.post','93000000-0000-4000-8000-000000002691',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('es.a')::uuid,'00000000-0000-4000-8000-000000002693','guard'),
(current_setting('es.a')::uuid,'00000000-0000-4000-8000-000000002694','guard'),
(current_setting('es.a')::uuid,'00000000-0000-4000-8000-000000002695','supervisor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000002691',current_setting('es.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000002692',current_setting('es.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('es.site')::uuid,current_setting('es.a')::uuid,'91000000-0000-4000-8000-000000002691','Site A1'),
(current_setting('es.other_site')::uuid,current_setting('es.a')::uuid,'91000000-0000-4000-8000-000000002691','Site A2'),
(current_setting('es.bsite')::uuid,current_setting('es.b')::uuid,'91000000-0000-4000-8000-000000002692','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('es.post')::uuid,current_setting('es.a')::uuid,current_setting('es.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000002692',current_setting('es.a')::uuid,current_setting('es.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000002693',current_setting('es.b')::uuid,current_setting('es.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('es.a')::uuid,current_setting('es.site')::uuid,'00000000-0000-4000-8000-000000002695'),
(current_setting('es.a')::uuid,current_setting('es.site')::uuid,'00000000-0000-4000-8000-000000002693'),
(current_setting('es.a')::uuid,current_setting('es.site')::uuid,'00000000-0000-4000-8000-000000002694');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002691',true);
reset role;
insert into public.posts(id,organization_id,site_id,name) values('93000000-0000-4000-8000-000000002694',current_setting('es.a')::uuid,current_setting('es.site')::uuid,'Other entrance');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002691',true);
do $$
declare a uuid:=current_setting('es.a')::uuid;si uuid:=current_setting('es.site')::uuid;p uuid:=current_setting('es.post')::uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');k uuid:=gen_random_uuid();i uuid;j uuid;o uuid;c uuid;n uuid;rec jsonb;actor uuid:='00000000-0000-4000-8000-000000002693';
begin
 perform public.upsert_personnel_profile(a,actor,'ES-93','Guard fictitious');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('es.shift',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);
 actor:='00000000-0000-4000-8000-000000002694';perform public.upsert_personnel_profile(a,actor,'ES-94','Other guard');perform public.set_personnel_post(a,actor,'93000000-0000-4000-8000-000000002694',true);
 perform set_config('es.other_shift',public.schedule_work_shift(a,actor,'93000000-0000-4000-8000-000000002694',t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);

 actor:='00000000-0000-4000-8000-000000002695';perform public.upsert_personnel_profile(a,actor,'ES-95','Supervisor synthetic');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('es.relief',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);


 update public.organization_modules set enabled=true where organization_id=a and module_key='emergencies';
 i:=public.register_emergency_coordination_point(a,si,p,gen_random_uuid());
 perform set_config('es.point',i::text,true);
 update public.organization_modules set enabled=false where organization_id=a and module_key='emergencies';
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002693',true);
do $$ declare a uuid:=current_setting('es.a')::uuid;s uuid:=current_setting('es.shift')::uuid;
begin
 begin perform public.record_emergency_simulated_event(a,s,gen_random_uuid(),'fire','synthetic','none',true);raise exception 'Disabled record';exception when insufficient_privilege then null;end;
 begin perform public.list_shift_emergency_simulated_events(a,s);raise exception 'Disabled list';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002691',true);
update public.organization_modules set enabled=true where organization_id=current_setting('es.a')::uuid and module_key='emergencies';
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002693',true);
do $$ declare a uuid:=current_setting('es.a')::uuid;s uuid:=current_setting('es.shift')::uuid;
begin
 begin perform public.record_emergency_simulated_event(a,s,gen_random_uuid(),'fire','synthetic','none',true);raise exception 'Unconfirmed shift';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.can_record_emergency_simulation(a,s);raise exception 'Unconfirmed availability';exception when insufficient_privilege then null;end;
end $$;
select public.submit_attendance_operation(current_setting('es.a')::uuid,current_setting('es.shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002694',true);
select public.submit_attendance_operation(current_setting('es.a')::uuid,current_setting('es.other_shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
do $$ declare a uuid:=current_setting('es.a')::uuid;s uuid:=current_setting('es.other_shift')::uuid;
begin
 if public.can_record_emergency_simulation(a,s) is distinct from false then raise exception 'Unconfigured post available';end if;
 begin perform public.record_emergency_simulated_event(a,s,gen_random_uuid(),'fire','synthetic','none',true);raise exception 'Unconfigured post accepted';exception when object_not_in_prerequisite_state then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002695',true);
select public.submit_attendance_operation(current_setting('es.a')::uuid,current_setting('es.relief')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002693',true);
do $$ declare a uuid:=current_setting('es.a')::uuid;s uuid:=current_setting('es.shift')::uuid;k uuid:=gen_random_uuid();i uuid;
begin
 if public.can_record_emergency_simulation(a,s) is distinct from true then raise exception 'Active point not available';end if;
 begin perform public.record_emergency_simulated_event(a,s,k,'fire','synthetic','none',false);raise exception 'Missing confirmation';exception when invalid_parameter_value then null;end;
 begin perform public.record_emergency_simulated_event(a,s,k,'invalid','synthetic','none',true);raise exception 'Invalid kind';exception when invalid_parameter_value then null;end;
 begin perform public.record_emergency_simulated_event(a,s,k,'fire','invalid','none',true);raise exception 'Invalid mode';exception when invalid_parameter_value then null;end;
 begin perform public.record_emergency_simulated_event(a,s,k,'fire','synthetic','real_document',true);raise exception 'Invalid documentation';exception when invalid_parameter_value then null;end;
 begin perform public.record_emergency_simulated_event(a,s,k,'fire','synthetic','none',null);raise exception 'Null confirmation';exception when invalid_parameter_value then null;end;
 begin perform public.record_emergency_simulated_event(a,current_setting('es.relief')::uuid,k,'fire','synthetic','none',true);raise exception 'Foreign shift';exception when insufficient_privilege then null;end;
 begin perform public.list_shift_emergency_simulated_events(a,current_setting('es.relief')::uuid);raise exception 'Foreign shift list';exception when insufficient_privilege then null;end;
 begin perform public.record_emergency_simulated_event(current_setting('es.b')::uuid,s,k,'fire','synthetic','none',true);raise exception 'Foreign tenant';exception when insufficient_privilege then null;end;
 i:=public.record_emergency_simulated_event(a,s,k,'fire','tabletop','checklist_declared',true);
 if public.record_emergency_simulated_event(a,s,k,'fire','tabletop','checklist_declared',true) is distinct from i then raise exception 'Replay changed receipt';end if;
 begin perform public.record_emergency_simulated_event(a,s,k,'fire','synthetic','checklist_declared',true);raise exception 'Altered retry';exception when unique_violation then null;end;
 if not exists(select 1 from public.list_shift_emergency_simulated_events(a,s) where event_id=i and exercise_mode='tabletop' and scenario_kind='fire' and documentation_kind='checklist_declared' and simulation_only) then raise exception 'Receipt projection';end if;
 if exists(select 1 from public.list_shift_emergency_simulated_events(a,s) x where (select count(*) from jsonb_object_keys(to_jsonb(x)))<>6 or to_jsonb(x) ?| array['actor_user_id','request_id','site_id','post_id','shift_id','coordination_point_id','contact_phone','victim','document_ref']) then raise exception 'Private projection';end if;
 perform set_config('es.request',k::text,true);perform set_config('es.receipt',i::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002691',true);
select public.retire_emergency_coordination_point(current_setting('es.a')::uuid,current_setting('es.site')::uuid,current_setting('es.point')::uuid);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002693',true);
do $$ declare a uuid:=current_setting('es.a')::uuid;s uuid:=current_setting('es.shift')::uuid;
begin
 if public.can_record_emergency_simulation(a,s) is distinct from false then raise exception 'Retired point';end if;
 begin perform public.record_emergency_simulated_event(a,s,gen_random_uuid(),'fire','synthetic','none',true);raise exception 'Retired point receipt';exception when object_not_in_prerequisite_state then null;end;
 if public.record_emergency_simulated_event(a,s,current_setting('es.request')::uuid,'fire','tabletop','checklist_declared',true) is distinct from current_setting('es.receipt')::uuid then raise exception 'Existing replay after retirement';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002691',true);
select set_config('es.new_point',public.register_emergency_coordination_point(current_setting('es.a')::uuid,current_setting('es.site')::uuid,current_setting('es.post')::uuid,gen_random_uuid())::text,true);
reset role;
-- Reject the audit insert to prove the receipt transaction fails closed.
create function sv_private.es_test_reject_audit() returns trigger language plpgsql set search_path='' as $$
begin
 if new.entity_type='emergency_simulated_event' then raise exception 'Synthetic audit outage' using errcode='P2002';end if;
 return new;
end $$;
create trigger es_test_reject_audit before insert on sv_private.audit_events for each row execute function sv_private.es_test_reject_audit();
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002693',true);
do $$ declare a uuid:=current_setting('es.a')::uuid;s uuid:=current_setting('es.shift')::uuid;k uuid:=gen_random_uuid();
begin
 begin perform public.record_emergency_simulated_event(a,s,k,'medical','synthetic','none',true);raise exception 'Receipt succeeded without audit';exception when sqlstate 'P2002' then null;end;
 perform set_config('es.retry',k::text,true);
end $$;
reset role;
drop trigger es_test_reject_audit on sv_private.audit_events;
drop function sv_private.es_test_reject_audit();
do $$ begin
 if (select count(*) from sv_private.emergency_simulated_events where organization_id=current_setting('es.a')::uuid)<>1 then raise exception 'Failed receipt persisted';end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002693',true);
do $$ declare a uuid:=current_setting('es.a')::uuid;s uuid:=current_setting('es.shift')::uuid;i integer;
begin
 perform set_config('es.second',public.record_emergency_simulated_event(a,s,current_setting('es.retry')::uuid,'medical','synthetic','none',true)::text,true);
 for i in 1..20 loop perform public.record_emergency_simulated_event(a,s,gen_random_uuid(),'evacuation','tabletop','none',true);end loop;
 if (select count(*) from public.list_shift_emergency_simulated_events(a,s))<>20 then raise exception 'Unbounded recent receipt list';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002695',true);
do $$ declare a uuid:=current_setting('es.a')::uuid;s uuid:=current_setting('es.relief')::uuid;
begin
 if (select count(*) from public.list_shift_emergency_simulated_events(a,s))<>0 then raise exception 'Supervisor saw foreign receipts';end if;
 perform public.record_emergency_simulated_event(a,s,gen_random_uuid(),'other','synthetic','none',true);
 if (select count(*) from public.list_shift_emergency_simulated_events(a,s))<>1 then raise exception 'Own supervisor receipt';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002691',true);
do $$ declare a uuid:=current_setting('es.a')::uuid;s uuid:=current_setting('es.shift')::uuid;
begin
 begin perform public.list_shift_emergency_simulated_events(a,s);raise exception 'Manager read operational shift';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002693',true);
select public.submit_attendance_operation(current_setting('es.a')::uuid,current_setting('es.shift')::uuid,'out',gen_random_uuid(),clock_timestamp(),true);
do $$ declare a uuid:=current_setting('es.a')::uuid;s uuid:=current_setting('es.shift')::uuid;
begin
 begin perform public.record_emergency_simulated_event(a,s,current_setting('es.request')::uuid,'fire','tabletop','checklist_declared',true);raise exception 'Closed shift replay';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.list_shift_emergency_simulated_events(a,s);raise exception 'Closed shift list';exception when insufficient_privilege then null;end;
 begin perform public.can_record_emergency_simulation(a,s);raise exception 'Closed shift availability';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('es.a')::uuid;f text;r text;
begin
 if (select count(*) from sv_private.emergency_simulated_events where organization_id=a)<>23 or (select count(*) from sv_private.audit_events where organization_id=a and entity_type='emergency_simulated_event')<>23 then raise exception 'Receipt or audit count';end if;
 if not exists(select 1 from sv_private.emergency_simulated_events where id=current_setting('es.receipt')::uuid and coordination_point_id=current_setting('es.point')::uuid) or not exists(select 1 from sv_private.emergency_simulated_events where id=current_setting('es.second')::uuid and coordination_point_id=current_setting('es.new_point')::uuid) then raise exception 'Point version binding';end if;
 if exists(select 1 from sv_private.emergency_simulated_events where organization_id=a and simulation_only is distinct from true) then raise exception 'Non-simulated event';end if;
 if exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='emergency_simulated_event' and (details ?| array['contact_phone','document_ref','request_id','exercise_mode','victim'] or (select count(*) from jsonb_object_keys(details))<>7)) then raise exception 'Audit leakage';end if;
 begin insert into sv_private.emergency_simulated_events(organization_id,site_id,post_id,coordination_point_id,shift_id,actor_user_id,request_id,scenario_kind,exercise_mode,documentation_kind,simulation_only)
 select organization_id,site_id,post_id,coordination_point_id,shift_id,actor_user_id,gen_random_uuid(),scenario_kind,exercise_mode,documentation_kind,false from sv_private.emergency_simulated_events where id=current_setting('es.receipt')::uuid;
 raise exception 'Database accepted real event';exception when check_violation then null;end;
 begin update sv_private.emergency_simulated_events set simulation_only=false where id=current_setting('es.receipt')::uuid;raise exception 'Mutated receipt';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.emergency_simulated_events where id=current_setting('es.receipt')::uuid;raise exception 'Deleted receipt';exception when object_not_in_prerequisite_state then null;end;
 if not (select relrowsecurity from pg_class where oid='sv_private.emergency_simulated_events'::regclass) then raise exception 'Missing RLS';end if;
 foreach f in array array['can_record_emergency_simulation(uuid,uuid)','record_emergency_simulated_event(uuid,uuid,uuid,text,text,text,boolean)','list_shift_emergency_simulated_events(uuid,uuid)'] loop
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'public.'||f,'EXECUTE') is distinct from (r='authenticated') then raise exception 'RPC grant % %',f,r;end if;
  end loop;
 end loop;
 foreach r in array array['anon','authenticated','service_role'] loop
  if has_table_privilege(r,'sv_private.emergency_simulated_events','SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') or has_any_column_privilege(r,'sv_private.emergency_simulated_events','SELECT,INSERT,UPDATE,REFERENCES') or has_function_privilege(r,'sv_private.guard_emergency_simulated_event()','EXECUTE') or has_function_privilege(r,'sv_private.lock_emergency_operator_shift(uuid,uuid)','EXECUTE') or has_function_privilege(r,'sv_private.read_emergency_operator_shift(uuid,uuid)','EXECUTE') then raise exception 'Private grants %',r;end if;
 end loop;
end $$;
rollback;
select 'F20.02 simulated event scope, point version, idempotency, documentation, rollback, privacy and audit passed' as result;
