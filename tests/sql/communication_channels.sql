\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000991','comm-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000992','comm-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000993','comm-guard@example.test',now()),
('00000000-0000-4000-8000-000000000994','comm-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000995','comm-supervisor@example.test',now());
set local role service_role;
select set_config('visitors.a',public.provision_organization('90000000-0000-4000-8000-000000000991','Communication A','00000000-0000-4000-8000-000000000991')::text,true);
select set_config('visitors.b',public.provision_organization('90000000-0000-4000-8000-000000000992','Communication B','00000000-0000-4000-8000-000000000992')::text,true);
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
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;k uuid:=gen_random_uuid();c uuid;
begin
 if (select enabled from public.organization_modules where organization_id=a and module_key='communication') is distinct from false then raise exception 'Default must be disabled';end if;
 begin perform public.create_communication_channel(a,s,k,'OPS','operations');raise exception 'Disabled create';exception when insufficient_privilege then null;end;
 begin perform public.list_communication_channels(a,s,null);raise exception 'Disabled list';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key='communication';
 begin perform public.create_communication_channel(a,s,k,'<script>','operations');raise exception 'Invalid code';exception when invalid_parameter_value then null;end;
 begin perform public.create_communication_channel(a,s,k,'OPS','panic');raise exception 'Invalid kind';exception when invalid_parameter_value then null;end;
 begin perform public.create_communication_channel(a,current_setting('visitors.bsite')::uuid,k,'OPS','operations');raise exception 'Cross tenant site';exception when insufficient_privilege then null;end;
 begin 
  perform public.create_communication_channel(a,s,k,'OPS','operations');
  raise exception 'Forced rollback' using errcode='P1401';
 exception when sqlstate 'P1401' then null;end;
 perform set_config('comm.request',k::text,true);
end $$;
reset role;
do $$ begin
 if exists(select 1 from sv_private.communication_channels) or exists(select 1 from sv_private.audit_events where entity_type='communication_channel') then raise exception 'Rollback left channel/audit';end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;k uuid:=current_setting('comm.request')::uuid;c uuid;
begin
 c:=public.create_communication_channel(a,s,k,' ops ','operations');
 if c is distinct from public.create_communication_channel(a,s,k,'OPS','operations') then raise exception 'Not idempotent';end if;
 begin perform public.create_communication_channel(a,s,k,'OTHER','operations');raise exception 'Request conflict accepted';exception when unique_violation then null;end;
 begin perform public.create_communication_channel(a,s,gen_random_uuid(),'OPS','handover');raise exception 'Duplicate code accepted';exception when unique_violation then null;end;
 perform public.create_communication_channel(a,current_setting('visitors.other_site')::uuid,gen_random_uuid(),'OPS','handover');
 perform set_config('comm.id',c::text,true);
 if (select count(*) from public.list_communication_channels(a,s,null) where channel_id=c and channel_kind='operations')<>1 then raise exception 'Missing channel';end if;
 if exists(select 1 from public.list_communication_channels(a,s,'OPS')) then raise exception 'Cursor invalid';end if;
 begin perform public.list_communication_channels(a,s,'<');raise exception 'Invalid cursor accepted';exception when invalid_parameter_value then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000993',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;c uuid:=current_setting('comm.id')::uuid;
begin
 if (select count(*) from public.list_communication_channels(a,s,null))<>1 then raise exception 'Assigned guard missing catalog';end if;
 begin perform public.create_communication_channel(a,s,gen_random_uuid(),'NO','operations');raise exception 'Guard create accepted';exception when insufficient_privilege then null;end;
 begin perform public.archive_communication_channel(a,s,c);raise exception 'Guard archive accepted';exception when insufficient_privilege then null;end;
 begin perform public.list_communication_channels(a,current_setting('visitors.other_site')::uuid,null);raise exception 'Foreign site accepted';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000995',true);
do $$ begin
 if (select count(*) from public.list_communication_channels(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,null))<>1 then raise exception 'Supervisor missing scoped catalog';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000992',true);
do $$ begin
 begin perform public.list_communication_channels(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,null);raise exception 'Cross tenant read accepted';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;c uuid:=current_setting('comm.id')::uuid;
begin
 begin perform public.archive_communication_channel(a,current_setting('visitors.other_site')::uuid,c);raise exception 'Cross site archive';exception when insufficient_privilege then null;end;
 perform public.archive_communication_channel(a,s,c);perform public.archive_communication_channel(a,s,c);
 if not exists(select 1 from public.list_communication_channels(a,s,null) where channel_id=c and archived_at is not null) then raise exception 'Archive missing';end if;
 begin perform public.create_communication_channel(a,s,gen_random_uuid(),'OPS','operations');raise exception 'Archived code reused';exception when unique_violation then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000993',true);
do $$ begin
 if exists(select 1 from public.list_communication_channels(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,null)) then raise exception 'Archived visible to guard';end if;
end $$;
reset role;
delete from public.site_assignments where organization_id=current_setting('visitors.a')::uuid and user_id='00000000-0000-4000-8000-000000000993';
set local role authenticated;
do $$ begin
 begin perform public.list_communication_channels(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,null);raise exception 'Revoked site accepted';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
update public.organization_modules set enabled=false where organization_id=current_setting('visitors.a')::uuid and module_key='communication';
do $$ begin
 begin perform public.list_communication_channels(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,null);raise exception 'Disabled list accepted';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare c uuid:=current_setting('comm.id')::uuid;r text;fn text;priv text;
begin
 if (select count(*) from sv_private.communication_channels)<>2 or (select count(*) from sv_private.audit_events where entity_type='communication_channel')<>3 then raise exception 'Incorrect channel/audit counts';end if;
 if not exists(select 1 from sv_private.communication_channels where id=c and created_by='00000000-0000-4000-8000-000000000991' and archived_by=created_by) then raise exception 'Incorrect actor';end if;
 begin update sv_private.communication_channels set archived_at=null where id=c;raise exception 'Unarchive accepted';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.communication_channels where id=c;raise exception 'Delete accepted';exception when object_not_in_prerequisite_state then null;end;
 if not exists(select 1 from pg_class where oid='sv_private.communication_channels'::regclass and relrowsecurity) then raise exception 'RLS disabled';end if;
 foreach r in array array['anon','authenticated','service_role'] loop
  foreach priv in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
   if has_table_privilege(r,'sv_private.communication_channels',priv) then raise exception 'Direct table grant % %',r,priv;end if;
  end loop;
  if has_any_column_privilege(r,'sv_private.communication_channels','SELECT,INSERT,UPDATE,REFERENCES') then raise exception 'Column grant %',r;end if;
  foreach fn in array array['seed_communication_module()','guard_communication_channel()','communication_channel_access(uuid,uuid)','lock_communication_manager(uuid,uuid)'] loop
   if has_function_privilege(r,'sv_private.'||fn,'EXECUTE') then raise exception 'Private helper grant %',fn;end if;
  end loop;
 end loop;
 foreach fn in array array['create_communication_channel(uuid,uuid,uuid,text,text)','archive_communication_channel(uuid,uuid,uuid)','list_communication_channels(uuid,uuid,text)'] loop
  if not has_function_privilege('authenticated','public.'||fn,'EXECUTE') or has_function_privilege('anon','public.'||fn,'EXECUTE') or has_function_privilege('service_role','public.'||fn,'EXECUTE') then raise exception 'RPC grant %',fn;end if;
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||fn) and p.prosecdef and exists(select 1 from unnest(p.proconfig) setting(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',fn;end if;
 end loop;
end $$;
rollback;
select 'F14.01 channels, isolation, idempotence, archive and audit passed' as result;
