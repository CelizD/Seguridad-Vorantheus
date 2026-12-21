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
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;d uuid:=current_setting('pd.drill')::uuid;k uuid:=gen_random_uuid();r jsonb;
begin
 begin perform public.record_panic_drill_followup(a,si,d,k,'requested','supervisor','coordination','simulation',true);raise exception 'Unacknowledged escalation';exception when object_not_in_prerequisite_state then null;end;
 perform public.transition_panic_drill(a,si,d,gen_random_uuid(),'pending','acknowledged',null,'simulation',true);
 perform public.transition_panic_drill(a,si,current_setting('pd.self')::uuid,gen_random_uuid(),'pending','acknowledged',null,'simulation',true);
 if not exists(select 1 from public.list_panic_drill_followups(a,si,'acknowledged',0) where drill_id=d and can_escalate and can_close and not can_review) then raise exception 'Initial followup state';end if;
 begin perform public.record_panic_drill_followup(a,si,d,k,'requested','external','coordination','simulation',true);raise exception 'External target';exception when invalid_parameter_value then null;end;
 begin perform public.record_panic_drill_followup(a,si,d,k,'requested','supervisor','coordination','live',true);raise exception 'Live mode';exception when invalid_parameter_value then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001193',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;d uuid:=current_setting('pd.drill')::uuid;
begin
 begin perform public.list_panic_drill_followups(a,si,'all',0);raise exception 'Guard reads queue';exception when insufficient_privilege then null;end;
 begin perform public.record_panic_drill_followup(a,si,d,gen_random_uuid(),'requested','supervisor','training_gap','simulation',true);raise exception 'Guard escalates';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001195',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;
begin
 begin perform public.record_panic_drill_followup(a,si,current_setting('pd.self')::uuid,gen_random_uuid(),'requested','administration','coordination','simulation',true);raise exception 'Self escalation';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001192',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;d uuid:=current_setting('pd.drill')::uuid;
begin
 begin perform public.list_panic_drill_followups(a,si,'all',0);raise exception 'Foreign read';exception when insufficient_privilege then null;end;
 begin perform public.record_panic_drill_followup(a,si,d,gen_random_uuid(),'requested','supervisor','coordination','simulation',true);raise exception 'Foreign escalation';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001196',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;d uuid:=current_setting('pd.drill')::uuid;k uuid:=gen_random_uuid();r jsonb;
begin
 begin perform public.record_panic_drill_followup(a,current_setting('visitors.other_site')::uuid,d,k,'requested','supervisor','coordination','simulation',true);raise exception 'Other site';exception when insufficient_privilege then null;end;
 begin perform public.record_panic_drill_followup(a,si,d,k,'requested','supervisor','coordination','simulation',false);raise exception 'No confirmation';exception when invalid_parameter_value then null;end;
 begin
  r:=public.record_panic_drill_followup(a,si,d,k,'requested','supervisor','training_gap','simulation',true);
  if r->>'dispatch' is distinct from 'not_supported' or r->>'stage' is distinct from 'requested' then raise exception 'Unsafe receipt';end if;
  raise exception 'Force rollback' using errcode='P1330';
 exception when sqlstate 'P1330' then null;end;
 if not exists(select 1 from public.list_panic_drill_followups(a,si,'acknowledged',0) where drill_id=d and can_escalate and escalated_at is null) then raise exception 'Rollback left escalation';end if;
 perform set_config('pf.request',k::text,true);
end $$;
reset role;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;
begin
 if exists(select 1 from sv_private.panic_drill_followups where organization_id=a) or exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='panic_drill' and action in ('escalated','escalation_reviewed')) then raise exception 'Rollback leaked event or audit';end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001196',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;d uuid:=current_setting('pd.drill')::uuid;k uuid:=current_setting('pf.request')::uuid;r jsonb;
begin
 r:=public.record_panic_drill_followup(a,si,d,k,'requested','supervisor','training_gap','simulation',true);
 if r is distinct from public.record_panic_drill_followup(a,si,d,k,'requested','supervisor','training_gap','simulation',true) then raise exception 'Idempotency mismatch';end if;
 begin perform public.record_panic_drill_followup(a,si,d,k,'requested','supervisor','coordination','simulation',true);raise exception 'Changed detail';exception when invalid_parameter_value then null;end;
 begin perform public.record_panic_drill_followup(a,si,d,gen_random_uuid(),'requested','administration','coordination','simulation',true);raise exception 'Repeated escalation';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.record_panic_drill_followup(a,si,d,gen_random_uuid(),'reviewed','supervisor','verified','simulation',true);raise exception 'Wrong reviewer role';exception when insufficient_privilege then null;end;
 if not exists(select 1 from public.list_panic_drill_followups(a,si,'acknowledged',0) where drill_id=d and escalated_at>=acknowledged_at and not can_close and not can_escalate and not can_review) then raise exception 'Pending escalation state';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001191',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;d uuid:=current_setting('pd.drill')::uuid;
begin
 begin perform public.transition_panic_drill(a,si,d,gen_random_uuid(),'acknowledged','closed','needs_review','simulation',true);raise exception 'Old RPC bypassed pending escalation';exception when object_not_in_prerequisite_state then null;end;
 begin
  perform public.record_panic_drill_followup(a,si,current_setting('pd.self')::uuid,gen_random_uuid(),'requested','administration','coordination','simulation',true);
  begin perform public.record_panic_drill_followup(a,si,current_setting('pd.self')::uuid,gen_random_uuid(),'reviewed','administration','verified','simulation',true);raise exception 'Self review';exception when insufficient_privilege then null;end;
  raise exception 'Rollback secondary scenario' using errcode='P1331';
 exception when sqlstate 'P1331' then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001195',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;d uuid:=current_setting('pd.drill')::uuid;k uuid:=gen_random_uuid();r jsonb;
begin
 if not exists(select 1 from public.list_panic_drill_followups(a,si,'acknowledged',0) where drill_id=d and can_review and not can_close) then raise exception 'Reviewer not eligible';end if;
 r:=public.record_panic_drill_followup(a,si,d,k,'reviewed','supervisor','requires_followup','simulation',true);
 if r is distinct from public.record_panic_drill_followup(a,si,d,k,'reviewed','supervisor','requires_followup','simulation',true) then raise exception 'Review replay';end if;
 begin perform public.transition_panic_drill(a,si,d,gen_random_uuid(),'acknowledged','closed','completed','simulation',true);raise exception 'Followup falsely completed';exception when object_not_in_prerequisite_state then null;end;
 perform public.transition_panic_drill(a,si,d,gen_random_uuid(),'acknowledged','closed','needs_review','simulation',true);
 if not exists(select 1 from public.list_panic_drill_followups(a,si,'closed',0) where drill_id=d and reviewed_at>=escalated_at and closed_at>=reviewed_at and review_result='requires_followup' and outcome='needs_review' and not can_close) then raise exception 'Incorrect closed followup';end if;
 begin perform public.record_panic_drill_followup(a,si,d,gen_random_uuid(),'requested','administration','coordination','simulation',true);raise exception 'Escalation after closure';exception when object_not_in_prerequisite_state then null;end;
end $$;
reset role;
delete from public.site_assignments where organization_id=current_setting('visitors.a')::uuid and site_id=current_setting('visitors.site')::uuid and user_id='00000000-0000-4000-8000-000000001196';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001196',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;
begin
 begin perform public.list_panic_drill_followups(a,si,'all',0);raise exception 'Revoked site read';exception when insufficient_privilege then null;end;
 begin perform public.record_panic_drill_followup(a,si,current_setting('pd.drill')::uuid,current_setting('pf.request')::uuid,'requested','supervisor','training_gap','simulation',true);raise exception 'Revoked replay';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001191',true);
update public.organization_modules set enabled=false where organization_id=current_setting('visitors.a')::uuid and module_key='panic_drills';
do $$ declare a uuid:=current_setting('visitors.a')::uuid;si uuid:=current_setting('visitors.site')::uuid;
begin
 begin perform public.list_panic_drill_followups(a,si,'all',0);raise exception 'Disabled queue';exception when insufficient_privilege then null;end;
 begin perform public.record_panic_drill_followup(a,si,current_setting('pd.self')::uuid,gen_random_uuid(),'requested','administration','coordination','simulation',true);raise exception 'Disabled escalation';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;d uuid:=current_setting('pd.drill')::uuid;r text;f text;t text;priv text;
begin
 if (select count(*) from sv_private.panic_drill_followups where organization_id=a)<>2 or (select count(*) from sv_private.audit_events where organization_id=a and entity_type='panic_drill' and action in ('escalated','escalation_reviewed'))<>2 then raise exception 'Duplicate followups or audit';end if;
 if not exists(select 1 from sv_private.panic_drill_followups v join sv_private.panic_drill_followups q on q.id=v.request_event_id and q.drill_id=v.drill_id and q.target=v.target where v.drill_id=d and v.stage='reviewed' and v.actor_user_id<>q.actor_user_id) then raise exception 'Missing independent review receipt';end if;
 begin update sv_private.panic_drill_followups set detail='verified' where drill_id=d and stage='reviewed';raise exception 'Mutable review';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.panic_drill_followups where drill_id=d and stage='reviewed';raise exception 'Deleted review';exception when object_not_in_prerequisite_state then null;end;
 begin
  insert into sv_private.panic_drill_followups(organization_id,drill_id,actor_user_id,request_id,stage,target,detail,ack_event_id,request_event_id)
  values(a,current_setting('pd.self')::uuid,'00000000-0000-4000-8000-000000001191',gen_random_uuid(),'reviewed','supervisor','verified',(select id from sv_private.panic_drill_events where drill_id=current_setting('pd.self')::uuid and kind='acknowledged'),(select id from sv_private.panic_drill_followups where drill_id=d and stage='requested'));
  raise exception 'Cross-drill review receipt';
 exception when foreign_key_violation then null;end;
 foreach t in array array['panic_drill_followups','panic_drill_workflow_locks'] loop
  if not exists(select 1 from pg_class where oid=to_regclass('sv_private.'||t) and relrowsecurity) then raise exception 'Missing RLS %',t;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   foreach priv in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
    if has_table_privilege(r,'sv_private.'||t,priv) then raise exception 'Direct grant';end if;
   end loop;
   if has_any_column_privilege(r,'sv_private.'||t,'SELECT,INSERT,UPDATE,REFERENCES') or has_function_privilege(r,'sv_private.bump_panic_drill_workflow(uuid,uuid)','EXECUTE') then raise exception 'Unexpected grant';end if;
  end loop;
 end loop;
 foreach f in array array['list_panic_drill_followups(uuid,uuid,text,integer)','record_panic_drill_followup(uuid,uuid,uuid,uuid,text,text,text,text,boolean)'] loop
  if not has_function_privilege('authenticated','public.'||f,'EXECUTE') or has_function_privilege('anon','public.'||f,'EXECUTE') or has_function_privilege('service_role','public.'||f,'EXECUTE') then raise exception 'RPC grant %',f;end if;
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) setting(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
 end loop;
end $$;
rollback;
select 'F13.03 simulated followups, scope and closure integrity passed' as result;
