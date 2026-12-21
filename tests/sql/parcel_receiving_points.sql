\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000001991','f19-owner@example.test',now()),
('00000000-0000-4000-8000-000000001992','f19-admin@example.test',now()),
('00000000-0000-4000-8000-000000001993','f19-guard@example.test',now()),
('00000000-0000-4000-8000-000000001994','f19-foreign-owner@example.test',now());
set local role service_role;
select set_config('f19.org',public.provision_organization('90000000-0000-4000-8000-000000001991','F19 synthetic A','00000000-0000-4000-8000-000000001991')::text,true);
select set_config('f19.foreign',public.provision_organization('90000000-0000-4000-8000-000000001994','F19 synthetic B','00000000-0000-4000-8000-000000001994')::text,true);
reset role;
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('f19.org')::uuid,'00000000-0000-4000-8000-000000001992','admin'),
(current_setting('f19.org')::uuid,'00000000-0000-4000-8000-000000001993','guard');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000001991',current_setting('f19.org')::uuid,'Synthetic A'),
('91000000-0000-4000-8000-000000001994',current_setting('f19.foreign')::uuid,'Synthetic B');
insert into public.sites(id,organization_id,client_id,name) values
('92000000-0000-4000-8000-000000001991',current_setting('f19.org')::uuid,'91000000-0000-4000-8000-000000001991','Synthetic A'),
('92000000-0000-4000-8000-000000001994',current_setting('f19.foreign')::uuid,'91000000-0000-4000-8000-000000001994','Synthetic B');
insert into auth.users(id,email,email_confirmed_at) values('00000000-0000-4000-8000-000000001995','f19-supervisor@example.test',now());
insert into public.organization_members(organization_id,user_id,role) values(current_setting('f19.org')::uuid,'00000000-0000-4000-8000-000000001995','supervisor');
insert into public.sites(id,organization_id,client_id,name) values('92000000-0000-4000-8000-000000001996',current_setting('f19.org')::uuid,'91000000-0000-4000-8000-000000001991','Second site A');
insert into public.site_assignments(organization_id,site_id,user_id) values(current_setting('f19.org')::uuid,'92000000-0000-4000-8000-000000001991','00000000-0000-4000-8000-000000001995');

insert into public.posts(id,organization_id,site_id,name) values
('93000000-0000-4000-8000-000000001991',current_setting('f19.org')::uuid,'92000000-0000-4000-8000-000000001991','Reception A'),
('93000000-0000-4000-8000-000000001992',current_setting('f19.org')::uuid,'92000000-0000-4000-8000-000000001991','Reception B'),
('93000000-0000-4000-8000-000000001996',current_setting('f19.org')::uuid,'92000000-0000-4000-8000-000000001996','Other site'),
('93000000-0000-4000-8000-000000001994',current_setting('f19.foreign')::uuid,'92000000-0000-4000-8000-000000001994','Foreign site');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001991',true);
do $$ declare a uuid:=current_setting('f19.org')::uuid;s uuid:='92000000-0000-4000-8000-000000001991';other uuid:='92000000-0000-4000-8000-000000001996';foreignsite uuid:='92000000-0000-4000-8000-000000001994';p uuid:='93000000-0000-4000-8000-000000001991';q uuid:='93000000-0000-4000-8000-000000001992';req uuid:=gen_random_uuid();i uuid;j uuid;m uuid;
begin
 if (select enabled from public.organization_modules where organization_id=a and module_key='parcels') is distinct from false then raise exception 'Not opt-in';end if;
 begin perform public.list_parcel_receiving_points(a,s,null,'all');raise exception 'Disabled list';exception when insufficient_privilege then null;end;
 begin perform public.register_parcel_receiving_point(a,s,p,req);raise exception 'Disabled register';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key='parcels';
 i:=public.register_parcel_receiving_point(a,s,p,req);
 if public.register_parcel_receiving_point(a,s,p,req) is distinct from i then raise exception 'Idempotency';end if;
 begin perform public.register_parcel_receiving_point(a,s,q,req);raise exception 'Altered retry';exception when unique_violation then null;end;
 begin perform public.register_parcel_receiving_point(a,s,p,gen_random_uuid());raise exception 'Duplicate active post';exception when unique_violation then null;end;
 begin perform public.register_parcel_receiving_point(a,other,p,gen_random_uuid());raise exception 'Cross-site post';exception when insufficient_privilege then null;end;
 begin perform public.register_parcel_receiving_point(a,foreignsite,'93000000-0000-4000-8000-000000001994',gen_random_uuid());raise exception 'Cross-tenant post';exception when insufficient_privilege then null;end;
 begin perform public.register_parcel_receiving_point(a,s,p,null);raise exception 'Missing request';exception when invalid_parameter_value then null;end;
 begin perform public.list_parcel_receiving_points(a,s,null,'bad');raise exception 'Invalid state';exception when invalid_parameter_value then null;end;
 perform public.retire_parcel_receiving_point(a,s,i);
 perform public.retire_parcel_receiving_point(a,s,i);
 if public.register_parcel_receiving_point(a,s,p,req) is distinct from i then raise exception 'Retired replay';end if;
 j:=public.register_parcel_receiving_point(a,s,p,gen_random_uuid());
 if j=i or (select count(*) from public.list_parcel_receiving_points(a,s,null,'active'))<>1 or (select count(*) from public.list_parcel_receiving_points(a,s,null,'retired'))<>1 then raise exception 'Versioned reenable';end if;
 if exists(select 1 from public.list_parcel_receiving_points(a,s,null,'all') x where (select count(*) from jsonb_object_keys(to_jsonb(x)))<>5 or to_jsonb(x) ?| array['organization_id','site_id','created_by','retired_by','request_id','recipient','tracking_number']) then raise exception 'Projection';end if;
 select point_id into m from public.list_parcel_receiving_points(a,s,null,'all') limit 1;
 if (select count(*) from public.list_parcel_receiving_points(a,s,m,'all'))<>1 then raise exception 'Cursor';end if;
 begin perform public.retire_parcel_receiving_point(a,other,j);raise exception 'Cross-site retire';exception when insufficient_privilege then null;end;
 perform set_config('f19.old',i::text,true);perform set_config('f19.point',j::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001992',true);
do $$ declare a uuid:=current_setting('f19.org')::uuid;s uuid:='92000000-0000-4000-8000-000000001996';
begin
 perform public.register_parcel_receiving_point(a,s,'93000000-0000-4000-8000-000000001996',gen_random_uuid());
 if (select count(*) from public.list_parcel_receiving_points(a,s,null,'all'))<>1 then raise exception 'Admin scope';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001995',true);
do $$ declare a uuid:=current_setting('f19.org')::uuid;s uuid:='92000000-0000-4000-8000-000000001991';
begin
 if (select count(*) from public.list_parcel_receiving_points(a,s,null,'all'))<>2 then raise exception 'Assigned supervisor';end if;
 begin perform public.list_parcel_receiving_points(a,'92000000-0000-4000-8000-000000001996',null,'all');raise exception 'Unassigned supervisor';exception when insufficient_privilege then null;end;
 begin perform public.register_parcel_receiving_point(a,s,'93000000-0000-4000-8000-000000001992',gen_random_uuid());raise exception 'Supervisor register';exception when insufficient_privilege then null;end;
 begin perform public.retire_parcel_receiving_point(a,s,current_setting('f19.point')::uuid);raise exception 'Supervisor retire';exception when insufficient_privilege then null;end;
end $$;
do $$ declare a uuid:=current_setting('f19.org')::uuid;s uuid:='92000000-0000-4000-8000-000000001991';u uuid;
begin
 foreach u in array array['00000000-0000-4000-8000-000000001993'::uuid,'00000000-0000-4000-8000-000000001994'::uuid,null::uuid] loop
  perform set_config('request.jwt.claim.sub',coalesce(u::text,''),true);
  begin perform public.list_parcel_receiving_points(a,s,null,'all');raise exception 'Unauthorized list';exception when insufficient_privilege then null;end;
  begin perform public.register_parcel_receiving_point(a,s,'93000000-0000-4000-8000-000000001992',gen_random_uuid());raise exception 'Unauthorized register';exception when insufficient_privilege then null;end;
  begin perform public.retire_parcel_receiving_point(a,s,current_setting('f19.point')::uuid);raise exception 'Unauthorized retire';exception when insufficient_privilege then null;end;
 end loop;
end $$;
reset role;
update public.organization_members set status='suspended' where organization_id=current_setting('f19.org')::uuid and user_id='00000000-0000-4000-8000-000000001992';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001992',true);
do $$ declare a uuid:=current_setting('f19.org')::uuid;s uuid:='92000000-0000-4000-8000-000000001991';
begin
 begin perform public.list_parcel_receiving_points(a,s,null,'all');raise exception 'Suspended admin';exception when insufficient_privilege then null;end;
end $$;
reset role;
update public.organization_modules set enabled=false where organization_id=current_setting('f19.org')::uuid and module_key='parcels';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001991',true);
do $$ declare a uuid:=current_setting('f19.org')::uuid;s uuid:='92000000-0000-4000-8000-000000001991';
begin
 begin perform public.retire_parcel_receiving_point(a,s,current_setting('f19.point')::uuid);raise exception 'Disabled retirement';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('f19.org')::uuid;f text;r text;
begin
 if (select count(*) from sv_private.parcel_receiving_points where organization_id=a)<>3 then raise exception 'Wrong version count';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='parcel_receiving_point')<>4 or exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='parcel_receiving_point' and (select count(*) from jsonb_object_keys(details))<>2) then raise exception 'Audit projection';end if;
 begin update sv_private.parcel_receiving_points set retired_at=null,retired_by=null where id=current_setting('f19.old')::uuid;raise exception 'Reopened configuration';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.parcel_receiving_points where id=current_setting('f19.point')::uuid;raise exception 'Deleted point';exception when object_not_in_prerequisite_state then null;end;
 if not (select relrowsecurity from pg_class where oid='sv_private.parcel_receiving_points'::regclass) then raise exception 'Missing RLS';end if;
 foreach f in array array['register_parcel_receiving_point(uuid,uuid,uuid,uuid)','retire_parcel_receiving_point(uuid,uuid,uuid)','list_parcel_receiving_points(uuid,uuid,uuid,text)'] loop
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'public.'||f,'EXECUTE') is distinct from (r='authenticated') then raise exception 'RPC grant % %',f,r;end if;
  end loop;
 end loop;
 foreach r in array array['anon','authenticated','service_role'] loop
  if has_table_privilege(r,'sv_private.parcel_receiving_points','SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') or has_any_column_privilege(r,'sv_private.parcel_receiving_points','SELECT,INSERT,UPDATE,REFERENCES') or has_function_privilege(r,'sv_private.lock_parcel_manager(uuid,uuid)','EXECUTE') or has_function_privilege(r,'sv_private.parcel_receiving_point_access(uuid,uuid)','EXECUTE') or has_function_privilege(r,'sv_private.guard_parcel_receiving_point()','EXECUTE') or has_function_privilege(r,'sv_private.seed_parcels_module()','EXECUTE') then raise exception 'Private grant %',r;end if;
 end loop;
end $$;
rollback;
select 'F19.01 opt-in, scoped receiving points, versioned retirement, role isolation, audit and grants passed' as result;
