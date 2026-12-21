\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000001191','pfollow-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000001192','pfollow-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000001193','pfollow-guard@example.test',now()),
('00000000-0000-4000-8000-000000001194','pfollow-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000001195','pfollow-supervisor@example.test',now());
set local role service_role;
select set_config('visitors.a',public.provision_organization('90000000-0000-4000-8000-000000001191','Patrol A','00000000-0000-4000-8000-000000001191')::text,true);
select set_config('visitors.b',public.provision_organization('90000000-0000-4000-8000-000000001192','Patrol B','00000000-0000-4000-8000-000000001192')::text,true);
reset role;
select set_config('visitors.site','92000000-0000-4000-8000-000000001191',true);
select set_config('visitors.other_site','92000000-0000-4000-8000-000000001192',true);
select set_config('visitors.bsite','92000000-0000-4000-8000-000000001193',true);
select set_config('visitors.post','93000000-0000-4000-8000-000000001191',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000001193','guard'),
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000001194','guard'),
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000001195','supervisor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000001191',current_setting('visitors.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000001192',current_setting('visitors.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('visitors.site')::uuid,current_setting('visitors.a')::uuid,'91000000-0000-4000-8000-000000001191','Site A1'),
(current_setting('visitors.other_site')::uuid,current_setting('visitors.a')::uuid,'91000000-0000-4000-8000-000000001191','Site A2'),
(current_setting('visitors.bsite')::uuid,current_setting('visitors.b')::uuid,'91000000-0000-4000-8000-000000001192','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('visitors.post')::uuid,current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000001192',current_setting('visitors.a')::uuid,current_setting('visitors.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000001193',current_setting('visitors.b')::uuid,current_setting('visitors.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000001195'),
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000001193'),
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000001194');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001191',true);
reset role;
insert into public.posts(id,organization_id,site_id,name) values('93000000-0000-4000-8000-000000001194',current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'Other entrance');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001191',true);
do $$
declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;p uuid:=current_setting('visitors.post')::uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');k uuid:=gen_random_uuid();i uuid;j uuid;o uuid;c uuid;n uuid;rec jsonb;actor uuid:='00000000-0000-4000-8000-000000001193';
begin
 perform public.upsert_personnel_profile(a,actor,'VEH-93','Guard fictitious');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('vi.shift',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);
 actor:='00000000-0000-4000-8000-000000001194';perform public.upsert_personnel_profile(a,actor,'VEH-94','Other guard');perform public.set_personnel_post(a,actor,'93000000-0000-4000-8000-000000001194',true);
 perform set_config('vi.other_shift',public.schedule_work_shift(a,actor,'93000000-0000-4000-8000-000000001194',t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);

 actor:='00000000-0000-4000-8000-000000001195';perform public.upsert_personnel_profile(a,actor,'VEH-95','Supervisor synthetic');perform public.set_personnel_post(a,actor,p,true);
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
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001193',true);
select public.submit_attendance_operation(current_setting('visitors.a')::uuid,current_setting('vi.shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001194',true);
select public.submit_attendance_operation(current_setting('visitors.a')::uuid,current_setting('vi.other_shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001195',true);
select public.submit_attendance_operation(current_setting('visitors.a')::uuid,current_setting('vi.relief')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001193',true);
select set_config('vh.visit',public.confirm_visitor_arrival(current_setting('visitors.a')::uuid,current_setting('vi.shift')::uuid,current_setting('vh.inv')::uuid,gen_random_uuid(),true)::text,true);
select set_config('vh.manual',public.register_visitor_entry(current_setting('visitors.a')::uuid,current_setting('vi.shift')::uuid,gen_random_uuid(),'Manual synthetic','meeting')::text,true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001194',true);
select set_config('vh.other_visit',public.register_visitor_entry(current_setting('visitors.a')::uuid,current_setting('vi.other_shift')::uuid,gen_random_uuid(),'Other post synthetic','meeting')::text,true);
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001191',true);
update public.organization_modules set enabled=true where organization_id=current_setting('visitors.a')::uuid and module_key='panic_drills';
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001193',true);
select set_config('pd.drill',public.record_panic_drill(current_setting('visitors.a')::uuid,current_setting('vi.shift')::uuid,gen_random_uuid(),'simulation',true)->>'drill_id',true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001195',true);
select set_config('pd.self',public.record_panic_drill(current_setting('visitors.a')::uuid,current_setting('vi.relief')::uuid,gen_random_uuid(),'simulation',true)->>'drill_id',true);
reset role;
insert into auth.users(id,email,email_confirmed_at) values('00000000-0000-4000-8000-000000001196','pfollow-monitor@example.test',now());
insert into public.organization_members(organization_id,user_id,role) values(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000001196','monitor');
insert into public.site_assignments(organization_id,site_id,user_id) values(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000001196');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001191',true);
select public.transition_panic_drill(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('pd.drill')::uuid,gen_random_uuid(),'pending','acknowledged',null,'simulation',true);
select public.transition_panic_drill(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('pd.self')::uuid,gen_random_uuid(),'pending','acknowledged',null,'simulation',true);
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001194',true);
select set_config('pd.pending',public.record_panic_drill(current_setting('visitors.a')::uuid,current_setting('vi.other_shift')::uuid,gen_random_uuid(),'simulation',true)->>'drill_id',true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001196',true);
select public.record_panic_drill_followup(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('pd.drill')::uuid,gen_random_uuid(),'requested','supervisor','training_gap','simulation',true);
select set_config('pr.from',((clock_timestamp() at time zone 'UTC')::date-1)::text,true);
select set_config('pr.until',((clock_timestamp() at time zone 'UTC')::date+2)::text,true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;f date:=current_setting('pr.from')::date;u date:=current_setting('pr.until')::date;r jsonb;
begin
 r:=public.report_panic_drills(a,si,f,u,null,'all',0);
 if r->'summary'->>'pending_review'<>'1' or r->'summary'->>'reviewed'<>'0' or r->'summary'->'avg_review_seconds'<>'null'::jsonb then raise exception 'Pending review metrics';end if;
 begin perform public.export_panic_drill_metrics(a,si,f,u);raise exception 'Monitor export';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001195',true);
select public.record_panic_drill_followup(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('pd.drill')::uuid,gen_random_uuid(),'reviewed','supervisor','requires_followup','simulation',true);
select public.transition_panic_drill(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('pd.drill')::uuid,gen_random_uuid(),'acknowledged','closed','needs_review','simulation',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;f date:=current_setting('pr.from')::date;u date:=current_setting('pr.until')::date;r jsonb;s jsonb;
begin
 r:=public.report_panic_drills(a,si,f,u,null,'all',0);s:=r->'summary';
 if s-array['avg_ack_seconds','avg_close_seconds','avg_review_seconds']<>jsonb_build_object('total',3,'pending',1,'open_acknowledged',1,'closed',1,'recognized',2,'escalated',1,'pending_review',0,'reviewed',1,'completed',0,'needs_review',1,'requires_followup',1,'matching',3) or jsonb_array_length(r->'rows')<>3 then raise exception 'Wrong report totals %',s;end if;
 if (s->>'avg_ack_seconds')::bigint<0 or s->>'avg_ack_seconds' is null or s->>'avg_close_seconds' is null or s->>'avg_review_seconds' is null then raise exception 'Duration metrics';end if;
 if not exists(select 1 from jsonb_array_elements(r->'rows') x where x->>'drill_id'=current_setting('pd.drill') and x->>'state'='closed' and x->>'review_result'='requires_followup' and x->>'outcome'='needs_review') then raise exception 'Followup history lost';end if;
 if exists(select 1 from jsonb_array_elements(r->'rows') x where (x-array['drill_id','post_id','recorded_at','acknowledged_at','closed_at','outcome','escalated_at','escalation_target','escalation_reason','reviewed_at','review_result','state'])<>'{}'::jsonb) or r::text like '%00000000-0000-4000-8000-000000001193%' or r::text like '%'||current_setting('vi.shift')||'%' then raise exception 'Unexpected identifiers';end if;
 r:=public.report_panic_drills(a,si,f,u,null,'closed',0);
 if r->'summary'->>'total'<>'3' or r->'summary'->>'matching'<>'1' or jsonb_array_length(r->'rows')<>1 then raise exception 'State filter';end if;
 r:=public.report_panic_drills(a,si,f,u,'93000000-0000-4000-8000-000000001194','all',0);
 if r->'summary'->>'total'<>'1' or r->'rows'->0->>'drill_id'<>current_setting('pd.pending') or r->'summary'->'avg_ack_seconds'<>'null'::jsonb then raise exception 'Post filter';end if;
 r:=public.report_panic_drills(a,si,u,u+1,null,'all',0);
 if r->'summary'->>'total'<>'0' or r->'summary'->'avg_ack_seconds'<>'null'::jsonb or jsonb_array_length(r->'rows')<>0 then raise exception 'Empty range';end if;
 if jsonb_array_length(public.report_panic_drills(a,si,f,u,null,'all',3)->'rows')<>0 then raise exception 'Pagination';end if;
 begin perform public.report_panic_drills(a,current_setting('visitors.other_site')::uuid,f,u,null,'all',0);raise exception 'Unassigned site';exception when insufficient_privilege then null;end;
 begin perform public.report_panic_drills(a,si,f,u,'93000000-0000-4000-8000-000000001192','all',0);raise exception 'Wrong post';exception when insufficient_privilege then null;end;
 begin perform public.report_panic_drills(a,si,f,f+32,null,'all',0);raise exception 'Unbounded period';exception when invalid_parameter_value then null;end;
 begin perform public.report_panic_drills(a,si,f,u,null,'live',0);raise exception 'Live state';exception when invalid_parameter_value then null;end;
 begin perform public.export_panic_drill_metrics(a,si,f,u);raise exception 'Supervisor export';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001193',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;f date:=current_setting('pr.from')::date;u date:=current_setting('pr.until')::date;
begin
 begin perform public.report_panic_drills(a,si,f,u,null,'all',0);raise exception 'Guard history';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001192',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;f date:=current_setting('pr.from')::date;u date:=current_setting('pr.until')::date;
begin
 begin perform public.report_panic_drills(a,si,f,u,null,'all',0);raise exception 'Foreign report';exception when insufficient_privilege then null;end;
 begin perform public.export_panic_drill_metrics(a,si,f,u);raise exception 'Foreign export';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001191',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;f date:=current_setting('pr.from')::date;u date:=current_setting('pr.until')::date;r jsonb;s jsonb;
begin
 r:=public.export_panic_drill_metrics(a,si,f,u);s:=r->'summary';
 if r->>'format'<>'vorantheus-panic-drill-metrics-v1' or r->>'mode'<>'simulation' or r->>'dispatch'<>'not_supported'
 or r-array['format','mode','dispatch','organization_id','site_id','from','until','as_of','summary']<>'{}'::jsonb
 or s<>jsonb_build_object('total',3,'pending',1,'open_acknowledged',1,'closed',1,'recognized',2,'escalated',1,'pending_review',0,'reviewed',1,'completed',0,'needs_review',1,'requires_followup',1,'avg_ack_seconds',null,'avg_close_seconds',null,'avg_review_seconds',null) then raise exception 'Unexpected export shape %',r;end if;
 if r::text like '%'||current_setting('pd.drill')||'%' or r::text like '%'||current_setting('vi.shift')||'%' then raise exception 'Individual identifier exported';end if;
 begin perform public.export_panic_drill_metrics(a,si,f,f+32);raise exception 'Oversized period export';exception when invalid_parameter_value then null;end;
 update public.organization_modules set enabled=false where organization_id=a and module_key='panic_drills';
 begin perform public.report_panic_drills(a,si,f,u,null,'all',0);raise exception 'Disabled report';exception when insufficient_privilege then null;end;
 begin perform public.export_panic_drill_metrics(a,si,f,u);raise exception 'Disabled export';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;f text;r text;
begin
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='panic_drill_metrics' and action='export')<>1 or not exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='panic_drill_metrics' and details->>'total'='3' and details->>'mode'='simulation' and (details-array['site_id','from','until','total','mode'])='{}'::jsonb) then raise exception 'Aggregate export audit';end if;
 foreach r in array array['anon','authenticated','service_role'] loop
  if has_function_privilege(r,'sv_private.panic_drill_report(uuid,uuid,date,date,uuid,text,integer,integer)','EXECUTE') then raise exception 'Private helper grant';end if;
 end loop;
 foreach f in array array['report_panic_drills(uuid,uuid,date,date,uuid,text,integer)','export_panic_drill_metrics(uuid,uuid,date,date)'] loop
  if not has_function_privilege('authenticated','public.'||f,'EXECUTE') or has_function_privilege('anon','public.'||f,'EXECUTE') or has_function_privilege('service_role','public.'||f,'EXECUTE') then raise exception 'RPC grant %',f;end if;
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) setting(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
 end loop;
end $$;
rollback;
select 'F13.04 simulation history, metrics and aggregate privacy passed' as result;
