\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000002891','eh-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000002892','eh-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000002893','eh-guard@example.test',now()),
('00000000-0000-4000-8000-000000002894','eh-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000002895','eh-supervisor@example.test',now()),
('00000000-0000-4000-8000-000000002896','eh-admin@example.test',now());
set local role service_role;
select set_config('eh.a',public.provision_organization('90000000-0000-4000-8000-000000002891','Patrol A','00000000-0000-4000-8000-000000002891')::text,true);
select set_config('eh.b',public.provision_organization('90000000-0000-4000-8000-000000002892','Patrol B','00000000-0000-4000-8000-000000002892')::text,true);
reset role;
select set_config('eh.site','92000000-0000-4000-8000-000000002891',true);
select set_config('eh.other_site','92000000-0000-4000-8000-000000002892',true);
select set_config('eh.bsite','92000000-0000-4000-8000-000000002893',true);
select set_config('eh.post','93000000-0000-4000-8000-000000002891',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('eh.a')::uuid,'00000000-0000-4000-8000-000000002893','guard'),
(current_setting('eh.a')::uuid,'00000000-0000-4000-8000-000000002894','guard'),
(current_setting('eh.a')::uuid,'00000000-0000-4000-8000-000000002895','supervisor'),
(current_setting('eh.a')::uuid,'00000000-0000-4000-8000-000000002896','admin');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000002891',current_setting('eh.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000002892',current_setting('eh.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('eh.site')::uuid,current_setting('eh.a')::uuid,'91000000-0000-4000-8000-000000002891','Site A1'),
(current_setting('eh.other_site')::uuid,current_setting('eh.a')::uuid,'91000000-0000-4000-8000-000000002891','Site A2'),
(current_setting('eh.bsite')::uuid,current_setting('eh.b')::uuid,'91000000-0000-4000-8000-000000002892','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('eh.post')::uuid,current_setting('eh.a')::uuid,current_setting('eh.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000002892',current_setting('eh.a')::uuid,current_setting('eh.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000002893',current_setting('eh.b')::uuid,current_setting('eh.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('eh.a')::uuid,current_setting('eh.site')::uuid,'00000000-0000-4000-8000-000000002895'),
(current_setting('eh.a')::uuid,current_setting('eh.site')::uuid,'00000000-0000-4000-8000-000000002893'),
(current_setting('eh.a')::uuid,current_setting('eh.site')::uuid,'00000000-0000-4000-8000-000000002894');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002891',true);
reset role;
insert into public.posts(id,organization_id,site_id,name) values('93000000-0000-4000-8000-000000002894',current_setting('eh.a')::uuid,current_setting('eh.site')::uuid,'Other entrance');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002891',true);
do $$
declare a uuid:=current_setting('eh.a')::uuid;si uuid:=current_setting('eh.site')::uuid;p uuid:=current_setting('eh.post')::uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');k uuid:=gen_random_uuid();i uuid;j uuid;o uuid;c uuid;n uuid;rec jsonb;actor uuid:='00000000-0000-4000-8000-000000002893';
begin
 perform public.upsert_personnel_profile(a,actor,'EH-93','Guard fictitious');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('eh.shift',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);
 actor:='00000000-0000-4000-8000-000000002894';perform public.upsert_personnel_profile(a,actor,'EH-94','Other guard');perform public.set_personnel_post(a,actor,'93000000-0000-4000-8000-000000002894',true);
 perform set_config('eh.other_shift',public.schedule_work_shift(a,actor,'93000000-0000-4000-8000-000000002894',t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);

 actor:='00000000-0000-4000-8000-000000002895';perform public.upsert_personnel_profile(a,actor,'EH-95','Supervisor synthetic');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('eh.relief',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);


 update public.organization_modules set enabled=true where organization_id=a and module_key='emergencies';
 i:=public.register_emergency_coordination_point(a,si,p,gen_random_uuid());
 perform set_config('eh.point',i::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002893',true);
select public.submit_attendance_operation(current_setting('eh.a')::uuid,current_setting('eh.shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
do $$ declare a uuid:=current_setting('eh.a')::uuid;s uuid:=current_setting('eh.shift')::uuid;i integer;v uuid;
begin
 for i in 1..52 loop
  v:=public.record_emergency_simulated_event(a,s,gen_random_uuid(),'other','synthetic','none',true);
  if i<=4 then perform set_config('eh.event'||i,v::text,true);end if;
 end loop;
end $$;
reset role;
-- Historical synthetic registration outside seven days, reviewed within the window.
do $$ declare i uuid;t timestamptz:=((statement_timestamp() at time zone 'UTC')::date-10)::timestamp at time zone 'UTC';
begin
 insert into sv_private.emergency_simulated_events(organization_id,site_id,post_id,coordination_point_id,shift_id,actor_user_id,request_id,scenario_kind,exercise_mode,documentation_kind,recorded_at)
 select organization_id,site_id,post_id,coordination_point_id,shift_id,actor_user_id,gen_random_uuid(),'medical','synthetic','none',t
 from sv_private.emergency_simulated_events where id=current_setting('eh.event1')::uuid returning id into i;
 perform set_config('eh.old',i::text,true);
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002891',true);
do $$ declare a uuid:=current_setting('eh.a')::uuid;s uuid:=current_setting('eh.site')::uuid;i integer;
begin
 for i in 1..4 loop perform public.advance_emergency_simulation(a,s,current_setting('eh.event'||i)::uuid,gen_random_uuid(),0,'reviewed',true);end loop;
 perform public.advance_emergency_simulation(a,s,current_setting('eh.old')::uuid,gen_random_uuid(),0,'reviewed',true);
 perform public.advance_emergency_simulation(a,s,current_setting('eh.event1')::uuid,gen_random_uuid(),1,'closed',true);
end $$;
do $$ declare a uuid:=current_setting('eh.a')::uuid;s uuid:=current_setting('eh.site')::uuid;j jsonb;m record;oldid uuid:=current_setting('eh.old')::uuid;
begin
 if (select count(*) from public.list_emergency_simulation_history(a,s,7))<>51 then raise exception 'Page limit';end if;
 select * into m from public.list_emergency_simulation_history(a,s,7) offset 49 limit 1;
 if (select count(*) from public.list_emergency_simulation_history(a,s,7,m.event_at,m.event_id,m.event_kind))<>8 then raise exception 'Second page';end if;
 if exists(select 1 from (select event_id,event_kind from public.list_emergency_simulation_history(a,s,7) limit 50) q join public.list_emergency_simulation_history(a,s,7,m.event_at,m.event_id,m.event_kind) p using(event_id,event_kind)) then raise exception 'Duplicate page';end if;
 if not exists(select 1 from public.list_emergency_simulation_history(a,s,7) where event_id=oldid and event_kind='reviewed') or exists(select 1 from public.list_emergency_simulation_history(a,s,7) where event_id=oldid and event_kind='registered') then raise exception 'Independent review window';end if;
 if exists(select 1 from public.list_emergency_simulation_history(a,s,7) h where (select count(*) from jsonb_object_keys(to_jsonb(h)))<>5 or not simulation_only or to_jsonb(h) ?| array['actor_user_id','shift_id','post_id','coordination_point_id','request_id','description','contact_phone']) then raise exception 'History projection';end if;
 begin perform public.list_emergency_simulation_history(a,s,7,m.event_at,m.event_id,null);raise exception 'Partial cursor';exception when invalid_parameter_value then null;end;
 begin perform public.list_emergency_simulation_history(a,s,7,m.event_at,m.event_id,'other');raise exception 'Invalid cursor kind';exception when invalid_parameter_value then null;end;
 begin perform public.list_emergency_simulation_history(a,s,7,'infinity',m.event_id,m.event_kind);raise exception 'Infinite cursor';exception when invalid_parameter_value then null;end;
 j:=public.get_emergency_simulation_report(a,s,7);
 if j->>'organization_id'<>a::text or j->>'site_id'<>s::text or j->'simulation_only'<>'true'::jsonb or (select count(*) from jsonb_object_keys(j))<>10 or jsonb_array_length(j->'rows')<>3 then raise exception 'Report scope';end if;
 if not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'key'='registered' and x->>'status'='ok' and x->>'count'='52')
 or not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'key'='reviewed' and x->>'status'='ok' and x->>'count'='5')
 or not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'key'='closed' and x->>'status'='suppressed' and x->'count'='null'::jsonb) then raise exception 'Threshold or period';end if;
 j:=public.get_emergency_simulation_report(a,s,30);
 if not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'key'='registered' and x->>'count'='53') then raise exception 'Thirty-day window';end if;
 j:=public.get_emergency_simulation_report(a,current_setting('eh.other_site')::uuid,7);
 if exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'status'<>'ok' or x->>'count'<>'0') then raise exception 'Empty site';end if;
 begin perform public.get_emergency_simulation_report(a,s,8);raise exception 'Invalid period';exception when invalid_parameter_value then null;end;
 begin perform public.export_emergency_simulation_report(a,current_setting('eh.bsite')::uuid,7);raise exception 'Cross-tenant export';exception when insufficient_privilege then null;end;
end $$;
reset role;
create function sv_private.eh_reject_audit() returns trigger language plpgsql set search_path='' as $$
begin if new.entity_type='emergency_simulation_report' then raise exception 'Synthetic audit outage' using errcode='P2004';end if;return new;end $$;
create trigger eh_reject_audit before insert on sv_private.audit_events for each row execute function sv_private.eh_reject_audit();
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002896',true);
do $$ declare a uuid:=current_setting('eh.a')::uuid;s uuid:=current_setting('eh.site')::uuid;
begin
 begin perform public.export_emergency_simulation_report(a,s,7);raise exception 'Export without audit';exception when sqlstate 'P2004' then null;end;
end $$;
reset role;
drop trigger eh_reject_audit on sv_private.audit_events;
drop function sv_private.eh_reject_audit();
do $$ begin
 if exists(select 1 from sv_private.audit_events where organization_id=current_setting('eh.a')::uuid and entity_type='emergency_simulation_report') then raise exception 'Unexpected audit';end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002896',true);
do $$ declare a uuid:=current_setting('eh.a')::uuid;s uuid:=current_setting('eh.site')::uuid;j jsonb;u uuid;f text;
begin
 j:=public.export_emergency_simulation_report(a,s,7);
 if j is distinct from public.get_emergency_simulation_report(a,s,7) then raise exception 'Export mismatch';end if;
 foreach u in array array['00000000-0000-4000-8000-000000002893'::uuid,'00000000-0000-4000-8000-000000002895'::uuid,'00000000-0000-4000-8000-000000002892'::uuid,null::uuid] loop
  perform set_config('request.jwt.claim.sub',coalesce(u::text,''),true);
  foreach f in array array['list_emergency_simulation_history','get_emergency_simulation_report','export_emergency_simulation_report'] loop
   begin execute format('select public.%I($1,$2,7)',f) using a,s;raise exception 'Unauthorized report %',f;exception when insufficient_privilege then null;end;
  end loop;
 end loop;
end $$;
reset role;
update public.organization_members set status='suspended' where organization_id=current_setting('eh.a')::uuid and user_id='00000000-0000-4000-8000-000000002896';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002896',true);
do $$ declare a uuid:=current_setting('eh.a')::uuid;s uuid:=current_setting('eh.site')::uuid;
begin
 begin perform public.export_emergency_simulation_report(a,s,7);raise exception 'Suspended export';exception when insufficient_privilege then null;end;
end $$;
reset role;
update public.organization_modules set enabled=false where organization_id=current_setting('eh.a')::uuid and module_key='emergencies';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002891',true);
do $$ declare a uuid:=current_setting('eh.a')::uuid;s uuid:=current_setting('eh.site')::uuid;
begin
 begin perform public.list_emergency_simulation_history(a,s,7);raise exception 'Disabled history';exception when insufficient_privilege then null;end;
 begin perform public.export_emergency_simulation_report(a,s,7);raise exception 'Disabled export';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('eh.a')::uuid;f text;r text;
begin
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='emergency_simulation_report')<>1 then raise exception 'Wrong audit count';end if;
 if not exists(select 1 from sv_private.audit_events e where e.organization_id=a and e.actor_user_id='00000000-0000-4000-8000-000000002896' and e.action='export' and e.entity_type='emergency_simulation_report' and e.entity_id=current_setting('eh.site') and e.scope='tenant' and e.details->>'days'='7' and e.details->>'site_id'=e.entity_id and e.details->>'format'='vorantheus-emergency-simulation-report-v1' and e.details->>'privacy_threshold'='5' and e.details->'simulation_only'='true'::jsonb and (select count(*) from jsonb_object_keys(e.details))=7) then raise exception 'Audit projection';end if;
 foreach f in array array['list_emergency_simulation_history(uuid,uuid,integer,timestamptz,uuid,text)','get_emergency_simulation_report(uuid,uuid,integer)','export_emergency_simulation_report(uuid,uuid,integer)'] loop
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'public.'||f,'EXECUTE') is distinct from (r='authenticated') then raise exception 'RPC grants %',f;end if;
  end loop;
 end loop;
 foreach r in array array['anon','authenticated','service_role'] loop
  if has_function_privilege(r,'sv_private.require_emergency_simulation_history(uuid,uuid,integer)','EXECUTE') or has_function_privilege(r,'sv_private.emergency_simulation_report(uuid,uuid,integer)','EXECUTE') then raise exception 'Private helper grant %',r;end if;
 end loop;
end $$;
rollback;
select 'F20.04 simulated event windows, pagination, privacy threshold, audit rollback, isolation and grants passed' as result;
