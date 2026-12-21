\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000091','hp-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000092','hp-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000093','hp-guard@example.test',now()),
('00000000-0000-4000-8000-000000000094','hp-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000095','hp-supervisor@example.test',now()),
('00000000-0000-4000-8000-000000000096','hp-monitor@example.test',now());
set local role service_role;
select set_config('hp.a',public.provision_organization('90000000-0000-4000-8000-000000000091','Patrol A','00000000-0000-4000-8000-000000000091')::text,true);
select set_config('hp.b',public.provision_organization('90000000-0000-4000-8000-000000000092','Patrol B','00000000-0000-4000-8000-000000000092')::text,true);
reset role;
select set_config('hp.site','92000000-0000-4000-8000-000000000091',true);
select set_config('hp.other_site','92000000-0000-4000-8000-000000000092',true);
select set_config('hp.bsite','92000000-0000-4000-8000-000000000093',true);
select set_config('hp.post','93000000-0000-4000-8000-000000000091',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000093','guard'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000094','admin'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000095','supervisor'),
(current_setting('hp.a')::uuid,'00000000-0000-4000-8000-000000000096','monitor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000091',current_setting('hp.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000092',current_setting('hp.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('hp.site')::uuid,current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000091','Site A1'),
(current_setting('hp.other_site')::uuid,current_setting('hp.a')::uuid,'91000000-0000-4000-8000-000000000091','Site A2'),
(current_setting('hp.bsite')::uuid,current_setting('hp.b')::uuid,'91000000-0000-4000-8000-000000000092','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('hp.post')::uuid,current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000000092',current_setting('hp.a')::uuid,current_setting('hp.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000000093',current_setting('hp.b')::uuid,current_setting('hp.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000095'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000093'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000094'),
(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,'00000000-0000-4000-8000-000000000096');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;i uuid;j uuid;
begin
 if (select enabled from public.organization_modules where organization_id=a and module_key='equipment') is distinct from false then raise exception 'Equipment must be opt-in';end if;
 begin perform public.list_equipment(a,si,null,false);raise exception 'Disabled read';exception when insufficient_privilege then null;end;
 begin perform public.register_equipment(a,si,'EQ-1','Radio','radio');raise exception 'Disabled register';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key='equipment';
 i:=public.register_equipment(a,si,'eq-1','Radio A','radio');
 if public.register_equipment(a,si,' EQ-1 ',' Radio A ','radio') is distinct from i then raise exception 'Retry not idempotent';end if;
 j:=public.register_equipment(a,si,'EQ-2','Light','flashlight');
 if (select count(*) from public.list_equipment(a,si,'EQ-1',false))<>1 then raise exception 'Cursor mismatch';end if;
 begin perform public.register_equipment(a,si,'EQ-1','Changed','radio');raise exception 'Duplicate code accepted';exception when unique_violation then null;end;
 begin perform public.register_equipment(a,si,'bad code','Name','radio');raise exception 'Invalid code';exception when invalid_parameter_value then null;end;
 begin perform public.register_equipment(a,current_setting('hp.bsite')::uuid,'EQ-3','Foreign','other');raise exception 'Foreign site write';exception when insufficient_privilege then null;end;
 perform set_config('hp.asset',i::text,true);perform set_config('hp.asset2',j::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000094',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;
begin
 if public.register_equipment(a,si,'EQ-2','Light','flashlight') is distinct from current_setting('hp.asset2')::uuid then raise exception 'Admin retry';end if;
 if (select count(*) from public.list_equipment(a,si,null,false))<>2 then raise exception 'Admin read';end if;
 update public.organization_modules set enabled=false where organization_id=a and module_key='equipment';
 if found then raise exception 'Admin changed module';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;
begin
 if (select count(*) from public.list_equipment(a,si,null,false))<>2 then raise exception 'Supervisor scope';end if;
 begin perform public.list_equipment(a,current_setting('hp.other_site')::uuid,null,false);raise exception 'Unassigned site';exception when insufficient_privilege then null;end;
 begin perform public.register_equipment(a,si,'EQ-3','No','other');raise exception 'Supervisor register';exception when insufficient_privilege then null;end;
 begin perform public.retire_equipment(a,current_setting('hp.asset')::uuid);raise exception 'Supervisor retire';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
do $$ begin
 begin perform public.list_equipment(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,null,false);raise exception 'Guard catalog';exception when insufficient_privilege then null;end;
 begin perform 1 from sv_private.equipment_assets;raise exception 'Direct read';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000092',true);
do $$ declare b uuid:=current_setting('hp.b')::uuid;si uuid:=current_setting('hp.bsite')::uuid;
begin
 update public.organization_modules set enabled=true where organization_id=b and module_key='equipment';
 perform public.register_equipment(b,si,'EQ-1','Independent code','radio');
 begin perform public.list_equipment(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,null,true);raise exception 'Cross tenant read';exception when insufficient_privilege then null;end;
 begin perform public.retire_equipment(b,current_setting('hp.asset')::uuid);raise exception 'Cross tenant retire';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;i uuid:=current_setting('hp.asset')::uuid;
begin
 perform public.retire_equipment(a,i);perform public.retire_equipment(a,i);
 if (select count(*) from public.list_equipment(a,si,null,false))<>1 or not exists(select 1 from public.list_equipment(a,si,null,true) x where x.asset_id=i and x.retired) then raise exception 'Retirement missing';end if;
 begin perform public.register_equipment(a,si,'EQ-1','Radio A','radio');raise exception 'Retired code reused';exception when unique_violation then null;end;
 update public.organization_modules set enabled=false where organization_id=a and module_key='equipment';
 begin perform public.retire_equipment(a,current_setting('hp.asset2')::uuid);raise exception 'Disabled retire';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key='equipment';
end $$;
reset role;
delete from public.site_assignments where organization_id=current_setting('hp.a')::uuid and user_id='00000000-0000-4000-8000-000000000095';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$ begin
 begin perform public.list_equipment(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,null,true);raise exception 'Revoked supervisor';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('hp.a')::uuid;r text;f text;priv text;
begin
 if (select count(*) from sv_private.equipment_assets where organization_id=a)<>2 then raise exception 'History lost';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='equipment_asset')<>3 then raise exception 'Wrong audit count';end if;
 if exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='equipment_asset' and (details ? 'name' or details ? 'asset_code')) then raise exception 'Unnecessary audit disclosure';end if;
 if not (select relrowsecurity from pg_class where oid='sv_private.equipment_assets'::regclass) then raise exception 'No RLS';end if;
 foreach f in array array['register_equipment(uuid,uuid,text,text,text)','retire_equipment(uuid,uuid)','list_equipment(uuid,uuid,text,boolean)'] loop
  if not has_function_privilege('authenticated','public.'||f,'EXECUTE') or has_function_privilege('anon','public.'||f,'EXECUTE') or has_function_privilege('service_role','public.'||f,'EXECUTE') then raise exception 'RPC grant %',f;end if;
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) as setting(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
 end loop;
 foreach r in array array['anon','authenticated','service_role'] loop
  foreach priv in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
   if has_table_privilege(r,'sv_private.equipment_assets',priv) then raise exception 'Direct grant % %',r,priv;end if;
  end loop;
  foreach f in array array['equipment_access(uuid,uuid)','lock_equipment_manager(uuid)','seed_equipment_module()'] loop
   if has_function_privilege(r,'sv_private.'||f,'EXECUTE') then raise exception 'Helper grant % %',r,f;end if;
  end loop;
 end loop;
end $$;
rollback;
select 'F08.01 equipment checks passed' as result;
