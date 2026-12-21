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
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;o uuid:=current_setting('visitors.other_site')::uuid;
 c uuid;z uuid;i uuid;v uuid;other_run uuid;first_run uuid;second_run uuid;k uuid:=gen_random_uuid();cursor_id uuid;first_ids uuid[];second_ids uuid[];
begin
 update public.organization_modules set enabled=true where organization_id=a and module_key in ('automation','monitoring');
 c:=public.create_automation_rule(a,s,gen_random_uuid(),'COV','coverage_gap',1,'review_preview','simulation');
 z:=public.create_automation_rule(a,o,gen_random_uuid(),'COV','coverage_gap',1,'notice_preview','simulation');
 if exists(select 1 from public.list_automation_results(a,s,c,null)) then raise exception 'Nonempty list';end if;
 select run_id into other_run from public.evaluate_automation_rule(a,o,z,gen_random_uuid());
 for n in 1..52 loop
  select run_id into i from public.evaluate_automation_rule(a,s,c,gen_random_uuid());
  if n=1 then first_run:=i;elsif n=2 then second_run:=i;end if;
 end loop;
 select array_agg(x.run_id order by x.evaluated_at desc,x.run_id desc) into first_ids from public.list_automation_results(a,s,c,null) x;
 if cardinality(first_ids)<>51 then raise exception 'Page size';end if;
 cursor_id:=first_ids[50];
 select array_agg(x.run_id order by x.evaluated_at desc,x.run_id desc) into second_ids from public.list_automation_results(a,s,c,cursor_id) x;
 if cardinality(second_ids)<>2 or second_ids && first_ids[1:50] then raise exception 'Cursor duplicate or missing';end if;
 first_run:=second_ids[2];second_run:=second_ids[1];
 if not exists(select 1 from public.list_automation_results(a,s,c,cursor_id) x where x.review_id is null and x.decision is null and x.reviewed_at is null and x.status='no_data' and x.effect='none') then raise exception 'Pending state';end if;
 begin perform public.list_automation_results(a,s,c,other_run);raise exception 'Foreign cursor accepted';exception when invalid_parameter_value then null;end;
 begin perform public.list_automation_results(a,o,c,null);raise exception 'Foreign site read';exception when insufficient_privilege then null;end;
 begin perform public.review_automation_result(a,s,c,other_run,k,'acknowledged');raise exception 'Foreign run accepted';exception when insufficient_privilege then null;end;
 begin perform public.review_automation_result(a,s,c,first_run,k,'execute');raise exception 'Live decision accepted';exception when invalid_parameter_value then null;end;
 begin perform public.review_automation_result(a,s,c,first_run,null,'acknowledged');raise exception 'Null request';exception when invalid_parameter_value then null;end;
 begin perform public.review_automation_result(a,s,c,first_run,k,'acknowledged');raise exception 'Rollback' using errcode='P1503';exception when sqlstate 'P1503' then null;end;
 v:=public.review_automation_result(a,s,c,first_run,k,'acknowledged');
 if v is distinct from public.review_automation_result(a,s,c,first_run,k,'acknowledged') then raise exception 'Review replay';end if;
 begin perform public.review_automation_result(a,s,c,first_run,k,'dismissed');raise exception 'Changed decision';exception when unique_violation then null;end;
 begin perform public.review_automation_result(a,s,c,first_run,gen_random_uuid(),'acknowledged');raise exception 'Second review';exception when unique_violation then null;end;
 begin perform public.review_automation_result(a,s,c,second_run,k,'acknowledged');raise exception 'Cross run request';exception when unique_violation then null;end;
 if not exists(select 1 from public.list_automation_results(a,s,c,cursor_id) x where x.run_id=first_run and x.review_id=v and x.decision='acknowledged' and x.reviewed_at>=x.evaluated_at and x.status='no_data' and x.effect='none') then raise exception 'Reviewed state';end if;
 update public.organization_modules set enabled=false where organization_id=a and module_key='monitoring';
 begin perform public.list_automation_results(a,s,c,null);raise exception 'Disabled source read';exception when insufficient_privilege then null;end;
 begin perform public.review_automation_result(a,s,c,first_run,k,'acknowledged');raise exception 'Disabled source replay';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key='monitoring';
 perform public.archive_automation_rule(a,s,c);
 if not exists(select 1 from public.list_automation_results(a,s,c,null)) then raise exception 'Archived history missing';end if;
 perform set_config('auto.c',c::text,true);perform set_config('auto.first',first_run::text,true);perform set_config('auto.second',second_run::text,true);perform set_config('auto.req',k::text,true);
 perform set_config('auto.other',other_run::text,true);perform set_config('auto.z',z::text,true);
end $$;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;c uuid:=current_setting('auto.c')::uuid;
 i uuid:=current_setting('auto.first')::uuid;j uuid:=current_setting('auto.second')::uuid;k uuid:=current_setting('auto.req')::uuid;
begin
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000993',true);
 begin perform public.list_automation_results(a,s,c,null);raise exception 'Guard read';exception when insufficient_privilege then null;end;
 begin perform public.review_automation_result(a,s,c,j,gen_random_uuid(),'dismissed');raise exception 'Guard review';exception when insufficient_privilege then null;end;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000995',true);
 begin perform public.list_automation_results(a,s,c,null);raise exception 'Supervisor read';exception when insufficient_privilege then null;end;
 begin perform public.review_automation_result(a,s,c,j,gen_random_uuid(),'dismissed');raise exception 'Supervisor review';exception when insufficient_privilege then null;end;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000992',true);
 begin perform public.list_automation_results(a,s,c,null);raise exception 'Cross tenant read';exception when insufficient_privilege then null;end;
 begin perform public.review_automation_result(a,s,c,j,gen_random_uuid(),'dismissed');raise exception 'Cross tenant review';exception when insufficient_privilege then null;end;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000994',true);
 if not exists(select 1 from public.list_automation_results(a,s,c,null)) then raise exception 'Admin read missing';end if;
 begin perform public.review_automation_result(a,s,c,i,k,'acknowledged');raise exception 'Other actor replay';exception when unique_violation then null;end;
 perform public.review_automation_result(a,s,c,j,gen_random_uuid(),'dismissed');
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
update public.organization_modules set enabled=false where organization_id=current_setting('visitors.a')::uuid and module_key='automation';
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;c uuid:=current_setting('auto.c')::uuid;
begin
 begin perform public.list_automation_results(a,s,c,null);raise exception 'Disabled automation read';exception when insufficient_privilege then null;end;
 begin perform public.review_automation_result(a,s,c,current_setting('auto.first')::uuid,current_setting('auto.req')::uuid,'acknowledged');raise exception 'Disabled automation replay';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare r text;fn text;v_id uuid;
begin
 if (select count(*) from sv_private.automation_simulations)<>53 or (select count(*) from sv_private.automation_reviews)<>2 or (select count(*) from sv_private.audit_events where entity_type='automation_review')<>2 then raise exception 'Wrong results/review/audit counts';end if;
 if not exists(select 1 from sv_private.automation_reviews where decision='acknowledged' and actor_user_id='00000000-0000-4000-8000-000000000991') or not exists(select 1 from sv_private.automation_reviews where decision='dismissed' and actor_user_id='00000000-0000-4000-8000-000000000994') then raise exception 'Wrong actors';end if;
 if exists(select 1 from sv_private.automation_simulations where status<>'no_data' or effect<>'none') or exists(select 1 from sv_private.communication_messages) or exists(select 1 from sv_private.communication_read_receipts) then raise exception 'Unexpected effect';end if;
 select id into v_id from sv_private.automation_reviews limit 1;
 begin update sv_private.automation_reviews set decision='dismissed' where id=v_id;raise exception 'Mutable review';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.automation_reviews where id=v_id;raise exception 'Deleted review';exception when object_not_in_prerequisite_state then null;end;
 begin insert into sv_private.automation_reviews(organization_id,site_id,rule_id,run_id,actor_user_id,request_id,decision,reviewed_at,effect)
 values(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('auto.c')::uuid,current_setting('auto.other')::uuid,gen_random_uuid(),gen_random_uuid(),'acknowledged',clock_timestamp(),'none');raise exception 'Cross scope relation';exception when foreign_key_violation then null;end;
 if not exists(select 1 from pg_class where oid='sv_private.automation_reviews'::regclass and relrowsecurity) then raise exception 'RLS missing';end if;
 foreach r in array array['anon','authenticated','service_role'] loop
  if has_table_privilege(r,'sv_private.automation_reviews','SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') or has_any_column_privilege(r,'sv_private.automation_reviews','SELECT,INSERT,UPDATE,REFERENCES') or has_function_privilege(r,'sv_private.guard_automation_review()','EXECUTE') then raise exception 'Direct grant %',r;end if;
  foreach fn in array array['public.list_automation_results(uuid,uuid,uuid,uuid)','public.review_automation_result(uuid,uuid,uuid,uuid,uuid,text)'] loop
   if has_function_privilege(r,fn,'EXECUTE') is distinct from (r='authenticated') then raise exception 'RPC grant %',r;end if;
  end loop;
 end loop;
end $$;
rollback;
select 'F15.03 result pagination, explicit review, idempotence, isolation and no operational effects passed' as result;
