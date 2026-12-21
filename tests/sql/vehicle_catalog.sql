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
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;i uuid;j uuid;k uuid:=gen_random_uuid();
begin
 if (select enabled from public.organization_modules where organization_id=a and module_key='vehicles') is distinct from false then raise exception 'Module not opt-in';end if;
 begin perform public.list_vehicles(a,si,null,'all',null,null);raise exception 'Disabled read';exception when insufficient_privilege then null;end;
 begin perform public.register_vehicle(a,si,k,'V-01','ABC-123','MX','BC','car','visitor');raise exception 'Disabled register';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key='vehicles';
 i:=public.register_vehicle(a,si,k,' v-01 ',' ab-123 c ','mx','bc','car','visitor');
 if public.register_vehicle(a,si,k,'V-01','AB123C','MX','BC','car','visitor') is distinct from i then raise exception 'Idempotency failed';end if;
 begin perform public.register_vehicle(a,si,k,'V-02','XYZ','MX','BC','car','visitor');raise exception 'Altered retry accepted';exception when unique_violation then null;end;
 begin perform public.register_vehicle(a,si,gen_random_uuid(),'V-02','AB 123-C','MX','BC','car','visitor');raise exception 'Canonical plate duplicated';exception when unique_violation then null;end;
 begin perform public.register_vehicle(a,si,gen_random_uuid(),'V-01','OTHER','MX','BC','car','visitor');raise exception 'Code duplicated';exception when unique_violation then null;end;
 j:=public.register_vehicle(a,si,gen_random_uuid(),'V-02','AB123C','US','CA','pickup','supplier');
 perform public.register_vehicle(a,current_setting('hp.other_site')::uuid,gen_random_uuid(),'V-03','OTHER','MX','BC','van','contractor');
 if not exists(select 1 from public.list_vehicles(a,si,null,'active','car','visitor') where vehicle_id=i and plate='AB123C' and country_code='MX' and region_code='BC' and vehicle_code='V-01') then raise exception 'Normalization or filters incorrect';end if;
 if (select count(*) from public.list_vehicles(a,si,'V-01','all',null,null))<>1 or (select count(*) from public.list_vehicles(a,si,null,'all',null,null))<>2 then raise exception 'Cursor or site scope';end if;
 begin perform public.register_vehicle(a,si,gen_random_uuid(),'V-04','---','MX','BC','car','visitor');raise exception 'Blank plate accepted';exception when invalid_parameter_value then null;end;
 begin perform public.register_vehicle(a,si,gen_random_uuid(),'V-04','AB/C','MX','BC','car','visitor');raise exception 'Invalid plate accepted';exception when invalid_parameter_value then null;end;
 begin perform public.register_vehicle(a,si,gen_random_uuid(),'V-04','ABCD','MEX','BC','car','visitor');raise exception 'Invalid country accepted';exception when invalid_parameter_value then null;end;
 begin perform public.register_vehicle(a,si,gen_random_uuid(),'V-04','ABCD','MX','BC','unknown','visitor');raise exception 'Invalid type accepted';exception when invalid_parameter_value then null;end;
 begin perform public.list_vehicles(a,si,null,'all',null,'unknown');raise exception 'Invalid filter accepted';exception when invalid_parameter_value then null;end;
 begin perform public.register_vehicle(a,current_setting('hp.bsite')::uuid,gen_random_uuid(),'V-04','XYZ','MX','BC','car','visitor');raise exception 'Foreign site write';exception when insufficient_privilege then null;end;
 perform set_config('vh.id',i::text,true);perform set_config('vh.id2',j::text,true);perform set_config('vh.request',k::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000094',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;
begin
 if (select count(*) from public.list_vehicles(a,si,null,'all',null,null))<>2 then raise exception 'Admin read';end if;
 perform public.register_vehicle(a,si,gen_random_uuid(),'V-04','TST-4','MX','BC','truck','company');
 update public.organization_modules set enabled=false where organization_id=a and module_key='vehicles';
 if found then raise exception 'Admin changed module';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;
begin
 if (select count(*) from public.list_vehicles(a,si,null,'all',null,null))<>3 then raise exception 'Supervisor scope';end if;
 begin perform public.list_vehicles(a,current_setting('hp.other_site')::uuid,null,'all',null,null);raise exception 'Unassigned site';exception when insufficient_privilege then null;end;
 begin perform public.register_vehicle(a,si,gen_random_uuid(),'V-05','TST-5','MX','BC','car','visitor');raise exception 'Supervisor register';exception when insufficient_privilege then null;end;
 begin perform public.retire_vehicle(a,si,current_setting('vh.id')::uuid);raise exception 'Supervisor retire';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
do $$ begin
 begin perform public.list_vehicles(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,null,'all',null,null);raise exception 'Guard catalog';exception when insufficient_privilege then null;end;
 begin perform 1 from sv_private.vehicles;raise exception 'Direct read';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000092',true);
do $$ declare b uuid:=current_setting('hp.b')::uuid;si uuid:=current_setting('hp.bsite')::uuid;
begin
 update public.organization_modules set enabled=true where organization_id=b and module_key='vehicles';
 perform public.register_vehicle(b,si,gen_random_uuid(),'V-01','AB123C','MX','BC','car','visitor');
 begin perform public.list_vehicles(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,null,'all',null,null);raise exception 'Cross tenant read';exception when insufficient_privilege then null;end;
 begin perform public.retire_vehicle(b,si,current_setting('vh.id')::uuid);raise exception 'Cross tenant retire';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;i uuid:=current_setting('vh.id')::uuid;
begin
 begin perform public.retire_vehicle(a,current_setting('hp.other_site')::uuid,i);raise exception 'Wrong site retire';exception when insufficient_privilege then null;end;
 perform public.retire_vehicle(a,si,i);perform public.retire_vehicle(a,si,i);
 if (select count(*) from public.list_vehicles(a,si,null,'active',null,null))<>2 or not exists(select 1 from public.list_vehicles(a,si,null,'retired',null,null) where vehicle_id=i and retired_at is not null) then raise exception 'Retirement missing';end if;
 if public.register_vehicle(a,si,current_setting('vh.request')::uuid,'V-01','AB123C','MX','BC','car','visitor') is distinct from i then raise exception 'Original receipt lost';end if;
 begin perform public.register_vehicle(a,si,gen_random_uuid(),'NEW','AB123C','MX','BC','car','visitor');raise exception 'Retired plate reused';exception when unique_violation then null;end;
 update public.organization_modules set enabled=false where organization_id=a and module_key='vehicles';
 begin perform public.retire_vehicle(a,si,current_setting('vh.id2')::uuid);raise exception 'Disabled retire';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key='vehicles';
end $$;
reset role;
delete from public.site_assignments where organization_id=current_setting('hp.a')::uuid and user_id='00000000-0000-4000-8000-000000000095';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$ begin
 begin perform public.list_vehicles(current_setting('hp.a')::uuid,current_setting('hp.site')::uuid,null,'all',null,null);raise exception 'Revoked supervisor';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('hp.a')::uuid;i uuid:=current_setting('vh.id')::uuid;r text;f text;priv text;
begin
 if (select count(*) from sv_private.vehicles where organization_id=a)<>4 then raise exception 'History lost';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='vehicle')<>5 then raise exception 'Wrong audit count';end if;
 if exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='vehicle' and (details-'site_id')<>'{}'::jsonb) then raise exception 'Unnecessary audit disclosure';end if;
 begin update sv_private.vehicles set plate='ALTERED' where id=i;raise exception 'Identity mutated';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.vehicles where id=i;raise exception 'Vehicle deleted';exception when object_not_in_prerequisite_state then null;end;
 if not (select relrowsecurity from pg_class where oid='sv_private.vehicles'::regclass) then raise exception 'No RLS';end if;
 foreach f in array array['register_vehicle(uuid,uuid,uuid,text,text,text,text,text,text)','retire_vehicle(uuid,uuid,uuid)','list_vehicles(uuid,uuid,text,text,text,text)'] loop
  if not has_function_privilege('authenticated','public.'||f,'EXECUTE') or has_function_privilege('anon','public.'||f,'EXECUTE') or has_function_privilege('service_role','public.'||f,'EXECUTE') then raise exception 'RPC grant %',f;end if;
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) as setting(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
 end loop;
 foreach r in array array['anon','authenticated','service_role'] loop
  foreach priv in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
   if has_table_privilege(r,'sv_private.vehicles',priv) then raise exception 'Unexpected table privilege % %',r,priv;end if;
  end loop;
  if has_any_column_privilege(r,'sv_private.vehicles','SELECT,INSERT,UPDATE,REFERENCES') then raise exception 'Unexpected column privilege';end if;
  foreach f in array array['seed_vehicle_module()','guard_vehicle_catalog()','vehicle_catalog_access(uuid,uuid)','lock_vehicle_catalog_manager(uuid,uuid)'] loop
   if has_function_privilege(r,'sv_private.'||f,'EXECUTE') then raise exception 'Unexpected helper privilege';end if;
  end loop;
 end loop;
end $$;
rollback;
select 'F12.01 vehicle catalog checks passed' as result;
