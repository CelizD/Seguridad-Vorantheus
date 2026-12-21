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
declare a uuid:=current_setting('hp.a')::uuid;g uuid:='00000000-0000-4000-8000-000000000093';post uuid:=current_setting('hp.post')::uuid;si uuid:=current_setting('hp.site')::uuid;p1 uuid;p2 uuid;r uuid;v uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');
begin
 perform public.upsert_personnel_profile(a,g,'HP-93','Guard Fictitious');
 perform public.set_personnel_post(a,g,post,true);
 perform set_config('hp.shift',public.schedule_work_shift(a,g,post,t-interval '30 minutes',t+interval '1 hour','UTC',5)::text,true);
 g:='00000000-0000-4000-8000-000000000094';
 perform public.upsert_personnel_profile(a,g,'HP-94','Second Guard');perform public.set_personnel_post(a,g,post,true);
 perform set_config('hp.second_shift',public.schedule_work_shift(a,g,post,t-interval '10 minutes',t+interval '2 hours','UTC',5)::text,true);
 p1:=public.save_patrol_point(a,si,null,null,'F05-1','Gate','',null,null,null);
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
 perform public.append_logbook_entry(a,s,gen_random_uuid(),'routine','Synthetic master log');
 perform public.register_visitor_entry(a,s,gen_random_uuid(),'Synthetic visitor','other');
 perform public.report_incident(a,s,gen_random_uuid(),'access','medium','Synthetic incident','Synthetic incident description');
end $$;


-- Guard cannot grant, even to an existing verified account.
do $$ begin
 begin perform public.grant_client_portal(current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000091','portal-a@example.test');raise exception 'Guard granted client access';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$
declare a uuid:=current_setting('hp.a')::uuid;c uuid:='91000000-0000-4000-8000-000000000091';g uuid;
begin
 begin perform public.grant_client_portal(a,'91000000-0000-4000-8000-000000000092','portal-a@example.test');raise exception 'Other tenant client grant';exception when insufficient_privilege then null;end;
 begin perform public.grant_client_portal(a,c,'portal-unverified@example.test');raise exception 'Unverified account granted';exception when invalid_parameter_value then null;end;
 g:=public.grant_client_portal(a,c,' PORTAL-A@EXAMPLE.TEST ');
 if public.grant_client_portal(a,c,'portal-a@example.test') is distinct from g then raise exception 'Grant not idempotent';end if;
 if (select count(*) from public.list_client_portal_grants(a,c,0))<>1 then raise exception 'Owner list incorrect';end if;
 perform set_config('hp.grant',g::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000092',true);
select set_config('hp.foreign_grant',public.grant_client_portal(current_setting('hp.b')::uuid,'91000000-0000-4000-8000-000000000092','hp-owner-b@example.test')::text,true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000097',true);
do $$
declare g uuid:=current_setting('hp.grant')::uuid;r record;
begin
 if (select count(*) from public.my_client_portals(0))<>1 then raise exception 'Wrong grant count';end if;
 if exists(select 1 from public.organizations) or exists(select 1 from public.clients) or exists(select 1 from public.sites) then raise exception 'Portal expanded internal RLS';end if;
 select * into strict r from public.client_portal_overview(g,0);
 if r.site_id is distinct from current_setting('hp.site')::uuid or r.posts<>1 or r.scheduled_now<>2 or r.confirmed_now<>1 or r.completed_patrols_24h<>0 or r.incomplete_patrols_24h<>0 or r.open_incidents<>1 or r.present_visitors<>1 then raise exception 'Incorrect client stats: %',to_jsonb(r);end if;
 if exists(select 1 from public.client_portal_overview(g,50)) then raise exception 'Unexpected next site page';end if;
 begin perform public.client_portal_overview(current_setting('hp.foreign_grant')::uuid,0);raise exception 'Other grant read';exception when insufficient_privilege then null;end;
 begin perform public.monitoring_overview(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,0);raise exception 'Client internal monitoring';exception when insufficient_privilege then null;end;
 begin perform public.monitoring_locations(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,0);raise exception 'Client location read';exception when insufficient_privilege then null;end;
 begin perform public.list_client_portal_grants(current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000091',0);raise exception 'Client grant listing';exception when insufficient_privilege then null;end;
 begin perform 1 from sv_private.client_portal_grants;raise exception 'Direct grant read';exception when insufficient_privilege then null;end;
 begin perform public.client_portal_overview(g,1);raise exception 'Bad offset';exception when invalid_parameter_value then null;end;
end $$;
reset role;
update public.organization_modules set enabled=false where organization_id=current_setting('hp.a')::uuid and module_key='visitors';
set local role authenticated;
do $$ begin
 if (select present_visitors from public.client_portal_overview(current_setting('hp.grant')::uuid,0)) is not null then raise exception 'Disabled visitor data';end if;
end $$;
reset role;
update public.organization_modules set enabled=false where organization_id=current_setting('hp.a')::uuid and module_key='client_portal';
set local role authenticated;
do $$ begin
 if exists(select 1 from public.my_client_portals(0)) then raise exception 'Disabled portal listed';end if;
 begin perform public.client_portal_overview(current_setting('hp.grant')::uuid,0);raise exception 'Disabled portal read';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$ begin
 if public.revoke_client_portal(current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000091',current_setting('hp.grant')::uuid) is distinct from true then raise exception 'Could not revoke disabled portal';end if;
 perform public.revoke_client_portal(current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000091',current_setting('hp.grant')::uuid);
end $$;
reset role;
update public.organization_modules set enabled=true where organization_id=current_setting('hp.a')::uuid and module_key='client_portal';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000097',true);
do $$ begin
 if exists(select 1 from public.my_client_portals(0)) then raise exception 'Revoked portal listed';end if;
 begin perform public.client_portal_overview(current_setting('hp.grant')::uuid,0);raise exception 'Revoked portal read';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ begin
 if (select count(*) from sv_private.audit_events a where a.entity_type='client_portal_grant' and a.entity_id=current_setting('hp.grant'))<>2 then raise exception 'Missing or duplicate grant audit';end if;
 if exists(select 1 from sv_private.audit_events a where a.entity_type='client_portal_grant' and a.details::text like '%@%') then raise exception 'Email in audit';end if;
end $$;
set local role anon;
do $$ begin
 begin perform public.my_client_portals(0);raise exception 'Anonymous portal access';exception when insufficient_privilege then null;end;
end $$;
reset role;
rollback;
select 'F06.03 client portal privacy checks passed' as result;
