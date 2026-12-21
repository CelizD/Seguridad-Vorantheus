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
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;g uuid:='00000000-0000-4000-8000-000000000093';i uuid;j uuid;c uuid;r uuid:=gen_random_uuid();p uuid:=current_setting('hp.post')::uuid;
begin
 update public.organization_modules set enabled=true where organization_id=a and module_key='equipment';
 perform public.upsert_personnel_profile(a,g,'HP-93','Fictitious guard');
 i:=public.register_equipment(a,si,'EQ-1','Radio','radio');j:=public.register_equipment(a,si,'EQ-2','Light','flashlight');
 if (select count(*) from public.list_equipment_guards(a,si,'HP-93'))<>1 then raise exception 'Eligible guard missing';end if;
 if exists(select 1 from public.list_equipment_guards(a,current_setting('hp.other_site')::uuid,null)) then raise exception 'Guard outside site';end if;
 begin perform public.issue_equipment(a,i,gen_random_uuid(),null,'93000000-0000-4000-8000-000000000092','good');raise exception 'Foreign post';exception when invalid_parameter_value then null;end;
 begin perform public.issue_equipment(a,i,gen_random_uuid(),g,p,'good');raise exception 'Two recipients accepted';exception when invalid_parameter_value then null;end;
 begin perform public.issue_equipment(a,i,gen_random_uuid(),'00000000-0000-4000-8000-000000000095',null,'good');raise exception 'Non-guard recipient';exception when invalid_parameter_value then null;end;
 c:=public.issue_equipment(a,i,r,g,null,'good');
 if public.issue_equipment(a,i,r,g,null,'good') is distinct from c then raise exception 'Issue replay changed';end if;
 begin perform public.issue_equipment(a,i,r,null,p,'good');raise exception 'Changed replay';exception when invalid_parameter_value then null;end;
 begin perform public.issue_equipment(a,j,r,g,null,'good');raise exception 'Cross asset replay';exception when invalid_parameter_value then null;end;
 begin perform public.issue_equipment(a,i,gen_random_uuid(),null,p,'good');raise exception 'Concurrent custody';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.retire_equipment(a,i);raise exception 'Retire in custody';exception when object_not_in_prerequisite_state then null;end;
 if not exists(select 1 from public.get_equipment_asset(a,i) x where x.current_custody_id=c and x.holder_kind='guard' and x.holder_label='Fictitious guard' and x.last_condition='good') then raise exception 'Current custody not shown';end if;
 perform set_config('hp.asset',i::text,true);perform set_config('hp.asset2',j::text,true);perform set_config('hp.custody',c::text,true);perform set_config('hp.request',r::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;i uuid:=current_setting('hp.asset')::uuid;
begin
 if (select count(*) from public.list_equipment_custodies(a,i,null))<>1 then raise exception 'Supervisor read';end if;
 begin perform public.return_equipment(a,i,current_setting('hp.custody')::uuid,'worn');raise exception 'Supervisor return';exception when insufficient_privilege then null;end;
 begin perform public.list_equipment_guards(a,current_setting('hp.site')::uuid,null);raise exception 'Supervisor guard directory';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000093',true);
do $$ begin
 begin perform public.get_equipment_asset(current_setting('hp.a')::uuid,current_setting('hp.asset')::uuid);raise exception 'Guard catalog detail';exception when insufficient_privilege then null;end;
 begin perform 1 from sv_private.equipment_custodies;raise exception 'Direct custody read';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000092',true);
do $$ declare b uuid:=current_setting('hp.b')::uuid;
begin
 update public.organization_modules set enabled=true where organization_id=b and module_key='equipment';
 begin perform public.get_equipment_asset(b,current_setting('hp.asset')::uuid);raise exception 'Cross tenant detail';exception when insufficient_privilege then null;end;
 begin perform public.return_equipment(b,current_setting('hp.asset')::uuid,current_setting('hp.custody')::uuid,'good');raise exception 'Cross tenant return';exception when insufficient_privilege then null;end;
end $$;
-- Revocation does not erase custody; a permitted administrator must record return.
reset role;
delete from public.site_assignments where organization_id=current_setting('hp.a')::uuid and user_id='00000000-0000-4000-8000-000000000093';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000094',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;i uuid:=current_setting('hp.asset')::uuid;j uuid:=current_setting('hp.asset2')::uuid;c uuid:=current_setting('hp.custody')::uuid;p uuid:=current_setting('hp.post')::uuid;n uuid;
begin
 if (select current_custody_id from public.get_equipment_asset(a,i)) is distinct from c then raise exception 'Custody lost on revocation';end if;
 begin perform public.issue_equipment(a,j,gen_random_uuid(),'00000000-0000-4000-8000-000000000093',null,'good');raise exception 'Revoked guard accepted';exception when invalid_parameter_value then null;end;
 begin perform public.return_equipment(a,j,c,'worn');raise exception 'Wrong asset return';exception when insufficient_privilege then null;end;
 perform public.return_equipment(a,i,c,'worn');perform public.return_equipment(a,i,c,'worn');
 begin perform public.return_equipment(a,i,c,'good');raise exception 'Changed return';exception when object_not_in_prerequisite_state then null;end;
 if not exists(select 1 from public.get_equipment_asset(a,i) x where x.current_custody_id is null and x.last_condition='worn') then raise exception 'Returned condition lost';end if;
 n:=public.issue_equipment(a,i,gen_random_uuid(),null,p,'worn');
 if not exists(select 1 from public.get_equipment_asset(a,i) x where x.current_custody_id=n and x.holder_kind='post' and x.holder_label='Post A1') then raise exception 'Post custody missing';end if;
 if public.issue_equipment(a,i,current_setting('hp.request')::uuid,'00000000-0000-4000-8000-000000000093',null,'good') is distinct from c then raise exception 'Historic issue replay changed';end if;
 if (select count(*) from public.list_equipment_custodies(a,i,n))<>1 then raise exception 'History cursor';end if;
 perform public.return_equipment(a,i,n,'damaged');perform public.retire_equipment(a,i);
 begin perform public.issue_equipment(a,i,gen_random_uuid(),null,p,'good');raise exception 'Retired issue';exception when object_not_in_prerequisite_state then null;end;
end $$;
reset role;
delete from public.site_assignments where organization_id=current_setting('hp.a')::uuid and user_id='00000000-0000-4000-8000-000000000095';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000095',true);
do $$ begin
 begin perform public.list_equipment_custodies(current_setting('hp.a')::uuid,current_setting('hp.asset')::uuid,null);raise exception 'Revoked supervisor read';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000091',true);
update public.organization_modules set enabled=false where organization_id=current_setting('hp.a')::uuid and module_key='equipment';
do $$ begin
 begin perform public.get_equipment_asset(current_setting('hp.a')::uuid,current_setting('hp.asset')::uuid);raise exception 'Disabled read';exception when insufficient_privilege then null;end;
 begin perform public.issue_equipment(current_setting('hp.a')::uuid,current_setting('hp.asset2')::uuid,gen_random_uuid(),null,current_setting('hp.post')::uuid,'good');raise exception 'Disabled write';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('hp.a')::uuid;r text;f text;priv text;
begin
 if (select count(*) from sv_private.equipment_custodies where organization_id=a)<>2 or exists(select 1 from sv_private.equipment_custodies where organization_id=a and returned_at is null) then raise exception 'Incorrect custody history';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='equipment_custody')<>4 then raise exception 'Duplicate or missing audit';end if;
 if exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='equipment_custody' and (details ? 'holder_label' or details ? 'guard_user_id' or details ? 'condition')) then raise exception 'Sensitive audit content';end if;
 if not (select relrowsecurity from pg_class where oid='sv_private.equipment_custodies'::regclass) then raise exception 'RLS missing';end if;
 foreach r in array array['anon','authenticated','service_role'] loop
  foreach priv in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
   if has_table_privilege(r,'sv_private.equipment_custodies',priv) then raise exception 'Direct grant % %',r,priv;end if;
  end loop;
 end loop;
 foreach f in array array['issue_equipment(uuid,uuid,uuid,uuid,uuid,text)','return_equipment(uuid,uuid,uuid,text)','get_equipment_asset(uuid,uuid)','list_equipment_custodies(uuid,uuid,uuid)','list_equipment_guards(uuid,uuid,text)'] loop
  if not has_function_privilege('authenticated','public.'||f,'EXECUTE') or has_function_privilege('anon','public.'||f,'EXECUTE') or has_function_privilege('service_role','public.'||f,'EXECUTE') then raise exception 'RPC grant %',f;end if;
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) as setting(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
 end loop;
end $$;
rollback;
select 'F08.02 custody checks passed' as result;
