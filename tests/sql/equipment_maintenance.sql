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
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;p uuid:=current_setting('hp.post')::uuid;i uuid;j uuid;c uuid;m uuid;r uuid:=gen_random_uuid();
begin
 update public.organization_modules set enabled=true where organization_id=a and module_key='equipment';
 i:=public.register_equipment(a,si,'EQ-1','Radio','radio');j:=public.register_equipment(a,si,'EQ-2','Light','flashlight');
 if not exists(select 1 from public.get_equipment_maintenance(a,i) x where x.availability='available' and x.last_condition is null) then raise exception 'Initial state';end if;
 begin perform public.issue_equipment(a,i,gen_random_uuid(),null,p,'damaged');raise exception 'Damaged issue';exception when object_not_in_prerequisite_state then null;end;
 c:=public.issue_equipment(a,i,gen_random_uuid(),null,p,'good');
 begin perform public.open_equipment_maintenance(a,i,gen_random_uuid(),'corrective');raise exception 'Maintenance while assigned';exception when object_not_in_prerequisite_state then null;end;
 perform public.return_equipment(a,i,c,'damaged');
 if not exists(select 1 from public.get_equipment_maintenance(a,i) x where x.availability='damaged' and x.last_condition='damaged') then raise exception 'Damaged return not blocked';end if;
 begin perform public.issue_equipment(a,i,gen_random_uuid(),null,p,'good');raise exception 'Damaged equipment reissued';exception when object_not_in_prerequisite_state then null;end;
 m:=public.open_equipment_maintenance(a,i,r,'corrective');
 if public.open_equipment_maintenance(a,i,r,'corrective') is distinct from m then raise exception 'Maintenance replay';end if;
 begin perform public.open_equipment_maintenance(a,i,r,'preventive');raise exception 'Changed request';exception when invalid_parameter_value then null;end;
 begin perform public.open_equipment_maintenance(a,j,r,'corrective');raise exception 'Cross asset replay';exception when invalid_parameter_value then null;end;
 begin perform public.open_equipment_maintenance(a,i,gen_random_uuid(),'preventive');raise exception 'Duplicate maintenance';exception when object_not_in_prerequisite_state then null;end;
 if not exists(select 1 from public.get_equipment_maintenance(a,i) x where x.availability='maintenance' and x.maintenance_id=m) then raise exception 'Open state';end if;
 begin perform public.issue_equipment(a,i,gen_random_uuid(),null,p,'good');raise exception 'Issue during maintenance';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.retire_equipment(a,i);raise exception 'Retirement during maintenance';exception when object_not_in_prerequisite_state then null;end;
 perform set_config('hp.asset',i::text,true);perform set_config('hp.asset2',j::text,true);perform set_config('hp.maint',m::text,true);perform set_config('hp.request',r::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;i uuid:=current_setting('hp.asset')::uuid;
begin
 if (select count(*) from public.list_equipment_maintenance(a,i,null))<>1 then raise exception 'Supervisor history missing';end if;
 begin perform public.complete_equipment_maintenance(a,i,current_setting('hp.maint')::uuid,'good');raise exception 'Supervisor write';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
do $$ begin
 begin perform public.get_equipment_maintenance(current_setting('hp.a')::uuid,current_setting('hp.asset')::uuid);raise exception 'Guard read';exception when insufficient_privilege then null;end;
 begin perform 1 from sv_private.equipment_maintenance;raise exception 'Direct access';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000092',true);
do $$ declare b uuid:=current_setting('hp.b')::uuid;i uuid:=current_setting('hp.asset')::uuid;
begin
 update public.organization_modules set enabled=true where organization_id=b and module_key='equipment';
 begin perform public.get_equipment_maintenance(b,i);raise exception 'Foreign read';exception when insufficient_privilege then null;end;
 begin perform public.complete_equipment_maintenance(b,i,current_setting('hp.maint')::uuid,'good');raise exception 'Foreign complete';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000094',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;i uuid:=current_setting('hp.asset')::uuid;j uuid:=current_setting('hp.asset2')::uuid;m uuid:=current_setting('hp.maint')::uuid;n uuid;c uuid;p uuid:=current_setting('hp.post')::uuid;
begin
 begin perform public.complete_equipment_maintenance(a,j,m,'good');raise exception 'Wrong asset';exception when insufficient_privilege then null;end;
 perform public.complete_equipment_maintenance(a,i,m,'damaged');perform public.complete_equipment_maintenance(a,i,m,'damaged');
 begin perform public.complete_equipment_maintenance(a,i,m,'good');raise exception 'Changed result';exception when object_not_in_prerequisite_state then null;end;
 if (select availability from public.get_equipment_maintenance(a,i)) is distinct from 'damaged' then raise exception 'Failed repair released';end if;
 begin perform public.issue_equipment(a,i,gen_random_uuid(),null,p,'good');raise exception 'Failed repair issued';exception when object_not_in_prerequisite_state then null;end;
 n:=public.open_equipment_maintenance(a,i,gen_random_uuid(),'corrective');
 if (select count(*) from public.list_equipment_maintenance(a,i,n))<>1 then raise exception 'Maintenance cursor';end if;
 perform public.complete_equipment_maintenance(a,i,n,'good');
 if not exists(select 1 from public.get_equipment_maintenance(a,i) x where x.availability='available' and x.last_condition='good') then raise exception 'Repair not released';end if;
 if (select last_condition from public.get_equipment_asset(a,i)) is distinct from 'good' then raise exception 'Custody detail stale';end if;
 if public.open_equipment_maintenance(a,i,current_setting('hp.request')::uuid,'corrective') is distinct from m then raise exception 'Historic retry';end if;
 c:=public.issue_equipment(a,i,gen_random_uuid(),null,p,'worn');
 if not exists(select 1 from public.get_equipment_maintenance(a,i) x where x.availability='in_custody' and x.last_condition='worn') then raise exception 'Reissue state';end if;
 perform public.return_equipment(a,i,c,'worn');perform public.retire_equipment(a,i);
 if (select availability from public.get_equipment_maintenance(a,i)) is distinct from 'retired' then raise exception 'Retired state';end if;
 begin perform public.open_equipment_maintenance(a,i,gen_random_uuid(),'preventive');raise exception 'Retired maintenance';exception when object_not_in_prerequisite_state then null;end;
end $$;
reset role;
delete from public.site_assignments where organization_id=current_setting('hp.a')::uuid and user_id='00000000-0000-4000-8000-000000000095';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$ begin
 begin perform public.list_equipment_maintenance(current_setting('hp.a')::uuid,current_setting('hp.asset')::uuid,null);raise exception 'Revoked scope';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
update public.organization_modules set enabled=false where organization_id=current_setting('hp.a')::uuid and module_key='equipment';
do $$ begin
 begin perform public.get_equipment_maintenance(current_setting('hp.a')::uuid,current_setting('hp.asset')::uuid);raise exception 'Disabled read';exception when insufficient_privilege then null;end;
 begin perform public.open_equipment_maintenance(current_setting('hp.a')::uuid,current_setting('hp.asset2')::uuid,gen_random_uuid(),'preventive');raise exception 'Disabled write';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('hp.a')::uuid;r text;f text;priv text;
begin
 if (select count(*) from sv_private.equipment_maintenance where organization_id=a)<>2 or exists(select 1 from sv_private.equipment_maintenance where organization_id=a and completed_at is null) then raise exception 'History incorrect';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='equipment_maintenance')<>4 then raise exception 'Audit count';end if;
 if not (select relrowsecurity from pg_class where oid='sv_private.equipment_maintenance'::regclass) then raise exception 'RLS missing';end if;
 foreach r in array array['anon','authenticated','service_role'] loop
  foreach priv in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
   if has_table_privilege(r,'sv_private.equipment_maintenance',priv) then raise exception 'Direct grant % %',r,priv;end if;
  end loop;
  if has_function_privilege(r,'sv_private.last_equipment_condition(uuid,uuid)','EXECUTE') then raise exception 'Helper grant %',r;end if;
 end loop;
 foreach f in array array['open_equipment_maintenance(uuid,uuid,uuid,text)','complete_equipment_maintenance(uuid,uuid,uuid,text)','get_equipment_maintenance(uuid,uuid)','list_equipment_maintenance(uuid,uuid,uuid)'] loop
  if not has_function_privilege('authenticated','public.'||f,'EXECUTE') or has_function_privilege('anon','public.'||f,'EXECUTE') or has_function_privilege('service_role','public.'||f,'EXECUTE') then raise exception 'RPC grant %',f;end if;
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) as setting(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
 end loop;
end $$;
rollback;
select 'F08.03 equipment maintenance checks passed' as result;
