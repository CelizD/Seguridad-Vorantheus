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
do $$ declare f text;r text;t text;
begin
 foreach f in array array['create_commercial_proposal(uuid,uuid,uuid,text,integer,bigint,text,text,date,uuid)','revise_commercial_proposal(uuid,uuid,uuid,integer,integer,bigint,text,text,date,uuid)','list_commercial_proposals(uuid,uuid,uuid)','list_commercial_proposal_versions(uuid,uuid,uuid,integer)'] loop
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'Unsafe RPC %',f;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'public.'||f,'EXECUTE') is distinct from (r='authenticated') then raise exception 'Grant % %',r,f;end if;
  end loop;
 end loop;
 foreach t in array array['commercial_proposals','commercial_proposal_versions'] loop
  if not exists(select 1 from pg_class where oid=to_regclass('sv_private.'||t) and relrowsecurity) then raise exception 'Missing RLS';end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_table_privilege(r,'sv_private.'||t,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') or has_any_column_privilege(r,'sv_private.'||t,'SELECT,INSERT,UPDATE,REFERENCES') then raise exception 'Direct access % %',r,t;end if;
  end loop;
 end loop;
 foreach f in array array['guard_commercial_proposal()','guard_commercial_proposal_version()','validate_commercial_proposal_terms(integer,bigint,text,text,date,uuid)'] loop
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'sv_private.'||f,'EXECUTE') then raise exception 'Private helper exposed';end if;
  end loop;
 end loop;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003391',true);
do $$ declare a uuid:=current_setting('fc.a')::uuid;c uuid:=current_setting('fc.c')::uuid;c2 uuid:=current_setting('fc.c2')::uuid;ref uuid;p uuid;k uuid:=gen_random_uuid();v uuid;rk uuid:=gen_random_uuid();n integer;
begin
 begin perform public.list_commercial_proposals(a,c);raise exception 'Disabled list';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key='commercial';
 ref:=public.register_commercial_service_reference(a,c,'PROP-REF','guarding',gen_random_uuid());
 perform set_config('fp.ref',ref::text,true);
 p:=public.create_commercial_proposal(a,c,ref,'P-01',2,125050,'MXN','month','2027-06-01',k);
 if public.create_commercial_proposal(a,c,ref,'P-01',2,125050,'MXN','month','2027-06-01',k) is distinct from p then raise exception 'Create replay';end if;
 begin perform public.create_commercial_proposal(a,c,ref,'P-01',3,125050,'MXN','month','2027-06-01',k);raise exception 'Changed replay';exception when unique_violation then null;end;
 begin perform public.create_commercial_proposal(a,c,ref,'P-02',2,125050,'MXN','month','2027-06-01',k);raise exception 'Different code replay';exception when unique_violation then null;end;
 begin perform public.create_commercial_proposal(a,c2,ref,'P-01',2,125050,'MXN','month','2027-06-01',gen_random_uuid());raise exception 'Wrong client reference';exception when insufficient_privilege then null;end;
 begin perform public.create_commercial_proposal(a,c,ref,'P-01',2,125050,'MXN','month','2027-06-01',gen_random_uuid());raise exception 'Duplicate code';exception when unique_violation then null;end;
 foreach n in array array[null::integer,0,-1,1001] loop
  begin perform public.create_commercial_proposal(a,c,ref,'BAD-01',n,1,'MXN','month','2027-06-01',gen_random_uuid());raise exception 'Invalid quantity';exception when invalid_parameter_value then null;end;
 end loop;
 begin perform public.create_commercial_proposal(a,c,ref,'BAD-01',1,-1,'MXN','month','2027-06-01',gen_random_uuid());raise exception 'Negative price';exception when invalid_parameter_value then null;end;
 begin perform public.create_commercial_proposal(a,c,ref,'BAD-01',1,1000000001,'MXN','month','2027-06-01',gen_random_uuid());raise exception 'Oversized price';exception when invalid_parameter_value then null;end;
 begin perform public.create_commercial_proposal(a,c,ref,'BAD-01',1,1,'EUR','month','2027-06-01',gen_random_uuid());raise exception 'Currency';exception when invalid_parameter_value then null;end;
 begin perform public.create_commercial_proposal(a,c,ref,'BAD-01',1,1,'MXN','year','2027-06-01',gen_random_uuid());raise exception 'Unit';exception when invalid_parameter_value then null;end;
 begin perform public.create_commercial_proposal(a,c,ref,'BAD-01',1,1,'MXN','month','infinity',gen_random_uuid());raise exception 'Infinite validity';exception when invalid_parameter_value then null;end;
 begin perform public.create_commercial_proposal(a,c,ref,'BAD-01',1,1,'MXN','month','2027-06-01',null);raise exception 'Missing request';exception when invalid_parameter_value then null;end;
 if not exists(select 1 from public.list_commercial_proposal_versions(a,c,p) where version=1 and total_minor=250100 and simulation_only) then raise exception 'Exact total';end if;
 v:=public.revise_commercial_proposal(a,c,p,1,1000,1000000000,'USD','shift','2027-07-01',rk);
 if public.revise_commercial_proposal(a,c,p,1,1000,1000000000,'USD','shift','2027-07-01',rk) is distinct from v then raise exception 'Revision replay';end if;
 begin perform public.revise_commercial_proposal(a,c,p,1,1,1,'MXN','month','2027-06-01',gen_random_uuid());raise exception 'Stale write';exception when serialization_failure then null;end;
 begin perform public.revise_commercial_proposal(a,c,p,2,1,1,'MXN','month','2027-06-01',rk);raise exception 'Changed revision replay';exception when unique_violation then null;end;
 if not exists(select 1 from public.list_commercial_proposal_versions(a,c,p) where version=2 and total_minor=1000000000000 and simulation_only) then raise exception 'Bound arithmetic';end if;
 if (select count(*) from public.list_commercial_proposal_versions(a,c,p,2))<>1 then raise exception 'History cursor';end if;
 if (select count(*) from public.list_commercial_proposals(a,c))<>1 or not exists(select 1 from public.list_commercial_proposals(a,c) where current_version=2 and simulation_only) then raise exception 'Current head';end if;
 if exists(select 1 from public.list_commercial_proposal_versions(a,c,p) x where to_jsonb(x) ?| array['created_by','request_id','organization_id','client_id']) then raise exception 'Private fields';end if;
 begin perform public.list_commercial_proposal_versions(a,c2,p);raise exception 'Foreign client history';exception when insufficient_privilege then null;end;
 perform set_config('fp.p',p::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003394',true);
do $$ begin
 begin perform public.list_commercial_proposals(current_setting('fc.a')::uuid,current_setting('fc.c')::uuid);raise exception 'Operations list';exception when insufficient_privilege then null;end;
 begin perform public.revise_commercial_proposal(current_setting('fc.a')::uuid,current_setting('fc.c')::uuid,current_setting('fp.p')::uuid,2,1,1,'MXN','month','2027-06-01',gen_random_uuid());raise exception 'Operations revise';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003392',true);
do $$ begin
 begin perform public.list_commercial_proposal_versions(current_setting('fc.a')::uuid,current_setting('fc.c')::uuid,current_setting('fp.p')::uuid);raise exception 'Foreign tenant history';exception when insufficient_privilege then null;end;
end $$;
reset role;
create function sv_private.fp_reject_audit() returns trigger language plpgsql set search_path='' as $$
begin if new.entity_type='commercial_proposal' then raise exception 'Synthetic audit outage' using errcode='P2202';end if;return new;end $$;
create trigger fp_reject_audit before insert on sv_private.audit_events for each row execute function sv_private.fp_reject_audit();
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003393',true);
do $$ declare a uuid:=current_setting('fc.a')::uuid;c uuid:=current_setting('fc.c')::uuid;p uuid:=current_setting('fp.p')::uuid;
begin
 begin perform public.revise_commercial_proposal(a,c,p,2,1,1,'MXN','month','2027-06-01',gen_random_uuid());raise exception 'Revise without audit';exception when sqlstate 'P2202' then null;end;
 begin perform public.create_commercial_proposal(a,c,current_setting('fp.ref')::uuid,'P-NEW',1,1,'MXN','month','2027-06-01',gen_random_uuid());raise exception 'Create without audit';exception when sqlstate 'P2202' then null;end;
 if (select count(*) from public.list_commercial_proposals(a,c))<>1 or (select count(*) from public.list_commercial_proposal_versions(a,c,p))<>2 then raise exception 'Audit rollback';end if;
end $$;
reset role;
drop trigger fp_reject_audit on sv_private.audit_events;
drop function sv_private.fp_reject_audit();
set local role authenticated;
do $$ declare a uuid:=current_setting('fc.a')::uuid;c uuid:=current_setting('fc.c')::uuid;p uuid:=current_setting('fp.p')::uuid;r uuid:=current_setting('fp.ref')::uuid;
begin
 perform public.retire_commercial_service_reference(a,c,r);
 begin perform public.revise_commercial_proposal(a,c,p,2,1,1,'MXN','month','2027-06-01',gen_random_uuid());raise exception 'Retired revise';exception when insufficient_privilege then null;end;
 begin perform public.create_commercial_proposal(a,c,r,'P-NEW',1,1,'MXN','month','2027-06-01',gen_random_uuid());raise exception 'Retired create';exception when insufficient_privilege then null;end;
 if not exists(select 1 from public.list_commercial_proposals(a,c) where reference_retired) or (select count(*) from public.list_commercial_proposal_versions(a,c,p))<>2 then raise exception 'Retired history';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003391',true);
update public.organization_modules set enabled=false where organization_id=current_setting('fc.a')::uuid and module_key='commercial';
do $$ begin
 begin perform public.list_commercial_proposal_versions(current_setting('fc.a')::uuid,current_setting('fc.c')::uuid,current_setting('fp.p')::uuid);raise exception 'Disabled history';exception when insufficient_privilege then null;end;
end $$;
reset role;
set constraints all immediate;
do $$ declare a uuid:=current_setting('fc.a')::uuid;p uuid:=current_setting('fp.p')::uuid;
begin
 if (select count(*) from sv_private.commercial_proposals where organization_id=a)<>1 or (select count(*) from sv_private.commercial_proposal_versions where proposal_id=p)<>2 then raise exception 'Version cardinality';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='commercial_proposal')<>2 then raise exception 'Audit cardinality';end if;
 if exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='commercial_proposal' and (details ?| array['client_id','currency','total_minor','unit_price_minor','proposal_code'])) then raise exception 'Audit data leak';end if;
 begin insert into sv_private.commercial_proposals(organization_id,client_id,reference_id,proposal_code,created_by) values(a,current_setting('fc.c')::uuid,current_setting('fp.ref')::uuid,'NO-HEAD','00000000-0000-4000-8000-000000003391');raise exception 'Missing head allowed';exception when foreign_key_violation then null;end;
 begin insert into sv_private.commercial_proposals(organization_id,client_id,reference_id,proposal_code,created_by) values(a,current_setting('fc.c2')::uuid,current_setting('fp.ref')::uuid,'BAD-SCOPE','00000000-0000-4000-8000-000000003391');raise exception 'Cross-client root allowed';exception when foreign_key_violation then null;end;
 begin insert into sv_private.commercial_proposal_versions(organization_id,client_id,proposal_id,version,quantity,unit_price_minor,currency,billing_unit,valid_until,created_by,request_id) values(a,current_setting('fc.c')::uuid,p,99,1,1,'MXN','month','2027-06-01','00000000-0000-4000-8000-000000003391',gen_random_uuid());raise exception 'Version ahead of head allowed';exception when object_not_in_prerequisite_state then null;end;
 begin insert into sv_private.commercial_proposals(organization_id,client_id,reference_id,proposal_code,created_by,current_version) values(a,current_setting('fc.c')::uuid,current_setting('fp.ref')::uuid,'SKIP-HEAD','00000000-0000-4000-8000-000000003391',3);raise exception 'Skipped initial version';exception when object_not_in_prerequisite_state then null;end;
 begin update sv_private.commercial_proposals set proposal_code='CHANGED' where id=p;raise exception 'Mutable root';exception when object_not_in_prerequisite_state then null;end;
 begin update sv_private.commercial_proposal_versions set quantity=1 where proposal_id=p;raise exception 'Mutable version';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.commercial_proposal_versions where proposal_id=p;raise exception 'Deleted version';exception when object_not_in_prerequisite_state then null;end;
end $$;
rollback;
select 'F22.02 drafts: grants, tenant/client scope, exact arithmetic, replay, immutable history, retirement and atomic audit passed' as result;
