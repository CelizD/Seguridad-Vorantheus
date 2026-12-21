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
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000993',true);
update public.organization_modules set enabled=true where organization_id=current_setting('visitors.a')::uuid and module_key='automation';
do $$ begin
 if (select enabled from public.organization_modules where organization_id=current_setting('visitors.a')::uuid and module_key='automation') is distinct from false then raise exception 'Guard activated module';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;k uuid:=gen_random_uuid();c uuid;
begin
 if (select enabled from public.organization_modules where organization_id=a and module_key='automation') is distinct from false then raise exception 'Default must be disabled';end if;
 begin perform public.create_automation_rule(a,s,k,'OPS','coverage_gap',3,'review_preview','simulation');raise exception 'Disabled create';exception when insufficient_privilege then null;end;
 begin perform public.list_automation_rules(a,s,null);raise exception 'Disabled list';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key='automation';
 begin perform public.create_automation_rule(a,s,k,'<script>','coverage_gap',3,'review_preview','simulation');raise exception 'Invalid code';exception when invalid_parameter_value then null;end;
 begin perform public.create_automation_rule(a,s,k,'OPS','panic',3,'review_preview','simulation');raise exception 'Invalid kind';exception when invalid_parameter_value then null;end;
 begin perform public.create_automation_rule(a,s,k,'OPS','coverage_gap',1001,'review_preview','simulation');raise exception 'Invalid coverage threshold';exception when invalid_parameter_value then null;end;
 begin perform public.create_automation_rule(a,s,k,'OPS','form_pending_minutes',43201,'review_preview','simulation');raise exception 'Invalid time threshold';exception when invalid_parameter_value then null;end;
 begin perform public.create_automation_rule(a,s,k,'OPS','maintenance_open_minutes',0,'review_preview','simulation');raise exception 'Invalid maintenance threshold';exception when invalid_parameter_value then null;end;
 begin perform public.create_automation_rule(a,s,k,'OPS','coverage_gap',3,'webhook','simulation');raise exception 'External action accepted';exception when invalid_parameter_value then null;end;
 begin perform public.create_automation_rule(a,s,k,'OPS','coverage_gap',3,'review_preview','live');raise exception 'Live rule accepted';exception when invalid_parameter_value then null;end;
 begin perform public.create_automation_rule(a,current_setting('visitors.bsite')::uuid,k,'OPS','coverage_gap',3,'review_preview','simulation');raise exception 'Cross tenant site';exception when insufficient_privilege then null;end;
 begin 
  perform public.create_automation_rule(a,s,k,'OPS','coverage_gap',3,'review_preview','simulation');
  raise exception 'Forced rollback' using errcode='P1401';
 exception when sqlstate 'P1401' then null;end;
 perform set_config('auto.request',k::text,true);
end $$;
reset role;
do $$ begin
 if exists(select 1 from sv_private.automation_rules) or exists(select 1 from sv_private.audit_events where entity_type='automation_rule') then raise exception 'Rollback left channel/audit';end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;k uuid:=current_setting('auto.request')::uuid;c uuid;
begin
 c:=public.create_automation_rule(a,s,k,' ops ','coverage_gap',3,'review_preview','simulation');
 if c is distinct from public.create_automation_rule(a,s,k,'OPS','coverage_gap',3,'review_preview','simulation') then raise exception 'Not idempotent';end if;
 begin perform public.create_automation_rule(a,s,k,'OTHER','coverage_gap',3,'review_preview','simulation');raise exception 'Request conflict accepted';exception when unique_violation then null;end;
 begin perform public.create_automation_rule(a,s,k,'OPS','coverage_gap',4,'review_preview','simulation');raise exception 'Threshold conflict accepted';exception when unique_violation then null;end;
 begin perform public.create_automation_rule(a,s,gen_random_uuid(),'OPS','form_pending_minutes',60,'notice_preview','simulation');raise exception 'Duplicate code accepted';exception when unique_violation then null;end;
 perform public.create_automation_rule(a,current_setting('visitors.other_site')::uuid,gen_random_uuid(),'OPS','form_pending_minutes',60,'notice_preview','simulation');
 perform set_config('auto.id',c::text,true);
 if (select count(*) from public.list_automation_rules(a,s,null) where rule_id=c and event_kind='coverage_gap' and threshold=3 and action_kind='review_preview' and mode='simulation')<>1 then raise exception 'Missing channel';end if;
 if exists(select 1 from public.list_automation_rules(a,s,'OPS')) then raise exception 'Cursor invalid';end if;
 begin perform public.list_automation_rules(a,s,'<');raise exception 'Invalid cursor accepted';exception when invalid_parameter_value then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000993',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;c uuid:=current_setting('auto.id')::uuid;
begin
 begin perform public.list_automation_rules(a,s,null);raise exception 'Guard read accepted';exception when insufficient_privilege then null;end;
 begin perform public.create_automation_rule(a,s,gen_random_uuid(),'NO','coverage_gap',3,'review_preview','simulation');raise exception 'Guard create accepted';exception when insufficient_privilege then null;end;
 begin perform public.archive_automation_rule(a,s,c);raise exception 'Guard archive accepted';exception when insufficient_privilege then null;end;
 begin perform public.list_automation_rules(a,current_setting('visitors.other_site')::uuid,null);raise exception 'Foreign site accepted';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000995',true);
do $$ begin
 if (select count(*) from public.list_automation_rules(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,null))<>1 then raise exception 'Supervisor missing scoped catalog';end if;
 begin perform public.create_automation_rule(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,gen_random_uuid(),'NO','coverage_gap',3,'review_preview','simulation');raise exception 'Supervisor create accepted';exception when insufficient_privilege then null;end;
 begin perform public.list_automation_rules(current_setting('visitors.a')::uuid,current_setting('visitors.other_site')::uuid,null);raise exception 'Unassigned supervisor read';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000992',true);
do $$ begin
 begin perform public.list_automation_rules(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,null);raise exception 'Cross tenant read accepted';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;c uuid:=current_setting('auto.id')::uuid;
begin
 begin perform public.archive_automation_rule(a,current_setting('visitors.other_site')::uuid,c);raise exception 'Cross site archive';exception when insufficient_privilege then null;end;
 perform public.archive_automation_rule(a,s,c);perform public.archive_automation_rule(a,s,c);
 if not exists(select 1 from public.list_automation_rules(a,s,null) where rule_id=c and archived_at is not null) then raise exception 'Archive missing';end if;
 begin perform public.create_automation_rule(a,s,gen_random_uuid(),'OPS','coverage_gap',3,'review_preview','simulation');raise exception 'Archived code reused';exception when unique_violation then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000995',true);
do $$ begin
 if exists(select 1 from public.list_automation_rules(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,null)) then raise exception 'Archived visible to supervisor';end if;
end $$;
reset role;
delete from public.site_assignments where organization_id=current_setting('visitors.a')::uuid and user_id='00000000-0000-4000-8000-000000000995';
set local role authenticated;
do $$ begin
 begin perform public.list_automation_rules(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,null);raise exception 'Revoked site accepted';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
update public.organization_modules set enabled=false where organization_id=current_setting('visitors.a')::uuid and module_key='automation';
do $$ begin
 begin perform public.list_automation_rules(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,null);raise exception 'Disabled list accepted';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare c uuid:=current_setting('auto.id')::uuid;r text;fn text;priv text;
begin
 if exists(select 1 from sv_private.automation_rules where mode<>'simulation') then raise exception 'Live rule persisted';end if;
 if exists(select 1 from sv_private.communication_messages) or exists(select 1 from sv_private.communication_read_receipts) then raise exception 'Unexpected communication action';end if;
 if (select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname like '%automation%')<>7 then raise exception 'Unexpected automation RPC';end if;
 begin insert into sv_private.automation_rules(organization_id,site_id,rule_code,event_kind,threshold,action_kind,mode,created_by,request_id)
 values(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,'ILLEGAL','coverage_gap',1,'review_preview','live',gen_random_uuid(),gen_random_uuid());raise exception 'Internal live rule accepted';exception when check_violation then null;end;
 if (select count(*) from sv_private.automation_rules)<>2 or (select count(*) from sv_private.audit_events where entity_type='automation_rule')<>3 then raise exception 'Incorrect channel/audit counts';end if;
 if not exists(select 1 from sv_private.automation_rules where id=c and created_by='00000000-0000-4000-8000-000000000991' and archived_by=created_by) then raise exception 'Incorrect actor';end if;
 begin update sv_private.automation_rules set archived_at=null where id=c;raise exception 'Unarchive accepted';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.automation_rules where id=c;raise exception 'Delete accepted';exception when object_not_in_prerequisite_state then null;end;
 if not exists(select 1 from pg_class where oid='sv_private.automation_rules'::regclass and relrowsecurity) then raise exception 'RLS disabled';end if;
 foreach r in array array['anon','authenticated','service_role'] loop
  foreach priv in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
   if has_table_privilege(r,'sv_private.automation_rules',priv) then raise exception 'Direct table grant % %',r,priv;end if;
  end loop;
  if has_any_column_privilege(r,'sv_private.automation_rules','SELECT,INSERT,UPDATE,REFERENCES') then raise exception 'Column grant %',r;end if;
  foreach fn in array array['seed_automation_module()','guard_automation_rule()','automation_rule_access(uuid,uuid)','lock_automation_manager(uuid,uuid)'] loop
   if has_function_privilege(r,'sv_private.'||fn,'EXECUTE') then raise exception 'Private helper grant %',fn;end if;
  end loop;
 end loop;
 foreach fn in array array['create_automation_rule(uuid,uuid,uuid,text,text,integer,text,text)','archive_automation_rule(uuid,uuid,uuid)','list_automation_rules(uuid,uuid,text)'] loop
  if not has_function_privilege('authenticated','public.'||fn,'EXECUTE') or has_function_privilege('anon','public.'||fn,'EXECUTE') or has_function_privilege('service_role','public.'||fn,'EXECUTE') then raise exception 'RPC grant %',fn;end if;
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||fn) and p.prosecdef and exists(select 1 from unnest(p.proconfig) setting(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',fn;end if;
 end loop;
end $$;
rollback;
select 'F15.01 simulation-only rule catalog, isolation, idempotence, archive and audit passed' as result;
