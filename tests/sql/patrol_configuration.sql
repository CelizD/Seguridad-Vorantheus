\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000091','patrol-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000092','patrol-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000093','patrol-guard@example.test',now()),
('00000000-0000-4000-8000-000000000094','patrol-admin@example.test',now()),
('00000000-0000-4000-8000-000000000095','patrol-supervisor@example.test',now());
set local role service_role;
select set_config('patrol.a',public.provision_organization('90000000-0000-4000-8000-000000000091','Patrol A','00000000-0000-4000-8000-000000000091')::text,true);
select set_config('patrol.b',public.provision_organization('90000000-0000-4000-8000-000000000092','Patrol B','00000000-0000-4000-8000-000000000092')::text,true);
reset role;
select set_config('patrol.site','92000000-0000-4000-8000-000000000091',true);
select set_config('patrol.other_site','92000000-0000-4000-8000-000000000092',true);
select set_config('patrol.bsite','92000000-0000-4000-8000-000000000093',true);
select set_config('patrol.post','93000000-0000-4000-8000-000000000091',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('patrol.a')::uuid,'00000000-0000-4000-8000-000000000093','guard'),
(current_setting('patrol.a')::uuid,'00000000-0000-4000-8000-000000000094','admin'),
(current_setting('patrol.a')::uuid,'00000000-0000-4000-8000-000000000095','supervisor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000091',current_setting('patrol.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000092',current_setting('patrol.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('patrol.site')::uuid,current_setting('patrol.a')::uuid,'91000000-0000-4000-8000-000000000091','Site A1'),
(current_setting('patrol.other_site')::uuid,current_setting('patrol.a')::uuid,'91000000-0000-4000-8000-000000000091','Site A2'),
(current_setting('patrol.bsite')::uuid,current_setting('patrol.b')::uuid,'91000000-0000-4000-8000-000000000092','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('patrol.post')::uuid,current_setting('patrol.a')::uuid,current_setting('patrol.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000000092',current_setting('patrol.a')::uuid,current_setting('patrol.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000000093',current_setting('patrol.b')::uuid,current_setting('patrol.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('patrol.a')::uuid,current_setting('patrol.site')::uuid,'00000000-0000-4000-8000-000000000095'),
(current_setting('patrol.a')::uuid,current_setting('patrol.site')::uuid,'00000000-0000-4000-8000-000000000093');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$
declare a uuid:=current_setting('patrol.a')::uuid;si uuid:=current_setting('patrol.site')::uuid;si2 uuid:=current_setting('patrol.other_site')::uuid;po uuid:=current_setting('patrol.post')::uuid;p1 uuid;p2 uuid;p3 uuid;r uuid;rev uuid;c1 uuid;c2 uuid;row_data record;
begin
 p1:=public.save_patrol_point(a,si,null,null,' p-01 ','Gate','Fictitious instruction',32.5,-117,50);
 p2:=public.save_patrol_point(a,si,null,null,'P-02','Warehouse','',null,null,null);
 p3:=public.save_patrol_point(a,si2,null,null,'P-01','Other site','',null,null,null);
 perform set_config('patrol.p1',p1::text,true);perform set_config('patrol.p2',p2::text,true);perform set_config('patrol.p3',p3::text,true);
 if (select point_code from public.list_patrol_points(a,si) where point_id=p1)<>'P-01' then raise exception 'Point normalization';end if;
 if (select latitude from public.list_patrol_points(a,si) where point_id=p1)<>32.5 then raise exception 'Manager location access';end if;
 if exists(select 1 from public.list_patrol_points(a,si) x where to_jsonb(x) ? 'code') then raise exception 'Raw QR in ordinary listing';end if;
 begin perform public.save_patrol_point(a,si,null,null,'P-01','Duplicate','',null,null,null);raise exception 'Duplicate site code';exception when unique_violation then null;end;
 begin perform public.save_patrol_point(a,si,null,null,'P-03','Bad GPS','',32.5,null,30);raise exception 'Partial GPS';exception when invalid_parameter_value then null;end;
 begin perform public.save_patrol_point(a,current_setting('patrol.bsite')::uuid,null,null,'P-03','Cross tenant','',null,null,null);raise exception 'Cross tenant point';exception when invalid_parameter_value then null;end;
 select code into c1 from public.patrol_print_codes(a,si,array[p1]);
 perform set_config('patrol.old_qr',c1::text,true);
 if (select status from public.check_patrol_point_code(a,c1))<>'valid' then raise exception 'Initial QR invalid';end if;
 if (select array_agg(point_id) from public.patrol_print_codes(a,si,array[p2,p1])) is distinct from array[p2,p1] then raise exception 'Print order changed';end if;
 begin perform public.patrol_print_codes(a,si,array[p1,p3]);raise exception 'Cross-site print';exception when invalid_parameter_value then null;end;
 begin perform public.patrol_print_codes(a,si,array[p1,p1]);raise exception 'Duplicate print selection';exception when invalid_parameter_value then null;end;
 perform public.rotate_patrol_point_code(a,si,p1,1);
 select code into c2 from public.patrol_print_codes(a,si,array[p1]);
 perform set_config('patrol.qr',c2::text,true);
 if c2=c1 or (select status from public.check_patrol_point_code(a,c1))<>'revoked' or (select status from public.check_patrol_point_code(a,c2))<>'valid' then raise exception 'Rotation failed';end if;
 begin perform public.save_patrol_point(a,si,p1,1,'P-01','Stale','',null,null,null);raise exception 'Stale point edit';exception when serialization_failure then null;end;
 perform public.save_patrol_point(a,si,p1,2,'P-01','Gate updated','',32.5,-117,50);
 if (select code from public.patrol_print_codes(a,si,array[p1]))<>c2 then raise exception 'Ordinary edit rotated QR';end if;
 begin perform public.save_patrol_route(a,si,po,null,null,'Bad route',60,array[p1,p1]);raise exception 'Duplicate step';exception when invalid_parameter_value then null;end;
 begin perform public.save_patrol_route(a,si,po,null,null,'Other site',60,array[p1,p3]);raise exception 'Cross-site step';exception when invalid_parameter_value then null;end;
 begin perform public.save_patrol_route(a,si,'93000000-0000-4000-8000-000000000092',null,null,'Other post',60,array[p1]);raise exception 'Cross-site post';exception when invalid_parameter_value then null;end;
 begin perform public.save_patrol_route(a,si,po,null,null,'Invalid interval',0,array[p1]);raise exception 'Bad interval';exception when invalid_parameter_value then null;end;
 r:=public.save_patrol_route(a,si,po,null,null,'Hourly',60,array[p2,p1]);
 select * into row_data from public.list_patrol_routes(a,si) where route_id=r;
 if row_data.enabled or row_data.version<>1 or row_data.point_ids is distinct from array[p2,p1] then raise exception 'Draft route/order';end if;
 rev:=row_data.revision_id;perform set_config('patrol.route',r::text,true);perform set_config('patrol.rev1',rev::text,true);
 perform public.set_patrol_route_enabled(a,si,r,rev,true);
 begin perform public.set_patrol_point_active(a,si,p1,3,false);raise exception 'Deactivated point on active route';exception when object_not_in_prerequisite_state then null;end;
 perform public.save_patrol_route(a,si,po,r,rev,'Updated hourly',45,array[p1,p2]);
 select * into row_data from public.list_patrol_routes(a,si) where route_id=r;
 if not row_data.enabled or row_data.version<>2 or row_data.point_ids is distinct from array[p1,p2] or row_data.interval_minutes<>45 then raise exception 'Revised route';end if;
 if (select point_ids from public.list_patrol_route_history(a,r) where version=1) is distinct from array[p2,p1] then raise exception 'Historical order overwritten';end if;
 begin perform public.save_patrol_route(a,si,po,r,rev,'Stale edit',60,array[p2]);raise exception 'Stale route edit';exception when serialization_failure then null;end;
 begin perform public.set_patrol_route_enabled(a,si,r,rev,false);raise exception 'Stale route state';exception when serialization_failure then null;end;
 perform public.set_patrol_route_enabled(a,si,r,row_data.revision_id,false);
 perform public.set_patrol_point_active(a,si,p1,3,false);
 if (select status from public.check_patrol_point_code(a,c2))<>'revoked' then raise exception 'Deactivation did not revoke';end if;
 begin perform public.patrol_print_codes(a,si,array[p1]);raise exception 'Inactive point printable';exception when invalid_parameter_value then null;end;
 begin perform public.set_patrol_route_enabled(a,si,r,row_data.revision_id,true);raise exception 'Enabled inactive route step';exception when object_not_in_prerequisite_state then null;end;
 perform public.set_patrol_point_active(a,si,p1,4,true);
 select code into c1 from public.patrol_print_codes(a,si,array[p1]);
 if c1=c2 or (select status from public.check_patrol_point_code(a,c2))<>'revoked' then raise exception 'Reactivation reused code';end if;
 perform set_config('patrol.qr',c1::text,true);
 perform public.set_patrol_route_enabled(a,si,r,row_data.revision_id,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000094',true);
do $$
begin
 if (select count(*) from public.list_patrol_points(current_setting('patrol.a')::uuid,null))<>3 then raise exception 'Admin read';end if;
 perform public.save_patrol_point(current_setting('patrol.a')::uuid,current_setting('patrol.other_site')::uuid,null,null,'P-02','Admin point','',null,null,null);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$
declare a uuid:=current_setting('patrol.a')::uuid;
begin
 if (select count(*) from public.list_patrol_points(a,null))<>2 or exists(select 1 from public.list_patrol_points(a,null) where latitude is not null or longitude is not null or radius_m is not null) then raise exception 'Supervisor scope or GPS leak';end if;
 if (select count(*) from public.list_patrol_route_history(a,current_setting('patrol.route')::uuid))<>2 then raise exception 'Supervisor revision read';end if;
 if (select status from public.check_patrol_point_code(a,current_setting('patrol.qr')::uuid))<>'valid' then raise exception 'Supervisor scoped verify';end if;
 begin perform public.patrol_print_codes(a,current_setting('patrol.site')::uuid,array[current_setting('patrol.p1')::uuid]);raise exception 'Supervisor raw QR print';exception when insufficient_privilege then null;end;
 begin perform public.rotate_patrol_point_code(a,current_setting('patrol.site')::uuid,current_setting('patrol.p1')::uuid,5);raise exception 'Supervisor rotate';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
do $$
begin
 begin perform public.list_patrol_points(current_setting('patrol.a')::uuid,null);raise exception 'Guard config read';exception when insufficient_privilege then null;end;
 begin perform public.check_patrol_point_code(current_setting('patrol.a')::uuid,current_setting('patrol.qr')::uuid);raise exception 'Guard unrestricted QR resolver';exception when insufficient_privilege then null;end;
 begin perform 1 from sv_private.patrol_point_codes;raise exception 'Direct token read';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000092',true);
do $$
declare b uuid:=current_setting('patrol.b')::uuid;
begin
 perform public.save_patrol_point(b,current_setting('patrol.bsite')::uuid,null,null,'P-01','Other tenant','',null,null,null);
 if exists(select 1 from public.check_patrol_point_code(b,current_setting('patrol.qr')::uuid)) or exists(select 1 from public.list_patrol_route_history(b,current_setting('patrol.route')::uuid)) then raise exception 'Tenant QR or history leak';end if;
 begin perform public.patrol_print_codes(b,current_setting('patrol.bsite')::uuid,array[current_setting('patrol.p1')::uuid]);raise exception 'Cross-tenant label';exception when invalid_parameter_value then null;end;
end $$;
reset role;
do $$
begin
 if (select count(*) from sv_private.patrol_route_revisions where route_id=current_setting('patrol.route')::uuid)<>2 then raise exception 'History lost';end if;
 if exists(select 1 from sv_private.audit_events where entity_type like 'patrol_%' and (details ? 'code' or details ? 'latitude' or details ? 'longitude' or details ? 'instructions' or details::text like '%'||current_setting('patrol.qr')||'%')) then raise exception 'Audit leaked QR/location';end if;
 if not exists(select 1 from sv_private.audit_events where entity_type='patrol_route_revisions') then raise exception 'Revision audit missing';end if;
end $$;
set local role anon;
do $$begin begin perform public.list_patrol_points(current_setting('patrol.a')::uuid,null);raise exception 'Anonymous point read';exception when insufficient_privilege then null;end;end $$;
reset role;
rollback;
select 'F03.01 points, QR lifecycle, scoped print and route history passed' as result;
