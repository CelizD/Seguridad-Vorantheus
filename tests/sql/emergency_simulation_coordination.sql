\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000002791','ec-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000002792','ec-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000002793','ec-guard@example.test',now()),
('00000000-0000-4000-8000-000000002794','ec-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000002795','ec-supervisor@example.test',now()),
('00000000-0000-4000-8000-000000002796','ec-admin@example.test',now());
set local role service_role;
select set_config('ec.a',public.provision_organization('90000000-0000-4000-8000-000000002791','Patrol A','00000000-0000-4000-8000-000000002791')::text,true);
select set_config('ec.b',public.provision_organization('90000000-0000-4000-8000-000000002792','Patrol B','00000000-0000-4000-8000-000000002792')::text,true);
reset role;
select set_config('ec.site','92000000-0000-4000-8000-000000002791',true);
select set_config('ec.other_site','92000000-0000-4000-8000-000000002792',true);
select set_config('ec.bsite','92000000-0000-4000-8000-000000002793',true);
select set_config('ec.post','93000000-0000-4000-8000-000000002791',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('ec.a')::uuid,'00000000-0000-4000-8000-000000002793','guard'),
(current_setting('ec.a')::uuid,'00000000-0000-4000-8000-000000002794','guard'),
(current_setting('ec.a')::uuid,'00000000-0000-4000-8000-000000002795','supervisor'),
(current_setting('ec.a')::uuid,'00000000-0000-4000-8000-000000002796','admin');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000002791',current_setting('ec.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000002792',current_setting('ec.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('ec.site')::uuid,current_setting('ec.a')::uuid,'91000000-0000-4000-8000-000000002791','Site A1'),
(current_setting('ec.other_site')::uuid,current_setting('ec.a')::uuid,'91000000-0000-4000-8000-000000002791','Site A2'),
(current_setting('ec.bsite')::uuid,current_setting('ec.b')::uuid,'91000000-0000-4000-8000-000000002792','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('ec.post')::uuid,current_setting('ec.a')::uuid,current_setting('ec.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000002792',current_setting('ec.a')::uuid,current_setting('ec.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000002793',current_setting('ec.b')::uuid,current_setting('ec.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('ec.a')::uuid,current_setting('ec.site')::uuid,'00000000-0000-4000-8000-000000002795'),
(current_setting('ec.a')::uuid,current_setting('ec.site')::uuid,'00000000-0000-4000-8000-000000002793'),
(current_setting('ec.a')::uuid,current_setting('ec.site')::uuid,'00000000-0000-4000-8000-000000002794');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002791',true);
reset role;
insert into public.posts(id,organization_id,site_id,name) values('93000000-0000-4000-8000-000000002794',current_setting('ec.a')::uuid,current_setting('ec.site')::uuid,'Other entrance');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002791',true);
do $$
declare a uuid:=current_setting('ec.a')::uuid;si uuid:=current_setting('ec.site')::uuid;p uuid:=current_setting('ec.post')::uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');k uuid:=gen_random_uuid();i uuid;j uuid;o uuid;c uuid;n uuid;rec jsonb;actor uuid:='00000000-0000-4000-8000-000000002793';
begin
 perform public.upsert_personnel_profile(a,actor,'EC-93','Guard fictitious');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('ec.shift',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);
 actor:='00000000-0000-4000-8000-000000002794';perform public.upsert_personnel_profile(a,actor,'EC-94','Other guard');perform public.set_personnel_post(a,actor,'93000000-0000-4000-8000-000000002794',true);
 perform set_config('ec.other_shift',public.schedule_work_shift(a,actor,'93000000-0000-4000-8000-000000002794',t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);

 actor:='00000000-0000-4000-8000-000000002795';perform public.upsert_personnel_profile(a,actor,'EC-95','Supervisor synthetic');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('ec.relief',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);


 update public.organization_modules set enabled=true where organization_id=a and module_key='emergencies';
 i:=public.register_emergency_coordination_point(a,si,p,gen_random_uuid());
 perform set_config('ec.point',i::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002793',true);
select public.submit_attendance_operation(current_setting('ec.a')::uuid,current_setting('ec.shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
do $$ declare a uuid:=current_setting('ec.a')::uuid;s uuid:=current_setting('ec.shift')::uuid;i integer;v uuid;
begin
 for i in 1..52 loop
  v:=public.record_emergency_simulated_event(a,s,gen_random_uuid(),'other','synthetic','none',true);
  if i<=3 then perform set_config('ec.event'||i,v::text,true);end if;
 end loop;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002791',true);
do $$ declare a uuid:=current_setting('ec.a')::uuid;s uuid:=current_setting('ec.site')::uuid;e uuid:=current_setting('ec.event1')::uuid;k uuid:=gen_random_uuid();v uuid;c uuid;
begin
 if (select count(*) from public.list_emergency_simulation_coordination(a,s,null,'registered'))<>51 then raise exception 'Page limit';end if;
 select event_id into c from public.list_emergency_simulation_coordination(a,s,null,'all') offset 49 limit 1;
 if (select count(*) from public.list_emergency_simulation_coordination(a,s,c,'all'))<>2 then raise exception 'Second page';end if;
 if exists(select 1 from (select event_id from public.list_emergency_simulation_coordination(a,s,null,'all') limit 50) x join public.list_emergency_simulation_coordination(a,s,c,'all') y using(event_id)) then raise exception 'Duplicate page';end if;
 begin perform public.list_emergency_simulation_coordination(a,s,null,'bad');raise exception 'Invalid filter';exception when invalid_parameter_value then null;end;
 begin perform public.advance_emergency_simulation(a,s,e,k,0,'closed',true);raise exception 'Skipped review';exception when invalid_parameter_value then null;end;
 begin perform public.advance_emergency_simulation(a,s,e,k,1,'closed',true);raise exception 'Stale version';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.advance_emergency_simulation(a,s,e,k,0,'reviewed',false);raise exception 'Non-simulation';exception when invalid_parameter_value then null;end;
 begin perform public.advance_emergency_simulation(a,s,e,k,0,'reviewed',null);raise exception 'Missing simulation';exception when invalid_parameter_value then null;end;
 begin perform public.advance_emergency_simulation(a,current_setting('ec.other_site')::uuid,e,k,0,'reviewed',true);raise exception 'Cross-site write';exception when insufficient_privilege then null;end;
 begin perform public.list_emergency_simulation_coordination(a,current_setting('ec.bsite')::uuid,null,'all');raise exception 'Foreign site read';exception when insufficient_privilege then null;end;
 v:=public.advance_emergency_simulation(a,s,e,k,0,'reviewed',true);
 if public.advance_emergency_simulation(a,s,e,k,0,'reviewed',true) is distinct from v then raise exception 'Replay';end if;
 begin perform public.advance_emergency_simulation(a,s,current_setting('ec.event2')::uuid,k,0,'reviewed',true);raise exception 'Changed event replay';exception when unique_violation then null;end;
 begin perform public.advance_emergency_simulation(a,s,e,gen_random_uuid(),0,'reviewed',true);raise exception 'Repeated state';exception when object_not_in_prerequisite_state then null;end;
 if not exists(select 1 from public.list_emergency_simulation_coordination(a,s,null,'reviewed') where event_id=e and state='reviewed' and version=1 and simulation_only and state_at>=recorded_at) then raise exception 'Reviewed state';end if;
 perform set_config('ec.request',k::text,true);perform set_config('ec.review',v::text,true);
end $$;
reset role;
create function sv_private.ec_reject_audit() returns trigger language plpgsql set search_path='' as $$
begin if new.entity_type='emergency_simulation' then raise exception 'Synthetic audit outage' using errcode='P2003';end if;return new;end $$;
create trigger ec_reject_audit before insert on sv_private.audit_events for each row execute function sv_private.ec_reject_audit();
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002796',true);
do $$ declare a uuid:=current_setting('ec.a')::uuid;s uuid:=current_setting('ec.site')::uuid;e uuid:=current_setting('ec.event1')::uuid;k uuid:=gen_random_uuid();
begin
 begin perform public.advance_emergency_simulation(a,s,e,k,1,'closed',true);raise exception 'Mutation without audit';exception when sqlstate 'P2003' then null;end;
 if not exists(select 1 from public.list_emergency_simulation_coordination(a,s,null,'reviewed') where event_id=e and version=1) then raise exception 'Rollback failed';end if;
 perform set_config('ec.close_request',k::text,true);
end $$;
reset role;
drop trigger ec_reject_audit on sv_private.audit_events;
drop function sv_private.ec_reject_audit();
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002796',true);
do $$ declare a uuid:=current_setting('ec.a')::uuid;s uuid:=current_setting('ec.site')::uuid;e uuid:=current_setting('ec.event1')::uuid;k uuid:=current_setting('ec.close_request')::uuid;v uuid;
begin
 v:=public.advance_emergency_simulation(a,s,e,k,1,'closed',true);
 if public.advance_emergency_simulation(a,s,e,k,1,'closed',true) is distinct from v then raise exception 'Close replay';end if;
 if not exists(select 1 from public.list_emergency_simulation_coordination(a,s,null,'closed') where event_id=e and version=2 and state='closed') then raise exception 'Close state';end if;
 begin perform public.advance_emergency_simulation(a,s,e,gen_random_uuid(),1,'closed',true);raise exception 'Repeated close';exception when object_not_in_prerequisite_state then null;end;
 if exists(select 1 from public.list_emergency_simulation_coordination(a,s,null,'all') x where (select count(*) from jsonb_object_keys(to_jsonb(x)))<>9 or to_jsonb(x) ?| array['actor_user_id','request_id','shift_id','post_id','coordination_point_id','contact_phone','description']) then raise exception 'Projection leakage';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002791',true);
do $$ declare a uuid:=current_setting('ec.a')::uuid;s uuid:=current_setting('ec.site')::uuid;e uuid:=current_setting('ec.event1')::uuid;
begin
 if public.advance_emergency_simulation(a,s,e,current_setting('ec.request')::uuid,0,'reviewed',true) is distinct from current_setting('ec.review')::uuid then raise exception 'Review replay after close';end if;
end $$;
do $$ declare a uuid:=current_setting('ec.a')::uuid;s uuid:=current_setting('ec.site')::uuid;u uuid;
begin
 foreach u in array array['00000000-0000-4000-8000-000000002793'::uuid,'00000000-0000-4000-8000-000000002795'::uuid,'00000000-0000-4000-8000-000000002792'::uuid,null::uuid] loop
  perform set_config('request.jwt.claim.sub',coalesce(u::text,''),true);
  begin perform public.list_emergency_simulation_coordination(a,s,null,'all');raise exception 'Unauthorized read';exception when insufficient_privilege then null;end;
  begin perform public.advance_emergency_simulation(a,s,current_setting('ec.event2')::uuid,gen_random_uuid(),0,'reviewed',true);raise exception 'Unauthorized write';exception when insufficient_privilege then null;end;
 end loop;
end $$;
reset role;
update public.organization_members set status='suspended' where organization_id=current_setting('ec.a')::uuid and user_id='00000000-0000-4000-8000-000000002796';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002796',true);
do $$ declare a uuid:=current_setting('ec.a')::uuid;s uuid:=current_setting('ec.site')::uuid;
begin
 begin perform public.list_emergency_simulation_coordination(a,s,null,'all');raise exception 'Suspended read';exception when insufficient_privilege then null;end;
 begin perform public.advance_emergency_simulation(a,s,current_setting('ec.event2')::uuid,gen_random_uuid(),0,'reviewed',true);raise exception 'Suspended write';exception when insufficient_privilege then null;end;
end $$;
reset role;
update public.organization_modules set enabled=false where organization_id=current_setting('ec.a')::uuid and module_key='emergencies';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002791',true);
do $$ declare a uuid:=current_setting('ec.a')::uuid;s uuid:=current_setting('ec.site')::uuid;
begin
 begin perform public.list_emergency_simulation_coordination(a,s,null,'all');raise exception 'Disabled read';exception when insufficient_privilege then null;end;
 begin perform public.advance_emergency_simulation(a,s,current_setting('ec.event1')::uuid,current_setting('ec.request')::uuid,0,'reviewed',true);raise exception 'Disabled replay';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('ec.a')::uuid;f text;r text;
begin
 if (select count(*) from sv_private.emergency_simulation_transitions where organization_id=a)<>2 or (select count(*) from sv_private.audit_events where organization_id=a and entity_type='emergency_simulation')<>2 then raise exception 'Transition/audit count';end if;
 if exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='emergency_simulation' and ((select count(*) from jsonb_object_keys(details))<>5 or details->>'simulation_only'<>'true' or details ?| array['request_id','description','contact_phone'])) then raise exception 'Audit projection';end if;
 begin update sv_private.emergency_simulation_transitions set state='closed' where id=current_setting('ec.review')::uuid;raise exception 'Mutated transition';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.emergency_simulation_transitions where id=current_setting('ec.review')::uuid;raise exception 'Deleted transition';exception when object_not_in_prerequisite_state then null;end;
 if not (select relrowsecurity from pg_class where oid='sv_private.emergency_simulation_transitions'::regclass) then raise exception 'Missing RLS';end if;
 foreach f in array array['advance_emergency_simulation(uuid,uuid,uuid,uuid,integer,text,boolean)','list_emergency_simulation_coordination(uuid,uuid,uuid,text)'] loop
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'public.'||f,'EXECUTE') is distinct from (r='authenticated') then raise exception 'RPC grant % %',f,r;end if;
  end loop;
 end loop;
 foreach r in array array['anon','authenticated','service_role'] loop
  if has_table_privilege(r,'sv_private.emergency_simulation_transitions','SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') or has_any_column_privilege(r,'sv_private.emergency_simulation_transitions','SELECT,INSERT,UPDATE,REFERENCES') or has_function_privilege(r,'sv_private.guard_emergency_simulation_transition()','EXECUTE') then raise exception 'Private grants %',r;end if;
 end loop;
end $$;
rollback;
select 'F20.03 simulated coordination, state sequence, stale requests, rollback, isolation, privacy and grants passed' as result;
