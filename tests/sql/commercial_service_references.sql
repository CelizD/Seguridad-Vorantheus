\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000003391','f22-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000003392','f22-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000003393','f22-admin@example.test',now()),
('00000000-0000-4000-8000-000000003394','f22-operations@example.test',now()),
('00000000-0000-4000-8000-000000003395','f22-auditor@example.test',now()),
('00000000-0000-4000-8000-000000003396','f22-supervisor@example.test',now()),
('00000000-0000-4000-8000-000000003397','f22-monitor@example.test',now()),
('00000000-0000-4000-8000-000000003398','f22-guard@example.test',now()),
('00000000-0000-4000-8000-000000003399','f22-hr@example.test',now()),
('00000000-0000-4000-8000-000000003400','f22-outsider@example.test',now());
set local role service_role;
select set_config('fc.a',public.provision_organization('90000000-0000-4000-8000-000000003391','Synthetic Commercial A','00000000-0000-4000-8000-000000003391')::text,true);
select set_config('fc.b',public.provision_organization('90000000-0000-4000-8000-000000003392','Synthetic Commercial B','00000000-0000-4000-8000-000000003392')::text,true);
reset role;
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('fc.a')::uuid,'00000000-0000-4000-8000-000000003393','admin'),
(current_setting('fc.a')::uuid,'00000000-0000-4000-8000-000000003394','operations'),
(current_setting('fc.a')::uuid,'00000000-0000-4000-8000-000000003395','auditor'),
(current_setting('fc.a')::uuid,'00000000-0000-4000-8000-000000003396','supervisor'),
(current_setting('fc.a')::uuid,'00000000-0000-4000-8000-000000003397','monitor'),
(current_setting('fc.a')::uuid,'00000000-0000-4000-8000-000000003398','guard'),
(current_setting('fc.a')::uuid,'00000000-0000-4000-8000-000000003399','hr');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000003391',current_setting('fc.a')::uuid,'Synthetic client A'),
('91000000-0000-4000-8000-000000003393',current_setting('fc.a')::uuid,'Synthetic client A2'),
('91000000-0000-4000-8000-000000003392',current_setting('fc.b')::uuid,'Synthetic client B');
select set_config('fc.c','91000000-0000-4000-8000-000000003391',true);
select set_config('fc.c2','91000000-0000-4000-8000-000000003393',true);
select set_config('fc.cb','91000000-0000-4000-8000-000000003392',true);
do $$ declare f text;r text;
begin
 foreach f in array array['register_commercial_service_reference(uuid,uuid,text,text,uuid)','retire_commercial_service_reference(uuid,uuid,uuid)','list_commercial_service_references(uuid,uuid,uuid,text)'] loop
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'Unsafe RPC %',f;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'public.'||f,'EXECUTE') is distinct from (r='authenticated') then raise exception 'Grant % %',r,f;end if;
  end loop;
 end loop;
 foreach f in array array['seed_commercial_module()','guard_commercial_service_reference()','commercial_access(uuid,uuid)','lock_commercial_manager(uuid,uuid)'] loop
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'sv_private.'||f,'EXECUTE') then raise exception 'Exposed helper % %',r,f;end if;
  end loop;
 end loop;
 if not exists(select 1 from pg_class where oid='sv_private.commercial_service_references'::regclass and relrowsecurity) then raise exception 'Missing RLS';end if;
 foreach r in array array['anon','authenticated','service_role'] loop
  if has_table_privilege(r,'sv_private.commercial_service_references','SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') or has_any_column_privilege(r,'sv_private.commercial_service_references','SELECT,INSERT,UPDATE,REFERENCES') then raise exception 'Direct access %',r;end if;
 end loop;
 if (select count(*) from public.organization_modules where organization_id in (current_setting('fc.a')::uuid,current_setting('fc.b')::uuid) and module_key='commercial' and not enabled)<>2 then raise exception 'New tenant opt-in';end if;
 if (select count(*) from public.organizations)<>(select count(*) from public.organization_modules where module_key='commercial') then raise exception 'Existing tenant seed';end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003391',true);
do $$ declare a uuid:=current_setting('fc.a')::uuid;c uuid:=current_setting('fc.c')::uuid;c2 uuid:=current_setting('fc.c2')::uuid;cb uuid:=current_setting('fc.cb')::uuid;k uuid:=gen_random_uuid();i uuid;j uuid;v text;
begin
 begin perform public.register_commercial_service_reference(a,c,'SYN-01','guarding',k);raise exception 'Disabled create';exception when insufficient_privilege then null;end;
 begin perform public.list_commercial_service_references(a,c,null,'all');raise exception 'Disabled list';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key='commercial';
 i:=public.register_commercial_service_reference(a,c,'SYN-01','guarding',k);
 if public.register_commercial_service_reference(a,c,'SYN-01','guarding',k) is distinct from i then raise exception 'Replay';end if;
 begin perform public.register_commercial_service_reference(a,c,'SYN-01','patrol',k);raise exception 'Conflicting replay';exception when unique_violation then null;end;
 begin perform public.register_commercial_service_reference(a,c2,'SYN-01','guarding',k);raise exception 'Cross client replay';exception when unique_violation then null;end;
 begin perform public.register_commercial_service_reference(a,c,'SYN-01','guarding',gen_random_uuid());raise exception 'Duplicate code';exception when unique_violation then if sqlerrm is distinct from 'Request conflict' then raise exception 'Raw unique-key error leaked';end if;end;
 j:=public.register_commercial_service_reference(a,c2,'SYN-01','patrol',gen_random_uuid());
 if j=i or (select count(*) from public.list_commercial_service_references(a,c,null,'active'))<>1 then raise exception 'Client scope';end if;
 begin perform public.retire_commercial_service_reference(a,c2,i);raise exception 'Wrong client retire';exception when insufficient_privilege then null;end;
 begin perform public.list_commercial_service_references(a,cb,null,'all');raise exception 'Foreign client list';exception when insufficient_privilege then null;end;
 begin perform public.register_commercial_service_reference(a,cb,'SYN-02','guarding',gen_random_uuid());raise exception 'Foreign client create';exception when insufficient_privilege then null;end;
 foreach v in array array[null::text,'','A','lower','A A',' A','A@B',repeat('A',33),E'AB\n'] loop
  begin perform public.register_commercial_service_reference(a,c,v,'guarding',gen_random_uuid());raise exception 'Invalid code';exception when invalid_parameter_value then null;end;
 end loop;
 begin perform public.register_commercial_service_reference(a,c,'SYN-02','unknown',gen_random_uuid());raise exception 'Invalid kind';exception when invalid_parameter_value then null;end;
 begin perform public.register_commercial_service_reference(a,c,'SYN-02','patrol',null);raise exception 'Missing request';exception when invalid_parameter_value then null;end;
 begin perform public.list_commercial_service_references(a,c,null,null);raise exception 'Invalid state';exception when invalid_parameter_value then null;end;
 if exists(select 1 from public.list_commercial_service_references(a,c,null,'all') x where (select count(*) from jsonb_object_keys(to_jsonb(x)))<>5 or to_jsonb(x) ?| array['organization_id','client_id','created_by','retired_by','request_id','price']) then raise exception 'Minimal projection';end if;
 perform set_config('fc.i',i::text,true);perform set_config('fc.req',k::text,true);
end $$;
-- Non-manager roles (including an otherwise authenticated nonmember).
do $$ declare a uuid:=current_setting('fc.a')::uuid;c uuid:=current_setting('fc.c')::uuid;u integer;
begin
 for u in 3394..3400 loop
  perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-'||lpad(u::text,12,'0'),true);
  begin perform public.list_commercial_service_references(a,c,null,'all');raise exception 'Unexpected list role %',u;exception when insufficient_privilege then null;end;
  begin perform public.register_commercial_service_reference(a,c,'NO-01','guarding',gen_random_uuid());raise exception 'Unexpected create role %',u;exception when insufficient_privilege then null;end;
  begin perform public.retire_commercial_service_reference(a,c,current_setting('fc.i')::uuid);raise exception 'Unexpected retire role %',u;exception when insufficient_privilege then null;end;
 end loop;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003392',true);
do $$ declare a uuid:=current_setting('fc.a')::uuid;b uuid:=current_setting('fc.b')::uuid;cb uuid:=current_setting('fc.cb')::uuid;
begin
 update public.organization_modules set enabled=true where organization_id=b and module_key='commercial';
 perform public.register_commercial_service_reference(b,cb,'SYN-01','guarding',gen_random_uuid());
 begin perform public.list_commercial_service_references(a,current_setting('fc.c')::uuid,null,'all');raise exception 'Cross tenant read';exception when insufficient_privilege then null;end;
 begin perform public.retire_commercial_service_reference(b,cb,current_setting('fc.i')::uuid);raise exception 'Cross tenant retire';exception when insufficient_privilege then null;end;
end $$;
reset role;
create function sv_private.fc_reject_audit() returns trigger language plpgsql set search_path='' as $$
begin
 if new.entity_type='commercial_service_reference' then raise exception 'Synthetic audit outage' using errcode='P2201';end if;
 return new;
end $$;
create trigger fc_reject_audit before insert on sv_private.audit_events for each row execute function sv_private.fc_reject_audit();
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003393',true);
do $$ declare a uuid:=current_setting('fc.a')::uuid;c uuid:=current_setting('fc.c')::uuid;i uuid:=current_setting('fc.i')::uuid;
begin
 begin perform public.register_commercial_service_reference(a,c,'SYN-02','patrol',gen_random_uuid());raise exception 'Create without audit';exception when sqlstate 'P2201' then null;end;
 begin perform public.retire_commercial_service_reference(a,c,i);raise exception 'Retire without audit';exception when sqlstate 'P2201' then null;end;
 if (select count(*) from public.list_commercial_service_references(a,c,null,'active'))<>1 then raise exception 'Audit rollback';end if;
end $$;
reset role;
drop trigger fc_reject_audit on sv_private.audit_events;
drop function sv_private.fc_reject_audit();
set local role authenticated;
do $$ declare a uuid:=current_setting('fc.a')::uuid;c uuid:=current_setting('fc.c')::uuid;i uuid:=current_setting('fc.i')::uuid;n integer;cursor_id uuid;
begin
 perform public.retire_commercial_service_reference(a,c,i);perform public.retire_commercial_service_reference(a,c,i);
 begin perform public.register_commercial_service_reference(a,c,'SYN-01','guarding',gen_random_uuid());raise exception 'Retired code reused';exception when unique_violation then null;end;
 if (select count(*) from public.list_commercial_service_references(a,c,null,'retired'))<>1 then raise exception 'Retirement history';end if;
 for n in 1..52 loop perform public.register_commercial_service_reference(a,c,'PAGE-'||n,'other',gen_random_uuid());end loop;
 if (select count(*) from public.list_commercial_service_references(a,c,null,'active'))<>51 then raise exception 'Bounded page';end if;
 select reference_id into cursor_id from public.list_commercial_service_references(a,c,null,'active') order by reference_id desc limit 1;
 if (select count(*) from public.list_commercial_service_references(a,c,cursor_id,'active'))<>1 then raise exception 'Cursor';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003391',true);
do $$ begin
 if public.register_commercial_service_reference(current_setting('fc.a')::uuid,current_setting('fc.c')::uuid,'SYN-01','guarding',current_setting('fc.req')::uuid) is distinct from current_setting('fc.i')::uuid then raise exception 'Historical replay';end if;
end $$;
reset role;
update public.organization_members set status='suspended' where organization_id=current_setting('fc.a')::uuid and user_id='00000000-0000-4000-8000-000000003393';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003393',true);
do $$ begin
 begin perform public.register_commercial_service_reference(current_setting('fc.a')::uuid,current_setting('fc.c')::uuid,'SUS-01','guarding',gen_random_uuid());raise exception 'Suspended create';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003391',true);
update public.organization_modules set enabled=false where organization_id=current_setting('fc.a')::uuid and module_key='commercial';
do $$ begin
 begin perform public.list_commercial_service_references(current_setting('fc.a')::uuid,current_setting('fc.c')::uuid,null,'all');raise exception 'Disabled list';exception when insufficient_privilege then null;end;
 begin perform public.retire_commercial_service_reference(current_setting('fc.a')::uuid,current_setting('fc.c')::uuid,current_setting('fc.i')::uuid);raise exception 'Disabled replay';exception when insufficient_privilege then null;end;
end $$;
reset role;
update public.organization_modules set enabled=true where organization_id=current_setting('fc.a')::uuid and module_key='commercial';
update public.organizations set status='suspended' where id=current_setting('fc.a')::uuid;
set local role authenticated;
do $$ begin
 begin perform public.list_commercial_service_references(current_setting('fc.a')::uuid,current_setting('fc.c')::uuid,null,'all');raise exception 'Inactive organization list';exception when insufficient_privilege then null;end;
 begin perform public.register_commercial_service_reference(current_setting('fc.a')::uuid,current_setting('fc.c')::uuid,'ORG-01','other',gen_random_uuid());raise exception 'Inactive organization write';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('fc.a')::uuid;i uuid:=current_setting('fc.i')::uuid;
begin
 if (select count(*) from sv_private.commercial_service_references where organization_id=a)<>54 then raise exception 'Cardinality';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='commercial_service_reference' and action='register')<>54 or (select count(*) from sv_private.audit_events where organization_id=a and entity_type='commercial_service_reference' and action='retire')<>1 then raise exception 'Audit cardinality';end if;
 if exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='commercial_service_reference' and details is distinct from '{"sandbox_only":true}'::jsonb) then raise exception 'Unexpected commercial audit details';end if;
 if not exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='commercial_service_reference' and action='retire' and entity_id=i::text and actor_user_id='00000000-0000-4000-8000-000000003393') then raise exception 'Audit attribution';end if;
 begin update sv_private.commercial_service_references set service_kind='other' where id=i;raise exception 'History changed';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.commercial_service_references where id=i;raise exception 'History deleted';exception when object_not_in_prerequisite_state then null;end;
 begin insert into sv_private.commercial_service_references(organization_id,client_id,service_code,service_kind,created_by,request_id) values(a,current_setting('fc.cb')::uuid,'FOR-01','guarding','00000000-0000-4000-8000-000000003391',gen_random_uuid());raise exception 'Foreign client FK bypass';exception when foreign_key_violation then null;end;
end $$;
rollback;
select 'F22.01 commercial catalog: opt-in, scoped FK, role denials, paging, immutable references, replay and atomic audit passed' as result;
