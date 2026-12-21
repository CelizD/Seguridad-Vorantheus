\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000091','hp-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000092','hp-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000093','hp-guard@example.test',now()),
('00000000-0000-4000-8000-000000000094','hp-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000095','hp-supervisor@example.test',now()),
('00000000-0000-4000-8000-000000000096','hp-monitor@example.test',now()),
('00000000-0000-4000-8000-000000000097','portal-a@example.test',now()),
('00000000-0000-4000-8000-000000000098','portal-unverified@example.test',null);
set local role service_role;
select set_config('hp.a',public.provision_organization('90000000-0000-4000-8000-000000000091','Patrol A','00000000-0000-4000-8000-000000000091')::text,true);
select set_config('hp.b',public.provision_organization('90000000-0000-4000-8000-000000000092','Patrol B','00000000-0000-4000-8000-000000000092')::text,true);
reset role;
select set_config('hp.site','92000000-0000-4000-8000-000000000091',true);
select set_config('hp.other_site','92000000-0000-4000-8000-000000000092',true);
select set_config('hp.bsite','92000000-0000-4000-8000-000000000093',true);
select set_config('hp.post','93000000-0000-4000-8000-000000000091',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000093','guard'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000094','guard'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000095','supervisor'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000096','monitor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000091',current_setting('hp.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000092',current_setting('hp.b')::uuid,'Client B'),
('91000000-0000-4000-8000-000000000093',current_setting('hp.a')::uuid,'Client A2');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('hp.site')::uuid,current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000091','Site A1'),
(current_setting('hp.other_site')::uuid,current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000093','Site A2'),
(current_setting('hp.bsite')::uuid,current_setting('hp.b')::uuid,'91000000-0000-4000-8000-000000000092','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('hp.post')::uuid,current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000000092',current_setting('hp.a')::uuid,current_setting('hp.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000000093',current_setting('hp.b')::uuid,current_setting('hp.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000095'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000093'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000094'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000096');
set local role service_role;
select public.configure_patrol_evidence_key(repeat('11',32));
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$
declare a uuid:=current_setting('hp.a')::uuid;g uuid:='00000000-0000-4000-8000-000000000093';post uuid:=current_setting('hp.post')::uuid;si uuid:=current_setting('hp.site')::uuid;p1 uuid;p2 uuid;r uuid;v uuid;q uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');
begin
 perform public.upsert_personnel_profile(a,g,'HP-93','Guard Fictitious');
 perform public.set_personnel_post(a,g,post,true);
 perform set_config('hp.shift',public.schedule_work_shift(a,g,post,t-interval '30 minutes',t+interval '1 hour','UTC',5)::text,true);
 g:='00000000-0000-4000-8000-000000000094';
 perform public.upsert_personnel_profile(a,g,'HP-94','Second Guard');perform public.set_personnel_post(a,g,post,true);
 perform set_config('hp.second_shift',public.schedule_work_shift(a,g,post,t-interval '10 minutes',t+interval '2 hours','UTC',5)::text,true);
 p1:=public.save_patrol_point(a,si,null,null,'F05-1','Gate','',32.5,-117,500);
 select code into q from public.patrol_print_codes(a,si,array[p1]);perform set_config('hp.q1',q::text,true);
 p2:=public.save_patrol_point(a,si,null,null,'F05-2','Warehouse','',null,null,null);
 r:=public.save_patrol_route(a,si,post,null,null,'F05 route',60,array[p1,p2]);select revision_id into v from public.list_patrol_routes(a,si) where route_id=r;
 perform public.set_patrol_route_enabled(a,si,r,v,true);
 perform set_config('hp.patrolroute',r::text,true);perform set_config('hp.patrolrev',v::text,true);perform set_config('hp.patrolrun',gen_random_uuid()::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
do $$
declare a uuid:=current_setting('hp.a')::uuid;s uuid:=current_setting('hp.shift')::uuid;n uuid:=current_setting('hp.second_shift')::uuid;
begin
 perform public.submit_attendance_operation(a,s,'in',gen_random_uuid(),clock_timestamp(),true);
 perform public.start_patrol_run(a,s,current_setting('hp.patrolroute')::uuid,current_setting('hp.patrolrev')::uuid,current_setting('hp.patrolrun')::uuid);
 perform public.sync_patrol_visit(a,current_setting('hp.patrolrun')::uuid,1,current_setting('hp.q1')::uuid,gen_random_uuid(),32.50024,-117.00024,7,clock_timestamp(),false);
 perform public.append_logbook_entry(a,s,gen_random_uuid(),'routine','Synthetic master log');
 perform public.register_visitor_entry(a,s,gen_random_uuid(),'Synthetic visitor','other');
 perform public.report_incident(a,s,gen_random_uuid(),'access','high','Synthetic incident','Synthetic incident description');
end $$;



-- One operation, four read surfaces, explicit role/scope matrix.
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
select set_config('hp.grant',public.grant_client_portal(current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000091','portal-a@example.test')::text,true);
do $$
declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;
 actor text;r record;j jsonb;can_read boolean;
begin
 foreach actor in array array['091','092','093','094','095','096','097','098'] loop
  perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000'||actor,true);
  can_read:=actor in ('091','095','096');
  begin
   select * into strict r from public.monitoring_overview(a,si,0);
   if not can_read then raise exception 'Unexpected overview access: %',actor;end if;
   if r.confirmed_on_shift is distinct from 1::bigint or r.active_patrols is distinct from 1::bigint or r.present_visitors is distinct from 1::bigint or r.open_incidents is distinct from 1::bigint then raise exception 'Inconsistent overview: %',to_jsonb(r);end if;
  exception when insufficient_privilege then if can_read then raise;end if;end;
  begin
   select * into strict r from public.monitoring_locations(a,si,0);
   if not can_read then raise exception 'Unexpected location access: %',actor;end if;
   if r.sample_state is distinct from 'recent' or r.latitude is distinct from 32.500::numeric then raise exception 'Location mismatch';end if;
  exception when insufficient_privilege then if can_read then raise;end if;end;
  begin
   j:=public.monitoring_statistics(a,si,7);
   if not can_read then raise exception 'Unexpected statistics access: %',actor;end if;
   if j->'alerts'->>'high_incidents' is distinct from '1' or (select sum((x->>'patrol_in_progress')::int) from jsonb_array_elements(j->'daily') x) is distinct from 1::bigint then raise exception 'Statistics mismatch: %',j;end if;
  exception when insufficient_privilege then if can_read then raise;end if;end;
  begin
   select * into strict r from public.client_portal_overview(current_setting('hp.grant')::uuid,0);
   if actor<>'097' then raise exception 'Unexpected portal access: %',actor;end if;
   if r.site_id is distinct from si or r.confirmed_now is distinct from 1::bigint or r.open_incidents is distinct from 1::bigint or r.present_visitors is distinct from 1::bigint then raise exception 'Portal mismatch: %',to_jsonb(r);end if;
  exception when insufficient_privilege then if actor='097' then raise;end if;end;
 end loop;
end $$;

-- Operator ends incomplete tour and checks out; all surfaces reflect the transition.
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
select public.finish_patrol_run(current_setting('hp.a')::uuid,current_setting('hp.patrolrun')::uuid,gen_random_uuid(),false);
select public.submit_attendance_operation(current_setting('hp.a')::uuid,current_setting('hp.shift')::uuid,'out',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;r record;j jsonb;
begin
 select * into strict r from public.monitoring_overview(a,si,0);
 if r.confirmed_on_shift is distinct from 0::bigint or r.active_patrols is distinct from 0::bigint then raise exception 'Stale overview';end if;
 if exists(select 1 from public.monitoring_locations(a,si,0)) then raise exception 'Location persisted after checkout';end if;
 j:=public.monitoring_statistics(a,si,7);
 if (select sum((x->>'patrol_incomplete')::int) from jsonb_array_elements(j->'daily') x) is distinct from 1::bigint then raise exception 'Incomplete tour missing';end if;
 begin perform public.monitoring_overview(a,current_setting('hp.other_site')::uuid,0);raise exception 'Unassigned scope';exception when insufficient_privilege then null;end;
 begin perform public.monitoring_statistics(a,current_setting('hp.bsite')::uuid,7);raise exception 'Foreign scope';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000097',true);
do $$ declare r record;begin
 select * into strict r from public.client_portal_overview(current_setting('hp.grant')::uuid,0);
 if r.confirmed_now is distinct from 0::bigint or r.incomplete_patrols_24h is distinct from 1::bigint then raise exception 'Stale portal';end if;
end $$;

-- Revoking the portal does not change supervisor access; disabling monitoring does not revive a grant.
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
select public.revoke_client_portal(current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000091',current_setting('hp.grant')::uuid);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
select count(*) from public.monitoring_overview(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,0);
reset role;
update public.organization_modules set enabled=false where organization_id=current_setting('hp.a')::uuid and module_key='monitoring';
set local role authenticated;
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;
begin
 begin perform public.monitoring_overview(a,si,0);raise exception 'Disabled overview';exception when insufficient_privilege then null;end;
 begin perform public.monitoring_locations(a,si,0);raise exception 'Disabled location';exception when insufficient_privilege then null;end;
 begin perform public.monitoring_statistics(a,si,7);raise exception 'Disabled statistics';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000097',true);
do $$ begin
 if exists(select 1 from public.my_client_portals(0)) then raise exception 'Revoked grant listed';end if;
 begin perform public.client_portal_overview(current_setting('hp.grant')::uuid,0);raise exception 'Revoked grant read';exception when insufficient_privilege then null;end;
end $$;
reset role;
rollback;
select 'F06.05 integrated pilot checks passed' as result;
