\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000201','f04-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000202','f04-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000203','f04-guard-a@example.test',now()),
('00000000-0000-4000-8000-000000000204','f04-guard-b@example.test',now()),
('00000000-0000-4000-8000-000000000205','f04-supervisor@example.test',now()),
('00000000-0000-4000-8000-000000000206','f04-other-site@example.test',now()),
('00000000-0000-4000-8000-000000000207','f04-admin@example.test',now());
set local role service_role;
select set_config('f04.a',public.provision_organization('90000000-0000-4000-8000-000000000201','Instructions A','00000000-0000-4000-8000-000000000201')::text,true);
select set_config('f04.b',public.provision_organization('90000000-0000-4000-8000-000000000202','Instructions B','00000000-0000-4000-8000-000000000202')::text,true);
reset role;
select set_config('f04.site1','92000000-0000-4000-8000-000000000201',true);
select set_config('f04.site2','92000000-0000-4000-8000-000000000202',true);
select set_config('f04.siteb','92000000-0000-4000-8000-000000000203',true);
select set_config('f04.post1','93000000-0000-4000-8000-000000000201',true);
select set_config('f04.post2','93000000-0000-4000-8000-000000000202',true);
select set_config('f04.post3','93000000-0000-4000-8000-000000000203',true);
select set_config('f04.general','97000000-0000-4000-8000-000000000201',true);
select set_config('f04.targeted','97000000-0000-4000-8000-000000000202',true);
select set_config('f04.other','97000000-0000-4000-8000-000000000203',true);
select set_config('f04.general2','97000000-0000-4000-8000-000000000204',true);
select set_config('f04.targeted2','97000000-0000-4000-8000-000000000205',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('f04.a')::uuid,'00000000-0000-4000-8000-000000000203','guard'),
(current_setting('f04.a')::uuid,'00000000-0000-4000-8000-000000000204','guard'),
(current_setting('f04.a')::uuid,'00000000-0000-4000-8000-000000000205','supervisor'),
(current_setting('f04.a')::uuid,'00000000-0000-4000-8000-000000000206','guard'),
(current_setting('f04.a')::uuid,'00000000-0000-4000-8000-000000000207','admin');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000201',current_setting('f04.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000202',current_setting('f04.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('f04.site1')::uuid,current_setting('f04.a')::uuid,'91000000-0000-4000-8000-000000000201','Site A1'),
(current_setting('f04.site2')::uuid,current_setting('f04.a')::uuid,'91000000-0000-4000-8000-000000000201','Site A2'),
(current_setting('f04.siteb')::uuid,current_setting('f04.b')::uuid,'91000000-0000-4000-8000-000000000202','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('f04.post1')::uuid,current_setting('f04.a')::uuid,current_setting('f04.site1')::uuid,'Post A1-1'),
(current_setting('f04.post2')::uuid,current_setting('f04.a')::uuid,current_setting('f04.site1')::uuid,'Post A1-2'),
(current_setting('f04.post3')::uuid,current_setting('f04.a')::uuid,current_setting('f04.site2')::uuid,'Post A2-1');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('f04.a')::uuid,current_setting('f04.site1')::uuid,'00000000-0000-4000-8000-000000000203'),
(current_setting('f04.a')::uuid,current_setting('f04.site1')::uuid,'00000000-0000-4000-8000-000000000204'),
(current_setting('f04.a')::uuid,current_setting('f04.site1')::uuid,'00000000-0000-4000-8000-000000000205'),
(current_setting('f04.a')::uuid,current_setting('f04.site2')::uuid,'00000000-0000-4000-8000-000000000206');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000201',true);
-- Contract checks: all seven tables are private and RLS-enabled, all public
-- F04 RPCs require authenticated, and internal security-definer helpers are private.
reset role;
do $$
declare t text;fn text;r text;priv text;
begin
 foreach t in array array['operational_instructions','instruction_revisions','instruction_receipts','logbook_entries','visitor_visits','incidents','incident_transitions'] loop
  if not exists(select 1 from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid=c.relnamespace where n.nspname='sv_private' and c.relname=t and c.relrowsecurity) then raise exception 'Missing RLS: %',t;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   foreach priv in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
    if has_table_privilege(r,'sv_private.'||t,priv) then raise exception 'Unexpected table grant: % % %',t,r,priv;end if;
   end loop;
  end loop;
 end loop;
 foreach fn in array array[
 'publish_instruction(uuid,uuid,uuid,uuid,uuid,boolean,uuid,text,text,text)','archive_instruction(uuid,uuid,uuid)','acknowledge_instruction(uuid,uuid,uuid)',
 'list_instructions(uuid,uuid,text,integer)','get_instruction(uuid,uuid,uuid)','list_instruction_versions(uuid,uuid,integer)','list_instruction_receipts(uuid,uuid,uuid,integer)','list_my_instructions(uuid,integer)',
 'list_logbook_shift_options(uuid)','append_logbook_entry(uuid,uuid,uuid,text,text)','list_logbook_entries(uuid,uuid,boolean,integer)',
 'register_visitor_entry(uuid,uuid,uuid,text,text)','register_visitor_exit(uuid,uuid,uuid,uuid)','list_visitors_on_shift(uuid,uuid,integer)','list_site_visitors(uuid,uuid,text,integer)',
 'report_incident(uuid,uuid,uuid,text,text,text,text)','transition_incident(uuid,uuid,uuid,text,text,text)','list_incidents(uuid,uuid,boolean,text,integer)','list_incident_transitions(uuid,uuid)'] loop
  if not has_function_privilege('authenticated','public.'||fn,'EXECUTE') or has_function_privilege('anon','public.'||fn,'EXECUTE') or has_function_privilege('service_role','public.'||fn,'EXECUTE') then raise exception 'Unexpected RPC grant: %',fn;end if;
  if not exists(select 1 from pg_catalog.pg_proc p where p.oid=to_regprocedure('public.'||fn) and p.prosecdef and exists(select 1 from unnest(p.proconfig) as setting(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'Missing hardened RPC configuration: %',fn;end if;
 end loop;
 foreach fn in array array['instruction_can_manage(uuid)','instruction_can_supervise(uuid,uuid)','instruction_audience(uuid,uuid,uuid)','instruction_can_receive(uuid,uuid,uuid)','instruction_lock_manager(uuid)','instruction_counts(uuid,uuid,uuid,uuid)','visitor_lock_shift(uuid,uuid)'] loop
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'sv_private.'||fn,'EXECUTE') then raise exception 'Private helper grant: % %',fn,r;end if;
  end loop;
 end loop;
end $$;

-- One shared operation spanning the four modules, two companies, two posts,
-- and two installations, using real public RPCs (no direct business writes).
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000201',true);
do $$
declare a uuid:=current_setting('f04.a')::uuid;s1 uuid:=current_setting('f04.site1')::uuid;p1 uuid:=current_setting('f04.post1')::uuid;p2 uuid:=current_setting('f04.post2')::uuid;p3 uuid:=current_setting('f04.post3')::uuid;
 g1 uuid:='00000000-0000-4000-8000-000000000203';g2 uuid:='00000000-0000-4000-8000-000000000204';sup uuid:='00000000-0000-4000-8000-000000000205';g3 uuid:='00000000-0000-4000-8000-000000000206';
 t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');i uuid:=current_setting('f04.targeted')::uuid;
begin
 perform public.upsert_personnel_profile(a,g1,'F04-1','Guard One');perform public.set_personnel_post(a,g1,p1,true);
 perform public.upsert_personnel_profile(a,g2,'F04-2','Guard Two');perform public.set_personnel_post(a,g2,p2,true);
 perform public.upsert_personnel_profile(a,g3,'F04-3','Guard Elsewhere');perform public.set_personnel_post(a,g3,p3,true);
 perform public.upsert_personnel_profile(a,sup,'F04-4','Supervisor');
 perform set_config('f04.shift1',public.schedule_work_shift(a,g1,p1,t-interval '30 minutes',t+interval '2 hours','UTC',5)::text,true);
 perform set_config('f04.shift2',public.schedule_work_shift(a,g2,p2,t-interval '30 minutes',t+interval '2 hours','UTC',5)::text,true);
 perform public.publish_instruction(a,s1,p1,null,null,null,i,'F04 instruction','PRIVATE_F04_INSTRUCTION','normal');
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000203',true);
do $$
declare a uuid:=current_setting('f04.a')::uuid;s uuid:=current_setting('f04.shift1')::uuid;i uuid:=current_setting('f04.targeted')::uuid;r uuid:=gen_random_uuid();v uuid;x uuid;j jsonb;
begin
 j:=public.acknowledge_instruction(a,i,i);
 if j->>'user_id' is distinct from auth.uid()::text then raise exception 'Incorrect reader';end if;
 perform public.submit_attendance_operation(a,s,'in',gen_random_uuid(),clock_timestamp(),true);
 -- Reusing a UUID across independent modules is legitimate, but never duplicates within a module.
 j:=public.append_logbook_entry(a,s,r,'routine','PRIVATE_F04_LOG');
 if public.append_logbook_entry(a,s,r,'routine','PRIVATE_F04_LOG') is distinct from j then raise exception 'Log replay';end if;
 v:=public.register_visitor_entry(a,s,r,'PRIVATE_F04_VISITOR','meeting');
 if public.register_visitor_entry(a,s,r,'PRIVATE_F04_VISITOR','meeting') is distinct from v then raise exception 'Visitor replay';end if;
 x:=public.report_incident(a,s,r,'access','medium','F04 title','PRIVATE_F04_INCIDENT');
 if public.report_incident(a,s,r,'access','medium','F04 title','PRIVATE_F04_INCIDENT') is distinct from x then raise exception 'Incident replay';end if;
 perform set_config('f04.visit',v::text,true);perform set_config('f04.incident',x::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000204',true);
do $$
declare a uuid:=current_setting('f04.a')::uuid;s uuid:=current_setting('f04.shift2')::uuid;i uuid:=current_setting('f04.targeted')::uuid;v uuid:=current_setting('f04.visit')::uuid;
begin
 perform public.submit_attendance_operation(a,s,'in',gen_random_uuid(),clock_timestamp(),true);
 if exists(select 1 from public.list_my_instructions(a,0)) then raise exception 'Different post instruction leaked';end if;
 if exists(select 1 from public.list_logbook_entries(a,null,true,0)) then raise exception 'Different actor log leaked';end if;
 if exists(select 1 from public.list_visitors_on_shift(a,s,0)) then raise exception 'Different post visitor leaked';end if;
 if exists(select 1 from public.list_incidents(a,null,true,'all',0)) then raise exception 'Different actor incident leaked';end if;
 begin perform public.acknowledge_instruction(a,i,i);raise exception 'Wrong post acknowledgment';exception when insufficient_privilege then null;end;
 begin perform public.register_visitor_exit(a,s,v,gen_random_uuid());raise exception 'Wrong post visitor exit';exception when insufficient_privilege then null;end;
 begin perform public.append_logbook_entry(a,current_setting('f04.shift1')::uuid,gen_random_uuid(),'routine','Spoofed');raise exception 'Foreign shift write';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000205',true);
do $$
declare a uuid:=current_setting('f04.a')::uuid;s1 uuid:=current_setting('f04.site1')::uuid;s2 uuid:=current_setting('f04.site2')::uuid;x uuid:=current_setting('f04.incident')::uuid;i uuid:=current_setting('f04.targeted')::uuid;
begin
 if (select count(*) from public.list_instruction_receipts(a,i,i,0))<>1 or (select count(*) from public.list_logbook_entries(a,s1,false,0))<>1 or (select count(*) from public.list_site_visitors(a,s1,'open',0))<>1 or (select count(*) from public.list_incidents(a,s1,false,'open',0))<>1 then raise exception 'Incomplete supervised operation';end if;
 perform public.transition_incident(a,x,gen_random_uuid(),'open','in_review','PRIVATE_F04_NOTE');
 perform public.transition_incident(a,x,gen_random_uuid(),'in_review','resolved','Synthetic resolution');
 begin perform public.list_instructions(a,s2,'all',0);raise exception 'Instruction scope';exception when insufficient_privilege then null;end;
 begin perform public.list_logbook_entries(a,s2,false,0);raise exception 'Log scope';exception when insufficient_privilege then null;end;
 begin perform public.list_site_visitors(a,s2,'all',0);raise exception 'Visitor scope';exception when insufficient_privilege then null;end;
 begin perform public.list_incidents(a,s2,false,'all',0);raise exception 'Incident scope';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000202',true);
do $$
declare a uuid:=current_setting('f04.a')::uuid;s uuid:=current_setting('f04.site1')::uuid;i uuid:=current_setting('f04.targeted')::uuid;x uuid:=current_setting('f04.incident')::uuid;
begin
 if public.get_instruction(a,i,null) is not null then raise exception 'Foreign admin instruction read';end if;
 begin perform public.list_logbook_entries(a,s,false,0);raise exception 'Foreign admin log';exception when insufficient_privilege then null;end;
 begin perform public.list_site_visitors(a,s,'all',0);raise exception 'Foreign admin visit';exception when insufficient_privilege then null;end;
 begin perform public.list_incident_transitions(a,x);raise exception 'Foreign admin timeline';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000203',true);
do $$
declare a uuid:=current_setting('f04.a')::uuid;s uuid:=current_setting('f04.shift1')::uuid;v uuid:=current_setting('f04.visit')::uuid;
begin
 if (select count(*) from public.list_incidents(a,null,true,'resolved',0))<>1 then raise exception 'Reporter status';end if;
 perform public.register_visitor_exit(a,s,v,gen_random_uuid());
 perform public.submit_attendance_operation(a,s,'out',gen_random_uuid(),clock_timestamp(),true);
 begin perform public.append_logbook_entry(a,s,gen_random_uuid(),'routine','After shift');raise exception 'Log after shift';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.register_visitor_entry(a,s,gen_random_uuid(),'After shift','other');raise exception 'Visit after shift';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.report_incident(a,s,gen_random_uuid(),'other','low','After shift','Late');raise exception 'Incident after shift';exception when object_not_in_prerequisite_state then null;end;
end $$;
reset role;
update public.organization_members set status='suspended' where organization_id=current_setting('f04.a')::uuid and user_id='00000000-0000-4000-8000-000000000203';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000203',true);
do $$
declare a uuid:=current_setting('f04.a')::uuid;s uuid:=current_setting('f04.shift1')::uuid;
begin
 begin perform public.list_my_instructions(a,0);raise exception 'Suspended instruction access';exception when insufficient_privilege then null;end;
 begin perform public.list_logbook_entries(a,null,true,0);raise exception 'Suspended log access';exception when insufficient_privilege then null;end;
 begin perform public.list_visitors_on_shift(a,s,0);raise exception 'Suspended visit access';exception when insufficient_privilege then null;end;
 begin perform public.list_incidents(a,null,true,'all',0);raise exception 'Suspended incident access';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$
declare a uuid:=current_setting('f04.a')::uuid;
begin
 if (select count(*) from sv_private.instruction_receipts where organization_id=a)<>1 or (select count(*) from sv_private.logbook_entries where organization_id=a)<>1 or (select count(*) from sv_private.visitor_visits where organization_id=a and exited_at is not null)<>1 or (select count(*) from sv_private.incidents where organization_id=a and status='resolved')<>1 or (select count(*) from sv_private.incident_transitions where organization_id=a)<>2 then raise exception 'Unexpected cross-module final state';end if;
 if exists(select 1 from sv_private.audit_events where organization_id=a and details::text like '%PRIVATE_F04_%') then raise exception 'Sensitive operational text in audit';end if;
end $$;
rollback;
