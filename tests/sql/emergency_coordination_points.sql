\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000002591','f20-owner@example.test',now()),
('00000000-0000-4000-8000-000000002592','f20-admin@example.test',now()),
('00000000-0000-4000-8000-000000002593','f20-guard@example.test',now()),
('00000000-0000-4000-8000-000000002594','f20-foreign-owner@example.test',now());
set local role service_role;
select set_config('f20.org',public.provision_organization('90000000-0000-4000-8000-000000002591','F20 synthetic A','00000000-0000-4000-8000-000000002591')::text,true);
select set_config('f20.foreign',public.provision_organization('90000000-0000-4000-8000-000000002594','F20 synthetic B','00000000-0000-4000-8000-000000002594')::text,true);
reset role;
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('f20.org')::uuid,'00000000-0000-4000-8000-000000002592','admin'),
(current_setting('f20.org')::uuid,'00000000-0000-4000-8000-000000002593','guard');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000002591',current_setting('f20.org')::uuid,'Synthetic A'),
('91000000-0000-4000-8000-000000002594',current_setting('f20.foreign')::uuid,'Synthetic B');
insert into public.sites(id,organization_id,client_id,name) values
('92000000-0000-4000-8000-000000002591',current_setting('f20.org')::uuid,'91000000-0000-4000-8000-000000002591','Synthetic A'),
('92000000-0000-4000-8000-000000002594',current_setting('f20.foreign')::uuid,'91000000-0000-4000-8000-000000002594','Synthetic B');
insert into auth.users(id,email,email_confirmed_at) values('00000000-0000-4000-8000-000000002595','f20-supervisor@example.test',now());
insert into public.organization_members(organization_id,user_id,role) values(current_setting('f20.org')::uuid,'00000000-0000-4000-8000-000000002595','supervisor');
insert into public.sites(id,organization_id,client_id,name) values('92000000-0000-4000-8000-000000002596',current_setting('f20.org')::uuid,'91000000-0000-4000-8000-000000002591','Second site A');
insert into public.site_assignments(organization_id,site_id,user_id) values(current_setting('f20.org')::uuid,'92000000-0000-4000-8000-000000002591','00000000-0000-4000-8000-000000002595');

insert into public.posts(id,organization_id,site_id,name) values
('93000000-0000-4000-8000-000000002591',current_setting('f20.org')::uuid,'92000000-0000-4000-8000-000000002591','Coordination A'),
('93000000-0000-4000-8000-000000002592',current_setting('f20.org')::uuid,'92000000-0000-4000-8000-000000002591','Coordination B'),
('93000000-0000-4000-8000-000000002596',current_setting('f20.org')::uuid,'92000000-0000-4000-8000-000000002596','Other site'),
('93000000-0000-4000-8000-000000002594',current_setting('f20.foreign')::uuid,'92000000-0000-4000-8000-000000002594','Foreign site');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002591',true);
do $$ declare a uuid:=current_setting('f20.org')::uuid;s uuid:='92000000-0000-4000-8000-000000002591';other uuid:='92000000-0000-4000-8000-000000002596';foreignsite uuid:='92000000-0000-4000-8000-000000002594';p uuid:='93000000-0000-4000-8000-000000002591';q uuid:='93000000-0000-4000-8000-000000002592';req uuid:=gen_random_uuid();i uuid;j uuid;m uuid;
begin
 if (select enabled from public.organization_modules where organization_id=a and module_key='emergencies') is distinct from false then raise exception 'Not opt-in';end if;
 begin perform public.list_emergency_coordination_points(a,s,null,'all');raise exception 'Disabled list';exception when insufficient_privilege then null;end;
 begin perform public.register_emergency_coordination_point(a,s,p,req);raise exception 'Disabled register';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key='emergencies';
 i:=public.register_emergency_coordination_point(a,s,p,req);
 if public.register_emergency_coordination_point(a,s,p,req) is distinct from i then raise exception 'Idempotency';end if;
 begin perform public.register_emergency_coordination_point(a,s,q,req);raise exception 'Altered retry';exception when unique_violation then null;end;
 begin perform public.register_emergency_coordination_point(a,s,p,gen_random_uuid());raise exception 'Duplicate active post';exception when unique_violation then null;end;
 begin perform public.register_emergency_coordination_point(a,other,p,gen_random_uuid());raise exception 'Cross-site post';exception when insufficient_privilege then null;end;
 begin perform public.register_emergency_coordination_point(a,foreignsite,'93000000-0000-4000-8000-000000002594',gen_random_uuid());raise exception 'Cross-tenant post';exception when insufficient_privilege then null;end;
 begin perform public.register_emergency_coordination_point(a,s,p,null);raise exception 'Missing request';exception when invalid_parameter_value then null;end;
 begin perform public.list_emergency_coordination_points(a,s,null,'bad');raise exception 'Invalid state';exception when invalid_parameter_value then null;end;
 perform public.retire_emergency_coordination_point(a,s,i);
 perform public.retire_emergency_coordination_point(a,s,i);
 if public.register_emergency_coordination_point(a,s,p,req) is distinct from i then raise exception 'Retired replay';end if;
 j:=public.register_emergency_coordination_point(a,s,p,gen_random_uuid());
 if j=i or (select count(*) from public.list_emergency_coordination_points(a,s,null,'active'))<>1 or (select count(*) from public.list_emergency_coordination_points(a,s,null,'retired'))<>1 then raise exception 'Versioned reenable';end if;
 if exists(select 1 from public.list_emergency_coordination_points(a,s,null,'all') x where (select count(*) from jsonb_object_keys(to_jsonb(x)))<>5 or to_jsonb(x) ?| array['organization_id','site_id','created_by','retired_by','request_id','contact_phone','incident_id']) then raise exception 'Projection';end if;
 select point_id into m from public.list_emergency_coordination_points(a,s,null,'all') limit 1;
 if (select count(*) from public.list_emergency_coordination_points(a,s,m,'all'))<>1 then raise exception 'Cursor';end if;
 begin perform public.retire_emergency_coordination_point(a,other,j);raise exception 'Cross-site retire';exception when insufficient_privilege then null;end;
 perform set_config('f20.old',i::text,true);perform set_config('f20.point',j::text,true);
end $$;
reset role;
create function sv_private.f20_test_reject_audit() returns trigger language plpgsql set search_path='' as $$
begin
 if new.entity_type='emergency_coordination_point' then raise exception 'Synthetic audit outage' using errcode='P2001';end if;
 return new;
end $$;
create trigger f20_test_reject_audit before insert on sv_private.audit_events for each row execute function sv_private.f20_test_reject_audit();
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002591',true);
do $$ declare a uuid:=current_setting('f20.org')::uuid;s uuid:='92000000-0000-4000-8000-000000002591';p uuid:='93000000-0000-4000-8000-000000002592';
begin
 begin perform public.register_emergency_coordination_point(a,s,p,gen_random_uuid());raise exception 'Registration without audit';exception when sqlstate 'P2001' then null;end;
 begin perform public.retire_emergency_coordination_point(a,s,current_setting('f20.point')::uuid);raise exception 'Retirement without audit';exception when sqlstate 'P2001' then null;end;
 if (select count(*) from public.list_emergency_coordination_points(a,s,null,'active'))<>1 or exists(select 1 from public.list_emergency_coordination_points(a,s,null,'all') where post_id=p) then raise exception 'Audit rollback failed';end if;
end $$;
reset role;
drop trigger f20_test_reject_audit on sv_private.audit_events;
drop function sv_private.f20_test_reject_audit();
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002592',true);
do $$ declare a uuid:=current_setting('f20.org')::uuid;s uuid:='92000000-0000-4000-8000-000000002596';
begin
 perform public.register_emergency_coordination_point(a,s,'93000000-0000-4000-8000-000000002596',gen_random_uuid());
 if (select count(*) from public.list_emergency_coordination_points(a,s,null,'all'))<>1 then raise exception 'Admin scope';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002595',true);
do $$ declare a uuid:=current_setting('f20.org')::uuid;s uuid:='92000000-0000-4000-8000-000000002591';
begin
 if (select count(*) from public.list_emergency_coordination_points(a,s,null,'all'))<>2 then raise exception 'Assigned supervisor';end if;
 begin perform public.list_emergency_coordination_points(a,'92000000-0000-4000-8000-000000002596',null,'all');raise exception 'Unassigned supervisor';exception when insufficient_privilege then null;end;
 begin perform public.register_emergency_coordination_point(a,s,'93000000-0000-4000-8000-000000002592',gen_random_uuid());raise exception 'Supervisor register';exception when insufficient_privilege then null;end;
 begin perform public.retire_emergency_coordination_point(a,s,current_setting('f20.point')::uuid);raise exception 'Supervisor retire';exception when insufficient_privilege then null;end;
end $$;
do $$ declare a uuid:=current_setting('f20.org')::uuid;s uuid:='92000000-0000-4000-8000-000000002591';u uuid;
begin
 foreach u in array array['00000000-0000-4000-8000-000000002593'::uuid,'00000000-0000-4000-8000-000000002594'::uuid,null::uuid] loop
  perform set_config('request.jwt.claim.sub',coalesce(u::text,''),true);
  begin perform public.list_emergency_coordination_points(a,s,null,'all');raise exception 'Unauthorized list';exception when insufficient_privilege then null;end;
  begin perform public.register_emergency_coordination_point(a,s,'93000000-0000-4000-8000-000000002592',gen_random_uuid());raise exception 'Unauthorized register';exception when insufficient_privilege then null;end;
  begin perform public.retire_emergency_coordination_point(a,s,current_setting('f20.point')::uuid);raise exception 'Unauthorized retire';exception when insufficient_privilege then null;end;
 end loop;
end $$;
reset role;
update public.organization_members set status='suspended' where organization_id=current_setting('f20.org')::uuid and user_id='00000000-0000-4000-8000-000000002592';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002592',true);
do $$ declare a uuid:=current_setting('f20.org')::uuid;s uuid:='92000000-0000-4000-8000-000000002591';
begin
 begin perform public.list_emergency_coordination_points(a,s,null,'all');raise exception 'Suspended admin';exception when insufficient_privilege then null;end;
end $$;
reset role;
update public.organization_modules set enabled=false where organization_id=current_setting('f20.org')::uuid and module_key='emergencies';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002591',true);
do $$ declare a uuid:=current_setting('f20.org')::uuid;s uuid:='92000000-0000-4000-8000-000000002591';
begin
 begin perform public.retire_emergency_coordination_point(a,s,current_setting('f20.point')::uuid);raise exception 'Disabled retirement';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('f20.org')::uuid;f text;r text;
begin
 if (select count(*) from sv_private.emergency_coordination_points where organization_id=a)<>3 then raise exception 'Wrong version count';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='emergency_coordination_point')<>4 or exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='emergency_coordination_point' and (select count(*) from jsonb_object_keys(details))<>2) then raise exception 'Audit projection';end if;
 begin update sv_private.emergency_coordination_points set retired_at=null,retired_by=null where id=current_setting('f20.old')::uuid;raise exception 'Reopened configuration';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.emergency_coordination_points where id=current_setting('f20.point')::uuid;raise exception 'Deleted point';exception when object_not_in_prerequisite_state then null;end;
 if not (select relrowsecurity from pg_class where oid='sv_private.emergency_coordination_points'::regclass) then raise exception 'Missing RLS';end if;
 foreach f in array array['register_emergency_coordination_point(uuid,uuid,uuid,uuid)','retire_emergency_coordination_point(uuid,uuid,uuid)','list_emergency_coordination_points(uuid,uuid,uuid,text)'] loop
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'public.'||f,'EXECUTE') is distinct from (r='authenticated') then raise exception 'RPC grant % %',f,r;end if;
  end loop;
 end loop;
 foreach r in array array['anon','authenticated','service_role'] loop
  if has_table_privilege(r,'sv_private.emergency_coordination_points','SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') or has_any_column_privilege(r,'sv_private.emergency_coordination_points','SELECT,INSERT,UPDATE,REFERENCES') or has_function_privilege(r,'sv_private.lock_emergency_manager(uuid,uuid)','EXECUTE') or has_function_privilege(r,'sv_private.emergency_coordination_point_access(uuid,uuid)','EXECUTE') or has_function_privilege(r,'sv_private.guard_emergency_coordination_point()','EXECUTE') or has_function_privilege(r,'sv_private.seed_emergencies_module()','EXECUTE') then raise exception 'Private grant %',r;end if;
 end loop;
end $$;
rollback;
select 'F20.01 opt-in, scoped coordination points, versioned retirement, role isolation, audit and grants passed' as result;
