\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000991','auto-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000992','auto-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000993','auto-guard@example.test',now()),
('00000000-0000-4000-8000-000000000994','auto-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000995','auto-supervisor@example.test',now());
set local role service_role;
select set_config('visitors.a',public.provision_organization('90000000-0000-4000-8000-000000000991','Automation A','00000000-0000-4000-8000-000000000991')::text,true);
select set_config('visitors.b',public.provision_organization('90000000-0000-4000-8000-000000000992','Automation B','00000000-0000-4000-8000-000000000992')::text,true);
reset role;
select set_config('visitors.site','92000000-0000-4000-8000-000000000991',true);
select set_config('visitors.other_site','92000000-0000-4000-8000-000000000992',true);
select set_config('visitors.bsite','92000000-0000-4000-8000-000000000993',true);
select set_config('visitors.post','93000000-0000-4000-8000-000000000991',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000000993','guard'),
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000000994','guard'),
(current_setting('visitors.a')::uuid,'00000000-0000-4000-8000-000000000995','supervisor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000991',current_setting('visitors.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000992',current_setting('visitors.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('visitors.site')::uuid,current_setting('visitors.a')::uuid,'91000000-0000-4000-8000-000000000991','Site A1'),
(current_setting('visitors.other_site')::uuid,current_setting('visitors.a')::uuid,'91000000-0000-4000-8000-000000000991','Site A2'),
(current_setting('visitors.bsite')::uuid,current_setting('visitors.b')::uuid,'91000000-0000-4000-8000-000000000992','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('visitors.post')::uuid,current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000000992',current_setting('visitors.a')::uuid,current_setting('visitors.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000000993',current_setting('visitors.b')::uuid,current_setting('visitors.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000000995'),
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000000993'),
(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'00000000-0000-4000-8000-000000000994');
update public.organization_members set role='admin' where organization_id=current_setting('visitors.a')::uuid and user_id='00000000-0000-4000-8000-000000000994';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;c uuid;k uuid:=gen_random_uuid();v uuid;rev uuid;d date;h jsonb;
begin
 update public.organization_modules set enabled=true where organization_id=a and module_key in ('automation','monitoring');
 c:=public.create_automation_rule(a,s,gen_random_uuid(),'TEST','coverage_gap',1,'notice_preview','simulation');
 perform public.set_coverage_target(a,s,current_setting('visitors.post')::uuid,1);
 begin perform public.evaluate_automation_rule(a,s,c,k);raise exception 'Rollback' using errcode='P1505';exception when sqlstate 'P1505' then null;end;
 select run_id,(evaluated_at at time zone 'UTC')::date into v,d from public.evaluate_automation_rule(a,s,c,k);
 if v is distinct from (select run_id from public.evaluate_automation_rule(a,s,c,k)) then raise exception 'Retry changed receipt';end if;
 if not exists(select 1 from public.list_automation_results(a,s,c,null) where run_id=v and status='matched' and decision is null) then raise exception 'Missing pending';end if;
 rev:=public.review_automation_result(a,s,c,v,gen_random_uuid(),'acknowledged');
 perform public.archive_automation_rule(a,s,c);
 h:=public.automation_history(a,s,d,d,null,null);
 if h#>>'{summary,total}'<>'1' or h#>>'{summary,acknowledged}'<>'1' or h#>>'{rows,0,effect}'<>'none' then raise exception 'History inconsistent';end if;
 begin perform public.evaluate_automation_rule(a,s,c,gen_random_uuid());raise exception 'Archived evaluated';exception when insufficient_privilege then null;end;
 perform set_config('f15.rule',c::text,true);perform set_config('f15.run',v::text,true);
 perform set_config('f15.open',public.create_automation_rule(a,s,gen_random_uuid(),'OPEN','coverage_gap',1,'review_preview','simulation')::text,true);
end $$;
reset role;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;c uuid:=current_setting('f15.rule')::uuid;u uuid:=current_setting('f15.open')::uuid;v uuid:=current_setting('f15.run')::uuid;actor uuid:='00000000-0000-4000-8000-000000000991';t timestamptz;i uuid;
begin
 select evaluated_at into t from sv_private.automation_simulations where id=v;
 if not exists(select 1 from sv_private.automation_rules where id=c and last_evaluated_at=t and archived_at>=t) then raise exception 'Watermark or chronology';end if;
 begin insert into sv_private.automation_simulations(organization_id,site_id,rule_id,actor_user_id,request_id,evaluated_at,examined_count,matched_count)
 values(a,s,c,actor,gen_random_uuid(),t,1,1);raise exception 'Archived insert';exception when object_not_in_prerequisite_state then null;end;
 begin insert into sv_private.automation_simulations(organization_id,site_id,rule_id,actor_user_id,request_id,evaluated_at,examined_count,matched_count)
 values(a,s,u,actor,gen_random_uuid(),t-interval '1 day',1,1);raise exception 'Before creation';exception when object_not_in_prerequisite_state then null;end;
 begin update sv_private.automation_rules set last_evaluated_at=clock_timestamp() where id=u;raise exception 'Direct watermark';exception when object_not_in_prerequisite_state then null;end;
 begin
  insert into sv_private.automation_simulations(organization_id,site_id,rule_id,actor_user_id,request_id,evaluated_at,examined_count,matched_count)
  values(a,s,u,actor,gen_random_uuid(),clock_timestamp()+interval '1 hour',1,1) returning id,evaluated_at into i,t;
  begin insert into sv_private.automation_reviews(organization_id,site_id,rule_id,run_id,actor_user_id,request_id,decision,reviewed_at)
  values(a,s,u,i,actor,gen_random_uuid(),'dismissed',t-interval '1 second');raise exception 'Retroactive review';exception when object_not_in_prerequisite_state then null;end;
  begin update sv_private.automation_rules set archived_at=t-interval '1 second',archived_by=actor where id=u;raise exception 'Retroactive archive';exception when object_not_in_prerequisite_state then null;end;
  raise exception 'Rollback synthetic' using errcode='P1506';
 exception when sqlstate 'P1506' then null;end;
 if (select count(*) from sv_private.automation_simulations)<>1 or (select count(*) from sv_private.automation_reviews)<>1
 or (select count(*) from sv_private.audit_events where entity_type='automation_simulation')<>1 or (select count(*) from sv_private.audit_events where entity_type='automation_review')<>1
 or exists(select 1 from sv_private.automation_rules where id=u and last_evaluated_at is not null) then raise exception 'Rollback/audit inconsistency';end if;
 if exists(select 1 from sv_private.communication_messages) or exists(select 1 from sv_private.communication_read_receipts)
 or exists(select 1 from sv_private.form_assignments) or exists(select 1 from sv_private.equipment_maintenance) or exists(select 1 from sv_private.panic_drills) then raise exception 'Unexpected operational effect';end if;
end $$;
rollback;
select 'F15.05 integral workflow, chronology, rollback and no effects passed' as result;
