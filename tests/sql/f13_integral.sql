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
-- Exercise all four blocks under one forced rollback; JWT changes are test-shim only.
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001194',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;s uuid:=current_setting('vi.other_shift')::uuid;k uuid:=gen_random_uuid();d uuid;f date:=(clock_timestamp() at time zone 'UTC')::date-1;u date:=f+3;r jsonb;
begin
 begin
  d:=(public.record_panic_drill(a,s,k,'simulation',true)->>'drill_id')::uuid;
  perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001196',true);
  perform public.transition_panic_drill(a,si,d,gen_random_uuid(),'pending','acknowledged',null,'simulation',true);
  perform public.record_panic_drill_followup(a,si,d,gen_random_uuid(),'requested','supervisor','training_gap','simulation',true);
  perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001195',true);
  perform public.record_panic_drill_followup(a,si,d,gen_random_uuid(),'reviewed','supervisor','verified','simulation',true);
  perform public.transition_panic_drill(a,si,d,gen_random_uuid(),'acknowledged','closed','completed','simulation',true);
  perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001191',true);
  r:=public.export_panic_drill_metrics(a,si,f,u);
  if r->'summary'->>'closed'<>'1' or r->'summary'->>'reviewed'<>'1' or r->>'dispatch'<>'not_supported' then raise exception 'Integral receipt mismatch';end if;
  raise exception 'Force whole workflow rollback' using errcode='P1350';
 exception when sqlstate 'P1350' then null;end;
 perform set_config('f13.request',k::text,true);
 perform set_config('f13.rolled',d::text,true);
end $$;
reset role;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;d uuid:=current_setting('f13.rolled')::uuid;
begin
 if exists(select 1 from sv_private.panic_drills where id=d) or exists(select 1 from sv_private.panic_drill_events where drill_id=d) or exists(select 1 from sv_private.panic_drill_followups where drill_id=d) or exists(select 1 from sv_private.panic_drill_workflow_locks where drill_id=d)
 or exists(select 1 from sv_private.audit_events where organization_id=a and (entity_id=d::text or entity_type='panic_drill_metrics')) then raise exception 'Rollback left simulation, events, workflow version or audit';end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001194',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('vi.other_shift')::uuid;k uuid:=current_setting('f13.request')::uuid;r jsonb;
begin
 r:=public.record_panic_drill(a,s,k,'simulation',true);
 if r is distinct from public.record_panic_drill(a,s,k,'simulation',true) or r->>'dispatch'<>'not_supported' then raise exception 'Replay receipt';end if;
 perform set_config('f13.drill',r->>'drill_id',true);
end $$;
reset role;
-- Even privileged internal inserts cannot bypass the structural invariants.
do $$ declare a uuid:=current_setting('visitors.a')::uuid;d uuid:=current_setting('f13.drill')::uuid;t timestamptz;
begin
 select recorded_at into t from sv_private.panic_drills where id=d;
 begin
  insert into sv_private.panic_drill_events(organization_id,drill_id,actor_user_id,request_id,kind)
  values(a,d,'00000000-0000-4000-8000-000000001194',gen_random_uuid(),'acknowledged');
  raise exception 'Direct self acknowledgement';
 exception when check_violation then null;end;
 begin
  insert into sv_private.panic_drill_events(organization_id,drill_id,actor_user_id,request_id,kind,recorded_at)
  values(a,d,'00000000-0000-4000-8000-000000001191',gen_random_uuid(),'acknowledged',t-interval '1 second');
  raise exception 'Direct backdated acknowledgement';
 exception when check_violation then null;end;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001191',true);
select public.transition_panic_drill(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('f13.drill')::uuid,gen_random_uuid(),'pending','acknowledged',null,'simulation',true);
select public.record_panic_drill_followup(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('f13.drill')::uuid,gen_random_uuid(),'requested','supervisor','coordination','simulation',true);
reset role;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;d uuid:=current_setting('f13.drill')::uuid;ack uuid;req uuid;t timestamptz;
begin
 select id into ack from sv_private.panic_drill_events where drill_id=d and kind='acknowledged';
 select id,recorded_at into req,t from sv_private.panic_drill_followups where drill_id=d and stage='requested';
 begin
  insert into sv_private.panic_drill_events(organization_id,drill_id,actor_user_id,request_id,kind,outcome,ack_event_id)
  values(a,d,'00000000-0000-4000-8000-000000001191',gen_random_uuid(),'closed','needs_review',ack);
  raise exception 'Direct close while review pending';
 exception when check_violation then null;end;
 begin
  insert into sv_private.panic_drill_followups(organization_id,drill_id,actor_user_id,request_id,stage,target,detail,ack_event_id,request_event_id)
  values(a,d,'00000000-0000-4000-8000-000000001191',gen_random_uuid(),'reviewed','supervisor','verified',ack,req);
  raise exception 'Direct requester self review';
 exception when check_violation then null;end;
 begin
  insert into sv_private.panic_drill_followups(organization_id,drill_id,actor_user_id,request_id,stage,target,detail,ack_event_id,request_event_id,recorded_at)
  values(a,d,'00000000-0000-4000-8000-000000001195',gen_random_uuid(),'reviewed','supervisor','verified',ack,req,t-interval '1 second');
  raise exception 'Direct backdated review';
 exception when check_violation then null;end;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001195',true);
select public.record_panic_drill_followup(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('f13.drill')::uuid,gen_random_uuid(),'reviewed','supervisor','requires_followup','simulation',true);
reset role;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;d uuid:=current_setting('f13.drill')::uuid;ack uuid;
begin
 select id into ack from sv_private.panic_drill_events where drill_id=d and kind='acknowledged';
 begin
  insert into sv_private.panic_drill_events(organization_id,drill_id,actor_user_id,request_id,kind,outcome,ack_event_id)
  values(a,d,'00000000-0000-4000-8000-000000001191',gen_random_uuid(),'closed','completed',ack);
  raise exception 'Direct falsely completed review';
 exception when check_violation then null;end;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001195',true);
select public.transition_panic_drill(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('f13.drill')::uuid,gen_random_uuid(),'acknowledged','closed','needs_review','simulation',true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001191',true);
select public.transition_panic_drill(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('pd.self')::uuid,gen_random_uuid(),'acknowledged','closed','completed','simulation',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;f date:=(clock_timestamp() at time zone 'UTC')::date-1;u date:=f+3;r jsonb;
begin
 r:=public.export_panic_drill_metrics(a,si,f,u);
 if r->'summary'->>'total'<>'3' or r->'summary'->>'closed'<>'2' or r->'summary'->>'needs_review'<>'1' or r->'summary'->>'requires_followup'<>'1' or r->'summary'->'avg_ack_seconds'<>'null'::jsonb or r ? 'rows' then raise exception 'Final aggregate mismatch';end if;
 if r::text like '%'||current_setting('f13.drill')||'%' or r::text like '%'||current_setting('vi.other_shift')||'%' then raise exception 'Private identifiers in aggregate';end if;
end $$;
reset role;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;d uuid:=current_setting('f13.drill')::uuid;c uuid:=current_setting('pd.self')::uuid;ack uuid;
begin
 select id into ack from sv_private.panic_drill_events where drill_id=c and kind='acknowledged';
 begin
  insert into sv_private.panic_drill_followups(organization_id,drill_id,actor_user_id,request_id,stage,target,detail,ack_event_id)
  values(a,c,'00000000-0000-4000-8000-000000001191',gen_random_uuid(),'requested','administration','coordination',ack);
  raise exception 'Direct escalation after close';
 exception when check_violation then null;end;
 if (select count(*) from sv_private.panic_drill_events where drill_id=d)<>2 or (select count(*) from sv_private.panic_drill_followups where drill_id=d)<>2
 or (select count(*) from sv_private.audit_events where organization_id=a and entity_type='panic_drill' and entity_id=d::text)<>5
 or (select count(*) from sv_private.audit_events where organization_id=a and entity_type='panic_drill_metrics' and action='export')<>1 then raise exception 'Integral event or audit count';end if;
end $$;
rollback;
select 'F13.05 integral rollback, structural guards and aggregate privacy passed' as result;
