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
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;other uuid:=current_setting('visitors.other_site')::uuid;
 c uuid;d uuid;e uuid;z uuid;i uuid;v uuid;asset uuid;req uuid:=gen_random_uuid();
begin
 update public.organization_modules set enabled=true where organization_id=a and module_key in ('automation','monitoring','forms','equipment');
 c:=public.create_automation_rule(a,s,gen_random_uuid(),'COV','coverage_gap',3,'review_preview','simulation');
 d:=public.create_automation_rule(a,s,gen_random_uuid(),'FORM','form_pending_minutes',60,'notice_preview','simulation');
 e:=public.create_automation_rule(a,s,gen_random_uuid(),'MAINT','maintenance_open_minutes',60,'notice_preview','simulation');
 z:=public.create_automation_rule(a,other,gen_random_uuid(),'COV','coverage_gap',1,'review_preview','simulation');
 if not exists(select 1 from public.evaluate_automation_rule(a,other,z,gen_random_uuid()) where status='no_data' and examined_count=0 and matched_count=0 and effect='none') then raise exception 'Empty coverage';end if;
 perform public.set_coverage_target(a,s,current_setting('visitors.post')::uuid,3);
 perform public.set_coverage_target(a,other,'93000000-0000-4000-8000-000000000992',10);
 if not exists(select 1 from public.evaluate_automation_rule(a,s,c,req) where status='matched' and examined_count=1 and matched_count=1 and effect='none') then raise exception 'Coverage match/scope';end if;
 if (select run_id from public.evaluate_automation_rule(a,s,c,req)) is distinct from (select run_id from public.evaluate_automation_rule(a,s,c,req)) then raise exception 'Replay';end if;
 begin perform public.evaluate_automation_rule(a,s,d,req);raise exception 'Conflict accepted';exception when unique_violation then null;end;
 begin perform public.evaluate_automation_rule(a,other,c,gen_random_uuid());raise exception 'Wrong site accepted';exception when insufficient_privilege then null;end;
 begin perform public.evaluate_automation_rule(a,s,c,null);raise exception 'Missing request accepted';exception when invalid_parameter_value then null;end;
 update public.organization_modules set enabled=false where organization_id=a and module_key='monitoring';
 begin perform public.evaluate_automation_rule(a,s,c,req);raise exception 'Disabled source accepted';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key='monitoring';
 perform public.set_coverage_target(a,s,current_setting('visitors.post')::uuid,2);
 if not exists(select 1 from public.evaluate_automation_rule(a,s,c,gen_random_uuid()) where status='not_matched' and examined_count=1 and matched_count=0) then raise exception 'Coverage non-match';end if;
 if not exists(select 1 from public.evaluate_automation_rule(a,s,c,req) where status='matched') then raise exception 'Replay changed with source';end if;
 i:=public.create_form_template(a,s,'DIST','Distribution','[{"key":"name","label":"Name","type":"text","required":true,"min":2,"max":8}]'::jsonb);
 v:=(public.get_form_template(a,s,i,1)->>'version_id')::uuid;
 perform public.publish_form_template(a,s,i,0);
 asset:=public.register_equipment(a,s,'EQ-1','Radio','radio');
 perform set_config('auto.c',c::text,true);perform set_config('auto.d',d::text,true);perform set_config('auto.e',e::text,true);
 perform set_config('auto.template',i::text,true);perform set_config('auto.version',v::text,true);perform set_config('auto.asset',asset::text,true);
end $$;
reset role;
insert into sv_private.form_assignments(id,organization_id,site_id,template_id,version_id,assigned_to,assigned_by,assigned_at,cancelled_at,cancelled_by)
select gen_random_uuid(),current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('auto.template')::uuid,current_setting('auto.version')::uuid,
'00000000-0000-4000-8000-000000000993'::uuid,'00000000-0000-4000-8000-000000000991'::uuid,clock_timestamp()-make_interval(mins=>x.age),
case when x.cancelled then clock_timestamp() end,case when x.cancelled then '00000000-0000-4000-8000-000000000991'::uuid end
from (values(120,false),(5,false),(120,true)) x(age,cancelled);
insert into sv_private.equipment_maintenance(organization_id,site_id,asset_id,request_id,kind,opened_at,opened_by,completed_at,completed_by,result_condition)
select current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('auto.asset')::uuid,gen_random_uuid(),'preventive',clock_timestamp()-interval '2 hours','00000000-0000-4000-8000-000000000991'::uuid,
case when x.closed then clock_timestamp() end,case when x.closed then '00000000-0000-4000-8000-000000000991'::uuid end,case when x.closed then 'good' end
from (values(true),(false)) x(closed);
set local role authenticated;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;c uuid:=current_setting('auto.c')::uuid;d uuid:=current_setting('auto.d')::uuid;e uuid:=current_setting('auto.e')::uuid;
begin
 if not exists(select 1 from public.evaluate_automation_rule(a,s,d,gen_random_uuid()) where status='matched' and examined_count=2 and matched_count=1) then raise exception 'Form count';end if;
 if not exists(select 1 from public.evaluate_automation_rule(a,s,e,gen_random_uuid()) where status='matched' and examined_count=1 and matched_count=1) then raise exception 'Maintenance count';end if;
 begin perform public.evaluate_automation_rule(a,s,e,gen_random_uuid());raise exception 'Rollback' using errcode='P1502';exception when sqlstate 'P1502' then null;end;
 perform public.archive_automation_rule(a,s,c);
 begin perform public.evaluate_automation_rule(a,s,c,gen_random_uuid());raise exception 'Archived evaluated';exception when insufficient_privilege then null;end;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000993',true);
 begin perform public.evaluate_automation_rule(a,s,d,gen_random_uuid());raise exception 'Guard evaluated';exception when insufficient_privilege then null;end;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000995',true);
 begin perform public.evaluate_automation_rule(a,s,d,gen_random_uuid());raise exception 'Supervisor evaluated';exception when insufficient_privilege then null;end;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000992',true);
 begin perform public.evaluate_automation_rule(a,s,d,gen_random_uuid());raise exception 'Cross tenant evaluated';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare r text;v_id uuid;
begin
 if (select count(*) from sv_private.automation_simulations)<>5 or (select count(*) from sv_private.audit_events where entity_type='automation_simulation')<>5 then raise exception 'Incorrect simulation/audit count';end if;
 if (select count(*) from sv_private.form_assignments)<>3 or (select count(*) from sv_private.equipment_maintenance)<>2 or exists(select 1 from sv_private.form_responses) then raise exception 'Source altered';end if;
 if exists(select 1 from sv_private.communication_messages) or exists(select 1 from sv_private.communication_read_receipts) then raise exception 'Unexpected operation';end if;
 select x.id into v_id from sv_private.automation_simulations x limit 1;
 begin update sv_private.automation_simulations x set matched_count=0 where x.id=v_id;raise exception 'Mutable run';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.automation_simulations x where x.id=v_id;raise exception 'Deleted run';exception when object_not_in_prerequisite_state then null;end;
 foreach r in array array['anon','authenticated','service_role'] loop
  if has_table_privilege(r,'sv_private.automation_simulations','SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') or has_any_column_privilege(r,'sv_private.automation_simulations','SELECT,INSERT,UPDATE,REFERENCES') then raise exception 'Direct grant %',r;end if;
  if has_function_privilege(r,'public.evaluate_automation_rule(uuid,uuid,uuid,uuid)','EXECUTE') is distinct from (r='authenticated') then raise exception 'RPC grant %',r;end if;
 end loop;
end $$;
rollback;
select 'F15.02 manual simulations: coverage, forms, maintenance, privacy and no operational effects passed' as result;
