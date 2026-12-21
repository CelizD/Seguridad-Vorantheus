\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000002991','ei-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000002992','ei-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000002993','ei-guard@example.test',now()),
('00000000-0000-4000-8000-000000002994','ei-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000002995','ei-supervisor@example.test',now()),
('00000000-0000-4000-8000-000000002996','ei-admin@example.test',now());
set local role service_role;
select set_config('ei.a',public.provision_organization('90000000-0000-4000-8000-000000002991','Patrol A','00000000-0000-4000-8000-000000002991')::text,true);
select set_config('ei.b',public.provision_organization('90000000-0000-4000-8000-000000002992','Patrol B','00000000-0000-4000-8000-000000002992')::text,true);
reset role;
select set_config('ei.site','92000000-0000-4000-8000-000000002991',true);
select set_config('ei.other_site','92000000-0000-4000-8000-000000002992',true);
select set_config('ei.bsite','92000000-0000-4000-8000-000000002993',true);
select set_config('ei.post','93000000-0000-4000-8000-000000002991',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('ei.a')::uuid,'00000000-0000-4000-8000-000000002993','guard'),
(current_setting('ei.a')::uuid,'00000000-0000-4000-8000-000000002994','guard'),
(current_setting('ei.a')::uuid,'00000000-0000-4000-8000-000000002995','supervisor'),
(current_setting('ei.a')::uuid,'00000000-0000-4000-8000-000000002996','admin');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000002991',current_setting('ei.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000002992',current_setting('ei.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('ei.site')::uuid,current_setting('ei.a')::uuid,'91000000-0000-4000-8000-000000002991','Site A1'),
(current_setting('ei.other_site')::uuid,current_setting('ei.a')::uuid,'91000000-0000-4000-8000-000000002991','Site A2'),
(current_setting('ei.bsite')::uuid,current_setting('ei.b')::uuid,'91000000-0000-4000-8000-000000002992','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('ei.post')::uuid,current_setting('ei.a')::uuid,current_setting('ei.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000002992',current_setting('ei.a')::uuid,current_setting('ei.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000002993',current_setting('ei.b')::uuid,current_setting('ei.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('ei.a')::uuid,current_setting('ei.site')::uuid,'00000000-0000-4000-8000-000000002995'),
(current_setting('ei.a')::uuid,current_setting('ei.site')::uuid,'00000000-0000-4000-8000-000000002993'),
(current_setting('ei.a')::uuid,current_setting('ei.site')::uuid,'00000000-0000-4000-8000-000000002994');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002991',true);
reset role;
insert into public.posts(id,organization_id,site_id,name) values('93000000-0000-4000-8000-000000002994',current_setting('ei.a')::uuid,current_setting('ei.site')::uuid,'Other entrance');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002991',true);
do $$
declare a uuid:=current_setting('ei.a')::uuid;si uuid:=current_setting('ei.site')::uuid;p uuid:=current_setting('ei.post')::uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');k uuid:=gen_random_uuid();i uuid;j uuid;o uuid;c uuid;n uuid;rec jsonb;actor uuid:='00000000-0000-4000-8000-000000002993';
begin
 perform public.upsert_personnel_profile(a,actor,'EI-93','Guard fictitious');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('ei.shift',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);
 actor:='00000000-0000-4000-8000-000000002994';perform public.upsert_personnel_profile(a,actor,'EI-94','Other guard');perform public.set_personnel_post(a,actor,'93000000-0000-4000-8000-000000002994',true);
 perform set_config('ei.other_shift',public.schedule_work_shift(a,actor,'93000000-0000-4000-8000-000000002994',t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);

 actor:='00000000-0000-4000-8000-000000002995';perform public.upsert_personnel_profile(a,actor,'EI-95','Supervisor synthetic');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('ei.relief',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);


 update public.organization_modules set enabled=true where organization_id=a and module_key='emergencies';
 i:=public.register_emergency_coordination_point(a,si,p,gen_random_uuid());
 perform set_config('ei.point',i::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002993',true);
select public.submit_attendance_operation(current_setting('ei.a')::uuid,current_setting('ei.shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
reset role;
create function sv_private.ei_reject_audit() returns trigger language plpgsql set search_path='' as $$
begin
 if new.entity_type=current_setting('ei.fail',true) then raise exception 'Synthetic audit outage' using errcode='P2005';end if;
 return new;
end $$;
create trigger ei_reject_audit before insert on sv_private.audit_events for each row execute function sv_private.ei_reject_audit();
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002993',true);
do $$ declare a uuid:=current_setting('ei.a')::uuid;s uuid:=current_setting('ei.shift')::uuid;k uuid:=gen_random_uuid();e uuid;i integer;
begin
 perform set_config('ei.fail','emergency_simulated_event',true);
 begin perform public.record_emergency_simulated_event(a,s,k,'medical','synthetic','none',true);raise exception 'Event without audit';exception when sqlstate 'P2005' then null;end;
 if exists(select 1 from public.list_shift_emergency_simulated_events(a,s)) then raise exception 'Event rollback';end if;
 perform set_config('ei.fail','',true);
 e:=public.record_emergency_simulated_event(a,s,k,'medical','synthetic','none',true);
 if public.record_emergency_simulated_event(a,s,k,'medical','synthetic','none',true) is distinct from e then raise exception 'Event replay';end if;
 perform set_config('ei.event',e::text,true);
 for i in 1..4 loop perform public.record_emergency_simulated_event(a,s,gen_random_uuid(),'other','tabletop','checklist_declared',true);end loop;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002996',true);
do $$ declare a uuid:=current_setting('ei.a')::uuid;s uuid:=current_setting('ei.site')::uuid;e uuid:=current_setting('ei.event')::uuid;k uuid:=gen_random_uuid();v uuid;
begin
 perform set_config('ei.fail','emergency_simulation',true);
 begin perform public.advance_emergency_simulation(a,s,e,k,0,'reviewed',true);raise exception 'Review without audit';exception when sqlstate 'P2005' then null;end;
 if not exists(select 1 from public.list_emergency_simulation_coordination(a,s,null,'registered') where event_id=e and version=0) then raise exception 'Review rollback';end if;
 perform set_config('ei.fail','',true);
 v:=public.advance_emergency_simulation(a,s,e,k,0,'reviewed',true);
 if public.advance_emergency_simulation(a,s,e,k,0,'reviewed',true) is distinct from v then raise exception 'Review replay';end if;
 perform set_config('ei.review',v::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002991',true);
do $$ declare a uuid:=current_setting('ei.a')::uuid;s uuid:=current_setting('ei.site')::uuid;e uuid:=current_setting('ei.event')::uuid;k uuid:=gen_random_uuid();v uuid;
begin
 perform set_config('ei.fail','emergency_simulation',true);
 begin perform public.advance_emergency_simulation(a,s,e,k,1,'closed',true);raise exception 'Close without audit';exception when sqlstate 'P2005' then null;end;
 if not exists(select 1 from public.list_emergency_simulation_coordination(a,s,null,'reviewed') where event_id=e and version=1) then raise exception 'Close rollback';end if;
 perform set_config('ei.fail','',true);
 v:=public.advance_emergency_simulation(a,s,e,k,1,'closed',true);
 if public.advance_emergency_simulation(a,s,e,k,1,'closed',true) is distinct from v then raise exception 'Close replay';end if;
 perform set_config('ei.close',v::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002996',true);
do $$ declare a uuid:=current_setting('ei.a')::uuid;s uuid:=current_setting('ei.site')::uuid;e uuid:=current_setting('ei.event')::uuid;j jsonb;
begin
 if (select count(*) from public.list_emergency_simulation_history(a,s,7))<>7 or (select count(*) from public.list_emergency_simulation_history(a,s,7) where event_id=e)<>3 then raise exception 'Independent history';end if;
 if not exists(select 1 from public.list_emergency_simulation_coordination(a,s,null,'closed') where event_id=e and simulation_only and version=2 and state_at>=recorded_at) then raise exception 'State projection';end if;
 if exists(select 1 from public.list_emergency_simulation_history(a,s,7) h where not simulation_only or to_jsonb(h) ?| array['actor_user_id','request_id','shift_id','post_id','coordination_point_id','description']) then raise exception 'History disclosure';end if;
 j:=public.get_emergency_simulation_report(a,s,7);
 if j->'simulation_only'<>'true'::jsonb or not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'key'='registered' and x->>'count'='5') or (select count(*) from jsonb_array_elements(j->'rows') x where x->>'key' in ('reviewed','closed') and x->>'status'='suppressed' and x->'count'='null'::jsonb)<>2 then raise exception 'Report privacy';end if;
 perform set_config('ei.fail','emergency_simulation_report',true);
 begin perform public.export_emergency_simulation_report(a,s,7);raise exception 'Export without audit';exception when sqlstate 'P2005' then null;end;
 perform set_config('ei.fail','',true);
 if public.export_emergency_simulation_report(a,s,7) is distinct from j then raise exception 'Export mismatch';end if;
end $$;
reset role;
drop trigger ei_reject_audit on sv_private.audit_events;
drop function sv_private.ei_reject_audit();
update public.organization_members set status='suspended' where organization_id=current_setting('ei.a')::uuid and user_id='00000000-0000-4000-8000-000000002996';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002996',true);
do $$ declare a uuid:=current_setting('ei.a')::uuid;s uuid:=current_setting('ei.site')::uuid;f text;
begin
 foreach f in array array['list_emergency_simulation_history','get_emergency_simulation_report','export_emergency_simulation_report'] loop
  begin execute format('select public.%I($1,$2,7)',f) using a,s;raise exception 'Suspended manager %',f;exception when insufficient_privilege then null;end;
 end loop;
 begin perform public.list_emergency_simulation_coordination(a,s,null,'all');raise exception 'Suspended coordination';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('ei.a')::uuid;e uuid:=current_setting('ei.event')::uuid;
begin
 if (select count(*) from sv_private.emergency_simulated_events where organization_id=a)<>5 or (select count(*) from sv_private.emergency_simulation_transitions where organization_id=a)<>2 then raise exception 'Business cardinality';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='emergency_simulated_event' and action='record')<>5 or (select count(*) from sv_private.audit_events where organization_id=a and entity_type='emergency_simulation' and action='advance')<>2 or (select count(*) from sv_private.audit_events where organization_id=a and entity_type='emergency_simulation_report' and action='export')<>1 then raise exception 'Audit cardinality';end if;
 if not exists(select 1 from sv_private.emergency_simulation_transitions where event_id=e and version=1 and state='reviewed' and simulation_only and actor_user_id='00000000-0000-4000-8000-000000002996') or not exists(select 1 from sv_private.emergency_simulation_transitions where event_id=e and version=2 and state='closed' and simulation_only and actor_user_id='00000000-0000-4000-8000-000000002991') then raise exception 'Transition attribution';end if;
 if exists(select 1 from sv_private.audit_events where organization_id=a and entity_type in ('emergency_simulated_event','emergency_simulation','emergency_simulation_report') and (details->'simulation_only' is distinct from 'true'::jsonb or details ?| array['request_id','contact_phone','description','victim','document_ref'])) then raise exception 'Audit privacy';end if;
end $$;
rollback;
select 'F20.05 simulated event, review, close, export rollback/replay, privacy, attribution and suspended access passed' as result;
