\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000091','hp-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000092','hp-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000093','hp-guard@example.test',now()),
('00000000-0000-4000-8000-000000000094','hp-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000095','hp-supervisor@example.test',now()),
('00000000-0000-4000-8000-000000000096','hp-monitor@example.test',now());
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
('91000000-0000-4000-8000-000000000092',current_setting('hp.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('hp.site')::uuid,current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000091','Site A1'),
(current_setting('hp.other_site')::uuid,current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000091','Site A2'),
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
 perform set_config('hp.patrolroute',r::text,true);perform set_config('hp.patrolrev',v::text,true);
 r:=public.save_patrol_route(a,si,post,null,null,'Second statistics route',60,array[p1,p2]);select revision_id into v from public.list_patrol_routes(a,si) where route_id=r;
 perform public.set_patrol_route_enabled(a,si,r,v,true);
perform set_config('hp.patrolrun',gen_random_uuid()::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
do $$
declare a uuid:=current_setting('hp.a')::uuid;s uuid:=current_setting('hp.shift')::uuid;n uuid:=current_setting('hp.second_shift')::uuid;
begin
 perform public.submit_attendance_operation(a,s,'in',gen_random_uuid(),clock_timestamp(),true);
 perform public.start_patrol_run(a,s,current_setting('hp.patrolroute')::uuid,current_setting('hp.patrolrev')::uuid,current_setting('hp.patrolrun')::uuid);
 perform public.append_logbook_entry(a,s,gen_random_uuid(),'routine','Synthetic master log');
 perform public.register_visitor_entry(a,s,gen_random_uuid(),'Synthetic visitor','other');
 perform public.report_incident(a,s,gen_random_uuid(),'access','high','Synthetic incident','Synthetic incident description');
end $$;


-- Source and organization gates; a live, in-progress run is not in the denominator.
do $$ begin
 begin perform public.get_indicator_values(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,7);raise exception 'Guard can read indicators';exception when insufficient_privilege then null;end;
 begin perform public.get_indicator_dashboard(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,7);raise exception 'Guard can read dashboard';exception when insufficient_privilege then null;end;
 begin perform public.get_indicator_report(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,7);raise exception 'Guard can read report';exception when insufficient_privilege then null;end;
 begin perform public.export_indicator_report(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,7);raise exception 'Guard export';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;s uuid:=current_setting('hp.site')::uuid;
begin
 begin perform public.get_indicator_values(a,s,7);raise exception 'Disabled module';exception when insufficient_privilege then null;end;
 begin perform public.get_indicator_dashboard(a,s,7);raise exception 'Disabled dashboard';exception when insufficient_privilege then null;end;
 begin perform public.get_indicator_report(a,s,7);raise exception 'Disabled report';exception when insufficient_privilege then null;end;
 begin perform public.export_indicator_report(a,s,7);raise exception 'Disabled export';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key in ('indicators','monitoring');
 update public.organization_modules set enabled=false where organization_id=a and module_key='equipment';
end $$;
do $$ declare a uuid:=current_setting('hp.a')::uuid;s uuid:=current_setting('hp.site')::uuid;j jsonb;
begin
 j:=public.get_indicator_values(a,s,7);
 if j->>'days'<>'7' or (j->>'to_day')::date-(j->>'from_day')::date<>6 or jsonb_array_length(j->'rows')<>3 then raise exception 'Window/contract %',j;end if;
 if not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'metric_key'='patrol_completion_pct' and x->>'status'='no_data' and x->'value'='null' and x->>'denominator'='0') then raise exception 'In-progress patrol counted %',j;end if;
 if not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'metric_key'='coverage_gap_posts' and x->>'status'='no_data' and x->'value'='null') then raise exception 'Unconfigured coverage %',j;end if;
 if not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'metric_key'='maintenance_open_count' and x->>'status'='source_disabled' and x->'value'='null' and x->'numerator'='null') then raise exception 'Disabled maintenance %',j;end if;
 if (select count(*) from jsonb_object_keys(j))<>5 or exists(select 1 from jsonb_array_elements(j->'rows') x where (select count(*) from jsonb_object_keys(x))<>10 or x ?| array['user_id','site_id','organization_id','post_id','asset_id','run_id']) then raise exception 'Private projection';end if;
 begin perform public.get_indicator_values(a,s,null);raise exception 'Null window';exception when invalid_parameter_value then null;end;
 begin perform public.get_indicator_values(a,s,31);raise exception 'Unbounded window';exception when invalid_parameter_value then null;end;
 begin perform public.get_indicator_dashboard(a,s,31);raise exception 'Unbounded dashboard';exception when invalid_parameter_value then null;end;
 begin perform public.get_indicator_dashboard(a,current_setting('hp.bsite')::uuid,7);raise exception 'Foreign dashboard site';exception when insufficient_privilege then null;end;
 begin perform public.get_indicator_dashboard(current_setting('hp.b')::uuid,current_setting('hp.bsite')::uuid,7);raise exception 'Foreign dashboard tenant';exception when insufficient_privilege then null;end;
 begin perform public.get_indicator_report(a,current_setting('hp.bsite')::uuid,7);raise exception 'Foreign report site';exception when insufficient_privilege then null;end;
 begin perform public.export_indicator_report(current_setting('hp.b')::uuid,current_setting('hp.bsite')::uuid,7);raise exception 'Foreign export tenant';exception when insufficient_privilege then null;end;
 begin perform public.export_indicator_report(a,s,31);raise exception 'Unbounded export';exception when invalid_parameter_value then null;end;
 j:=public.get_indicator_dashboard(a,s,7);
 if jsonb_array_length(j->'patrol_daily')<>7 or exists(select 1 from jsonb_array_elements(j->'patrol_daily') x where x->>'status'<>'no_data' or x->'value'<>'null' or x->>'denominator'<>'0') then raise exception 'In-progress daily projection %',j;end if;
 begin perform public.get_indicator_values(a,s,0);raise exception 'Zero window';exception when invalid_parameter_value then null;end;
 begin perform public.get_indicator_values(a,current_setting('hp.bsite')::uuid,7);raise exception 'Foreign site';exception when insufficient_privilege then null;end;
 begin perform public.get_indicator_values(current_setting('hp.b')::uuid,current_setting('hp.bsite')::uuid,7);raise exception 'Foreign tenant';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key='equipment';
 perform public.set_coverage_target(a,s,current_setting('hp.post')::uuid,3);
 perform public.set_coverage_target(a,current_setting('hp.other_site')::uuid,'93000000-0000-4000-8000-000000000092',10);
end $$;
do $$ declare a uuid:=current_setting('hp.a')::uuid;s uuid:=current_setting('hp.site')::uuid;j jsonb;asset uuid;other_asset uuid;
begin
 j:=public.get_indicator_values(a,s,7);
 if not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'metric_key'='coverage_gap_posts' and x->>'status'='ok' and x->>'value'='1' and x->>'denominator'='1') then raise exception 'Coverage gap/scope %',j;end if;
 if not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'metric_key'='maintenance_open_count' and x->>'status'='ok' and x->>'value'='0') then raise exception 'Enabled empty maintenance %',j;end if;
 asset:=public.register_equipment(a,s,'KPI-1','Synthetic radio','radio');
 other_asset:=public.register_equipment(a,current_setting('hp.other_site')::uuid,'KPI-2','Other site radio','radio');
 perform set_config('kpi.asset',asset::text,true);
 perform set_config('kpi.maintenance',public.open_equipment_maintenance(a,asset,gen_random_uuid(),'preventive')::text,true);
 perform public.open_equipment_maintenance(a,other_asset,gen_random_uuid(),'preventive');
 perform public.set_coverage_target(a,s,current_setting('hp.post')::uuid,1);
end $$;
do $$ declare j jsonb:=public.get_indicator_values(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,30);
begin
 if not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'metric_key'='coverage_gap_posts' and x->>'status'='ok' and x->>'value'='0' and x->>'denominator'='1') then raise exception 'Zero coverage gap %',j;end if;
 if not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'metric_key'='maintenance_open_count' and x->>'value'='1') then raise exception 'Open maintenance scope %',j;end if;
end $$;
select public.complete_equipment_maintenance(current_setting('hp.a')::uuid,current_setting('kpi.asset')::uuid,current_setting('kpi.maintenance')::uuid,'good');
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
select public.finish_patrol_run(current_setting('hp.a')::uuid,current_setting('hp.patrolrun')::uuid,gen_random_uuid(),false);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$ declare j jsonb:=public.get_indicator_values(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,7);
begin
 if not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'metric_key'='patrol_completion_pct' and x->>'status'='ok' and (x->>'value')::numeric=0 and x->>'denominator'='1') then raise exception 'Actual zero instead of no data %',j;end if;
 if not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'metric_key'='maintenance_open_count' and x->>'value'='0') then raise exception 'Closed maintenance excluded %',j;end if;
end $$;
-- Disposable synthetic cohorts: copy valid scoped references, vary timestamps only to test UTC boundaries.
reset role;
insert into sv_private.patrol_runs(id,organization_id,shift_id,user_id,site_id,post_id,route_id,revision_id,route_name,route_version,interval_minutes,site_name,post_name,time_zone,started_at,status,closed_at,close_request)
select gen_random_uuid(),r.organization_id,r.shift_id,r.user_id,r.site_id,r.post_id,r.route_id,r.revision_id,r.route_name,r.route_version,r.interval_minutes,r.site_name,r.post_name,r.time_zone,
 t.start_at,'completed',t.start_at+interval '1 minute',gen_random_uuid()
from sv_private.patrol_runs r cross join (select ((statement_timestamp() at time zone 'UTC')::date-n)::timestamp at time zone 'UTC' start_at from (values (6),(6),(7),(30),(-1)) v(n)) t
where r.id=current_setting('hp.patrolrun')::uuid;
update public.organization_members set role='admin' where organization_id=current_setting('hp.a')::uuid and user_id='00000000-0000-4000-8000-000000000094';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000094',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;s uuid:=current_setting('hp.site')::uuid;j jsonb;
begin
 j:=public.get_indicator_values(a,s,7);
 if not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'metric_key'='patrol_completion_pct' and (x->>'value')::numeric=66.67 and x->>'numerator'='2' and x->>'denominator'='3') then raise exception '7-day inclusive boundary and rounding %',j;end if;
 j:=public.get_indicator_values(a,s,30);
 if not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'metric_key'='patrol_completion_pct' and (x->>'value')::numeric=75 and x->>'numerator'='3' and x->>'denominator'='4') or (j->>'to_day')::date-(j->>'from_day')::date<>29 then raise exception '30-day scope %',j;end if;
 -- F17.03: period summary and all days derive from the same bounded cohort, not a mean of days.
 j:=public.get_indicator_dashboard(a,s,7);
 if j->'snapshot' is distinct from public.get_indicator_values(a,s,7) or (select count(*) from jsonb_object_keys(j))<>2 or jsonb_array_length(j->'patrol_daily')<>7 then raise exception 'Inconsistent dashboard summary %',j;end if;
 if exists(select 1 from jsonb_array_elements(j->'patrol_daily') with ordinality x(item,n) where (x.item->>'day')::date<>(j#>>'{snapshot,from_day}')::date+(n-1)::integer or (select count(*) from jsonb_object_keys(x.item))<>5) then raise exception 'Daily order/projection %',j;end if;
 if j#>>'{patrol_daily,0,numerator}'<>'2' or j#>>'{patrol_daily,0,denominator}'<>'2' or (j#>>'{patrol_daily,0,value}')::numeric<>100
 or j#>>'{patrol_daily,6,status}'<>'ok' or (j#>>'{patrol_daily,6,value}')::numeric<>0 or j#>>'{patrol_daily,6,denominator}'<>'1'
 or j#>>'{patrol_daily,1,status}'<>'no_data' or j#>'{patrol_daily,1,value}'<>'null'::jsonb then raise exception 'Daily boundary or zero/no-data %',j;end if;
 if (select sum((x->>'numerator')::bigint) from jsonb_array_elements(j->'patrol_daily') x)<>2
 or (select sum((x->>'denominator')::bigint) from jsonb_array_elements(j->'patrol_daily') x)<>3 then raise exception 'Daily totals %',j;end if;
 j:=public.get_indicator_dashboard(a,s,30);
 if jsonb_array_length(j->'patrol_daily')<>30 or (select sum((x->>'numerator')::bigint) from jsonb_array_elements(j->'patrol_daily') x)<>3
 or (select sum((x->>'denominator')::bigint) from jsonb_array_elements(j->'patrol_daily') x)<>4 then raise exception '30-day daily scope %',j;end if;
 j:=public.get_indicator_dashboard(a,current_setting('hp.other_site')::uuid,7);
 if exists(select 1 from jsonb_array_elements(j->'patrol_daily') x where x->>'status'<>'no_data' or x->>'numerator'<>'0') then raise exception 'Other site leaked daily data %',j;end if;
 j:=public.get_indicator_values(a,current_setting('hp.other_site')::uuid,7);
 if not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'metric_key'='patrol_completion_pct' and x->>'status'='no_data') then raise exception 'Other site leaked patrols %',j;end if;
 -- F17.04: same authorized aggregate report for preview and download; no daily rows or small cells.
 j:=public.get_indicator_report(a,s,7);
 if (select count(*) from jsonb_object_keys(j))<>9 or j->>'format'<>'vorantheus-indicator-report-v1' or j->>'privacy_threshold'<>'5' or j->>'site_id'<>s::text or j->>'organization_id'<>a::text
 or jsonb_array_length(j->'rows')<>3 or j ?| array['patrol_daily','snapshot','actor_user_id'] then raise exception 'Report scope/shape %',j;end if;
 if (select count(*) from jsonb_array_elements(j->'rows') x where x->>'status'='suppressed' and x->'value'='null' and x->'numerator'='null' and x->'denominator'='null')<>2 then raise exception 'Small cells leak %',j;end if;
 if not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'metric_key'='maintenance_open_count' and x->>'status'='ok' and x->>'value'='0') then raise exception 'Zero lost %',j;end if;
 if exists(select 1 from jsonb_array_elements(j->'rows') x where (select count(*) from jsonb_object_keys(x))<>10 or x ?| array['user_id','post_id','asset_id','run_id']) then raise exception 'Row privacy %',j;end if;
 begin perform public.export_indicator_report(a,s,7);raise exception 'Rollback export' using errcode='P1704';exception when sqlstate 'P1704' then null;end;
 if j is distinct from public.export_indicator_report(a,s,7) then raise exception 'Export projection differs';end if;
 j:=public.get_indicator_report(a,current_setting('hp.other_site')::uuid,30);
 if not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'metric_key'='patrol_completion_pct' and x->>'status'='no_data' and x->'numerator'='null' and x->'denominator'='null') then raise exception 'No data projection %',j;end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000096',true);
do $$ begin
 begin perform public.get_indicator_values(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,7);raise exception 'Monitor got indicator';exception when insufficient_privilege then null;end;
 begin perform public.get_indicator_dashboard(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,7);raise exception 'Monitor got dashboard';exception when insufficient_privilege then null;end;
 begin perform public.get_indicator_report(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,7);raise exception 'Monitor report';exception when insufficient_privilege then null;end;
 begin perform public.export_indicator_report(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,7);raise exception 'Monitor export';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
update public.organization_modules set enabled=false where organization_id=current_setting('hp.a')::uuid and module_key='monitoring';
do $$ declare j jsonb:=public.get_indicator_values(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,7);
begin
 if (select count(*) from jsonb_array_elements(j->'rows') x where x->>'status'='source_disabled' and x->'value'='null' and x->'numerator'='null' and x->'denominator'='null')<>2 then raise exception 'Revoked source leak %',j;end if;
 j:=public.get_indicator_dashboard(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,7);
 if j->'patrol_daily' is distinct from '[]'::jsonb then raise exception 'Disabled source daily leak %',j;end if;
 j:=public.export_indicator_report(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,30);
 if (select count(*) from jsonb_array_elements(j->'rows') x where x->>'status'='source_disabled' and x->'numerator'='null' and x->'denominator'='null' and x->'value'='null')<>2 then raise exception 'Disabled source export %',j;end if;
end $$;
update public.organization_modules set enabled=false where organization_id=current_setting('hp.a')::uuid and module_key='indicators';
do $$ begin
 begin perform public.get_indicator_values(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,7);raise exception 'Revoked indicator';exception when insufficient_privilege then null;end;
 begin perform public.get_indicator_dashboard(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,7);raise exception 'Revoked dashboard';exception when insufficient_privilege then null;end;
 begin perform public.get_indicator_report(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,7);raise exception 'Revoked report';exception when insufficient_privilege then null;end;
 begin perform public.export_indicator_report(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,7);raise exception 'Revoked export';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare r text;v record;j jsonb;
begin
 -- Explicit threshold boundary cases, including complement and all related fields.
 for v in select * from (values ('patrol_completion_pct',0,4,'suppressed'),('patrol_completion_pct',0,5,'ok'),('patrol_completion_pct',5,5,'ok'),('patrol_completion_pct',5,9,'suppressed'),('patrol_completion_pct',4,10,'suppressed'),('patrol_completion_pct',5,10,'ok'),
 ('coverage_gap_posts',0,4,'suppressed'),('coverage_gap_posts',0,5,'ok'),('coverage_gap_posts',6,10,'suppressed'),('coverage_gap_posts',5,10,'ok'),
 ('maintenance_open_count',0,null,'ok'),('maintenance_open_count',4,null,'suppressed'),('maintenance_open_count',5,null,'ok')) as c(k,n,d,expected) loop
  j:=sv_private.project_indicator_report_row(jsonb_build_object('metric_key',v.k,'status','ok','numerator',v.n,'denominator',v.d,'value',v.n));
  if j->>'status' is distinct from v.expected or (v.expected='suppressed' and (j->'value'<>'null' or j->'numerator'<>'null' or j->'denominator'<>'null'))
   or (v.expected='ok' and (j->>'numerator')::integer is distinct from v.n) then raise exception 'Privacy threshold % %',v,j;end if;
 end loop;
 if (select count(*) from sv_private.audit_events where entity_type='indicator_report' and action='export')<>2
 or exists(select 1 from sv_private.audit_events e where entity_type='indicator_report' and ((select count(*) from jsonb_object_keys(e.details))<>6 or e.details ?| array['value','numerator','denominator','rows','patrol_daily'])) then raise exception 'Export audit or privacy';end if;
 foreach r in array array['anon','authenticated','service_role'] loop
  if has_function_privilege(r,'public.get_indicator_values(uuid,uuid,integer)','EXECUTE') is distinct from (r='authenticated') then raise exception 'RPC privileges';end if;
  if has_function_privilege(r,'public.get_indicator_dashboard(uuid,uuid,integer)','EXECUTE') is distinct from (r='authenticated') or has_function_privilege(r,'sv_private.calculate_indicator_dashboard(uuid,uuid,integer)','EXECUTE') then raise exception 'Dashboard/Helper privileges';end if;
  if has_function_privilege(r,'public.get_indicator_report(uuid,uuid,integer)','EXECUTE') is distinct from (r='authenticated') or has_function_privilege(r,'public.export_indicator_report(uuid,uuid,integer)','EXECUTE') is distinct from (r='authenticated') or has_function_privilege(r,'sv_private.indicator_report(uuid,uuid,integer)','EXECUTE') or has_function_privilege(r,'sv_private.project_indicator_report_row(jsonb)','EXECUTE') then raise exception 'Report RPC privileges';end if;
 end loop;
 if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.get_indicator_values(uuid,uuid,integer)') and p.prosecdef and p.provolatile='s' and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened';end if;
 if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.get_indicator_dashboard(uuid,uuid,integer)') and p.prosecdef and p.provolatile='s' and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'Dashboard RPC not hardened';end if;
 if (select count(*) from pg_proc p where p.oid in (to_regprocedure('public.get_indicator_report(uuid,uuid,integer)'),to_regprocedure('public.export_indicator_report(uuid,uuid,integer)')) and p.prosecdef and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')=''))<>2 then raise exception 'Report RPC not hardened';end if;
 if exists(select 1 from sv_private.integration_drafts) or exists(select 1 from sv_private.automation_simulations) then raise exception 'Unexpected operational effects';end if;
end $$;
rollback;
select 'F17.02/03/04 UTC windows, privacy, export audit, daily totals, permissions and source isolation passed' as result;
