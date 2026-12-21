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
update public.organization_modules set enabled=true where organization_id=current_setting('visitors.a')::uuid and module_key in ('automation','monitoring','forms');
update public.organization_modules set enabled=false where organization_id=current_setting('visitors.a')::uuid and module_key='equipment';
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000992',true);
update public.organization_modules set enabled=true where organization_id=current_setting('visitors.b')::uuid and module_key in ('automation','monitoring');
reset role;
-- Privileged synthetic rules predate their receipts. Never import data into production.
do $$ declare a uuid:=current_setting('visitors.a')::uuid;b uuid:=current_setting('visitors.b')::uuid;s uuid:=current_setting('visitors.site')::uuid;
 item record;v uuid;
begin
 for item in select * from (values
 ('c',a,s,'COV','coverage_gap'),('f',a,s,'FORM','form_pending_minutes'),('m',a,s,'MAINT','maintenance_open_minutes'),
 ('o',a,current_setting('visitors.other_site')::uuid,'COV','coverage_gap'),('b',b,current_setting('visitors.bsite')::uuid,'COV','coverage_gap')) q(k,org,site,code,event)
 loop
  insert into sv_private.automation_rules(organization_id,site_id,rule_code,event_kind,threshold,action_kind,created_at,created_by,request_id)
  values(item.org,item.site,item.code,item.event,1,'review_preview','2026-12-01T00:00:00Z',
  case when item.org=a then '00000000-0000-4000-8000-000000000991'::uuid else '00000000-0000-4000-8000-000000000992'::uuid end,gen_random_uuid()) returning id into v;
  perform set_config('history.'||item.k,v::text,true);
 end loop;
end $$;
-- Synthetic receipts at the same UTC instant exercise deterministic tie-breaking.
insert into sv_private.automation_simulations(organization_id,site_id,rule_id,actor_user_id,request_id,evaluated_at,examined_count,matched_count)
select current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('history.c')::uuid,'00000000-0000-4000-8000-000000000991'::uuid,gen_random_uuid(),'2026-12-20T00:00:00Z',
case when n%3=0 then 0 else 2 end,case when n%3=1 then 1 else 0 end from generate_series(1,52) n;
insert into sv_private.automation_simulations(organization_id,site_id,rule_id,actor_user_id,request_id,evaluated_at,examined_count,matched_count)
select current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('history.f')::uuid,'00000000-0000-4000-8000-000000000991'::uuid,gen_random_uuid(),'2026-12-20T23:59:59Z'::timestamptz,1,1
union all select current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('history.m')::uuid,'00000000-0000-4000-8000-000000000991'::uuid,gen_random_uuid(),'2026-12-20T12:00:00Z'::timestamptz,1,0
union all select current_setting('visitors.a')::uuid,current_setting('visitors.other_site')::uuid,current_setting('history.o')::uuid,'00000000-0000-4000-8000-000000000991'::uuid,gen_random_uuid(),'2026-12-20T12:00:00Z'::timestamptz,1,1
union all select current_setting('visitors.b')::uuid,current_setting('visitors.bsite')::uuid,current_setting('history.b')::uuid,'00000000-0000-4000-8000-000000000992'::uuid,gen_random_uuid(),'2026-12-20T12:00:00Z'::timestamptz,1,1
union all select current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('history.c')::uuid,'00000000-0000-4000-8000-000000000991'::uuid,gen_random_uuid(),'2026-12-21T00:00:00Z'::timestamptz,1,1
union all select current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('history.c')::uuid,'00000000-0000-4000-8000-000000000991'::uuid,gen_random_uuid(),'2026-12-19T23:59:59Z'::timestamptz,1,1;
insert into sv_private.automation_reviews(organization_id,site_id,rule_id,run_id,actor_user_id,request_id,decision,reviewed_at)
select x.organization_id,x.site_id,x.rule_id,x.id,x.actor_user_id,gen_random_uuid(),case when row_number() over(order by x.id)=1 then 'acknowledged' else 'dismissed' end,'2026-12-21T12:00:00Z'
from sv_private.automation_simulations x where x.rule_id=current_setting('history.c')::uuid and x.evaluated_at='2026-12-20T00:00:00Z' order by x.id limit 2;
select set_config('history.hidden',(select id::text from sv_private.automation_simulations where rule_id=current_setting('history.m')::uuid),true);
select set_config('history.other',(select id::text from sv_private.automation_simulations where rule_id=current_setting('history.o')::uuid),true);
select set_config('history.foreign',(select id::text from sv_private.automation_simulations where rule_id=current_setting('history.b')::uuid),true);
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
select public.archive_automation_rule(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('history.c')::uuid);
reset role;
set local timezone='America/Tijuana';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;v jsonb;w jsonb;cursor_id uuid;row_data jsonb;
begin
 v:=public.automation_history(a,s,'2026-12-20','2026-12-20',null,null);
 if v->'summary' is distinct from '{"total":53,"matched":19,"not_matched":17,"no_data":17,"pending":51,"acknowledged":1,"dismissed":1}'::jsonb then raise exception 'Incorrect summary %',v->'summary';end if;
 if jsonb_array_length(v->'rows')<>51 or v #>> '{rows,0,rule_code}'<>'FORM' then raise exception 'Incorrect first page';end if;
 cursor_id:=(v #>> '{rows,49,run_id}')::uuid;
 w:=public.automation_history(a,s,'2026-12-20','2026-12-20',null,cursor_id);
 if w->'summary' is distinct from v->'summary' or jsonb_array_length(w->'rows')<>3 then raise exception 'Summary changed with page';end if;
 if exists(select 1 from jsonb_array_elements(w->'rows') q join jsonb_array_elements(v->'rows') with ordinality p(entry,ordinal) on q->>'run_id'=p.entry->>'run_id' where p.ordinal<=50) then raise exception 'Duplicate page';end if;
 for row_data in select value from jsonb_array_elements(v->'rows') union all select value from jsonb_array_elements(w->'rows') loop
  if (select count(*) from jsonb_object_keys(row_data))<>12 or not row_data ?& array['run_id','rule_id','rule_code','event_kind','evaluated_at','examined_count','matched_count','status','mode','effect','decision','reviewed_at']
   or row_data->>'mode'<>'simulation' or row_data->>'effect'<>'none' then raise exception 'Unexpected private field';end if;
 end loop;
 if (public.automation_history(a,s,'2026-12-20','2026-12-20','coverage_gap',null)#>>'{summary,total}')::int<>52 then raise exception 'Coverage filter';end if;
 if (public.automation_history(a,s,'2026-12-20','2026-12-20','maintenance_open_minutes',null)#>>'{summary,total}')::int<>0 then raise exception 'Disabled source leak';end if;
 if (public.automation_history(a,s,'2026-12-21','2026-12-21',null,null)#>>'{summary,total}')::int<>1 then raise exception 'UTC boundary';end if;
 if public.automation_history(a,s,'2026-12-01','2026-12-01',null,null) is distinct from '{"summary":{"total":0,"matched":0,"not_matched":0,"no_data":0,"pending":0,"acknowledged":0,"dismissed":0},"rows":[]}'::jsonb then raise exception 'Empty range';end if;
 begin perform public.automation_history(a,s,'2026-12-01','2027-01-01',null,null);raise exception 'Range too large';exception when invalid_parameter_value then null;end;
 begin perform public.automation_history(a,s,'2026-12-21','2026-12-20',null,null);raise exception 'Reverse range';exception when invalid_parameter_value then null;end;
 begin perform public.automation_history(a,s,'-infinity','2026-12-20',null,null);raise exception 'Infinity accepted';exception when invalid_parameter_value then null;end;
 begin perform public.automation_history(a,s,'2026-12-20','2026-12-20','live',null);raise exception 'Invalid event';exception when invalid_parameter_value then null;end;
 begin perform public.automation_history(a,s,'2026-12-20','2026-12-20',null,current_setting('history.hidden')::uuid);raise exception 'Hidden cursor';exception when invalid_parameter_value then null;end;
 begin perform public.automation_history(a,s,'2026-12-20','2026-12-20',null,current_setting('history.other')::uuid);raise exception 'Other site cursor';exception when invalid_parameter_value then null;end;
 begin perform public.automation_history(a,s,'2026-12-20','2026-12-20',null,current_setting('history.foreign')::uuid);raise exception 'Foreign cursor';exception when invalid_parameter_value then null;end;
 begin perform public.automation_history(a,s,'2026-12-21','2026-12-21',null,cursor_id);raise exception 'Date cursor';exception when invalid_parameter_value then null;end;
 begin perform public.automation_history(a,s,'2026-12-20','2026-12-20','form_pending_minutes',cursor_id);raise exception 'Condition cursor';exception when invalid_parameter_value then null;end;
 begin perform public.automation_history(a,current_setting('visitors.bsite')::uuid,'2026-12-20','2026-12-20',null,null);raise exception 'Foreign site';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key='equipment';
 if (public.automation_history(a,s,'2026-12-20','2026-12-20',null,null)#>>'{summary,total}')::int<>54 then raise exception 'Reenabled source missing';end if;
 update public.organization_modules set enabled=false where organization_id=a and module_key='forms';
 if (public.automation_history(a,s,'2026-12-20','2026-12-20','form_pending_minutes',null)#>>'{summary,total}')::int<>0 then raise exception 'Disabled form leak';end if;
end $$;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;
begin
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000993',true);
 begin perform public.automation_history(a,s,'2026-12-20','2026-12-20',null,null);raise exception 'Guard history';exception when insufficient_privilege then null;end;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000995',true);
 begin perform public.automation_history(a,s,'2026-12-20','2026-12-20',null,null);raise exception 'Supervisor history';exception when insufficient_privilege then null;end;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000992',true);
 begin perform public.automation_history(a,s,'2026-12-20','2026-12-20',null,null);raise exception 'Cross tenant history';exception when insufficient_privilege then null;end;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000994',true);
 if (public.automation_history(a,s,'2026-12-20','2026-12-20',null,null)#>>'{summary,total}')::int<>53 then raise exception 'Admin missing history';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
update public.organization_modules set enabled=false where organization_id=current_setting('visitors.a')::uuid and module_key='automation';
do $$ begin
 begin perform public.automation_history(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'2026-12-20','2026-12-20',null,null);raise exception 'Disabled automation history';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare r text;begin
 if (select count(*) from sv_private.automation_simulations)<>58 or (select count(*) from sv_private.automation_reviews)<>2 or exists(select 1 from sv_private.audit_events where entity_type in ('automation_simulation','automation_review')) or exists(select 1 from sv_private.communication_messages) then raise exception 'Unexpected write or effect';end if;
 foreach r in array array['anon','authenticated','service_role'] loop
  if has_function_privilege(r,'public.automation_history(uuid,uuid,date,date,text,uuid)','EXECUTE') is distinct from (r='authenticated') then raise exception 'RPC grant %',r;end if;
 end loop;
end $$;
rollback;
select 'F15.04: consolidated history, consistent metrics, dates, privacy and isolation passed' as result;
