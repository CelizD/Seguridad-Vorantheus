\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000091','hp-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000092','hp-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000093','hp-guard@example.test',now()),
('00000000-0000-4000-8000-000000000094','hp-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000095','hp-supervisor@example.test',now()),
('00000000-0000-4000-8000-000000000096','hp-monitor@example.test',now()),
('00000000-0000-4000-8000-000000000097','hp-client@example.test',now());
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
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;p uuid:=current_setting('hp.post')::uuid;i uuid;c uuid;l uuid;m uuid;g uuid;
begin
 update public.organization_modules set enabled=true where organization_id=a and module_key='equipment';
 i:=public.register_equipment(a,si,'INT-1','Equipo ficticio','radio');
 c:=public.issue_equipment(a,i,gen_random_uuid(),null,p,'good');
 l:=public.report_equipment_loss(a,i,gen_random_uuid(),'missing');
 if (select availability from public.get_equipment_maintenance(a,i)) is distinct from 'missing' then raise exception 'Missing priority';end if;
 perform public.recover_equipment(a,i,l,'damaged');
 perform public.return_equipment(a,i,c,'damaged');
 m:=public.open_equipment_maintenance(a,i,gen_random_uuid(),'corrective');
 perform public.complete_equipment_maintenance(a,i,m,'good');
 if (select last_condition from public.get_equipment_asset(a,i)) is distinct from 'good' then raise exception 'Last condition inconsistent';end if;
 if (select availability from public.get_equipment_maintenance(a,i)) is distinct from 'available' then raise exception 'Maintenance not reflected';end if;
 perform public.retire_equipment(a,i);
 g:=public.grant_client_portal(a,'91000000-0000-4000-8000-000000000091','hp-client@example.test');
 perform set_config('hp.asset',i::text,true);perform set_config('hp.grant',g::text,true);
end $$;
-- Portal identity is independent of tenant membership. Read matrix on all inventory surfaces.
do $$ declare a uuid:=current_setting('hp.a')::uuid;si uuid:=current_setting('hp.site')::uuid;i uuid:=current_setting('hp.asset')::uuid;actor text;allowed boolean;dir boolean;
begin
 foreach actor in array array['091','092','093','094','095','096','097'] loop
  perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000'||actor,true);
  allowed:=actor in ('091','094','095');dir:=actor in ('091','094');
  begin perform public.list_equipment(a,si,null,true);if not allowed then raise exception 'Catalog leak %',actor;end if;exception when insufficient_privilege then if allowed then raise;end if;end;
  begin perform public.get_equipment_asset(a,i);if not allowed then raise exception 'Asset leak %',actor;end if;exception when insufficient_privilege then if allowed then raise;end if;end;
  begin perform public.list_equipment_custodies(a,i,null);if not allowed then raise exception 'Custody leak %',actor;end if;exception when insufficient_privilege then if allowed then raise;end if;end;
  begin perform public.get_equipment_maintenance(a,i);if not allowed then raise exception 'State leak %',actor;end if;exception when insufficient_privilege then if allowed then raise;end if;end;
  begin perform public.list_equipment_maintenance(a,i,null);if not allowed then raise exception 'Maintenance leak %',actor;end if;exception when insufficient_privilege then if allowed then raise;end if;end;
  begin perform public.get_equipment_loss(a,i);if not allowed then raise exception 'Loss state leak %',actor;end if;exception when insufficient_privilege then if allowed then raise;end if;end;
  begin perform public.list_equipment_losses(a,i,null);if not allowed then raise exception 'Loss history leak %',actor;end if;exception when insufficient_privilege then if allowed then raise;end if;end;
  begin perform public.list_equipment_guards(a,si,null);if not dir then raise exception 'Directory leak %',actor;end if;exception when insufficient_privilege then if dir then raise;end if;end;
 end loop;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000097',true);
do $$ begin
 if not exists(select 1 from public.client_portal_overview(current_setting('hp.grant')::uuid,0)) then raise exception 'Portal fixture inactive';end if;
end $$;
-- Revoke admin access and confirm mutations fail even on an existing asset.
reset role;
update public.organization_members set status='suspended' where organization_id=current_setting('hp.a')::uuid and user_id='00000000-0000-4000-8000-000000000094';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000094',true);
do $$ declare a uuid:=current_setting('hp.a')::uuid;i uuid:=current_setting('hp.asset')::uuid;
begin
 begin perform public.get_equipment_asset(a,i);raise exception 'Suspended read';exception when insufficient_privilege then null;end;
 begin perform public.register_equipment(a,current_setting('hp.site')::uuid,'INT-2','Denied','other');raise exception 'Suspended register';exception when insufficient_privilege then null;end;
 begin perform public.retire_equipment(a,i);raise exception 'Suspended repeat';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('hp.a')::uuid;i uuid:=current_setting('hp.asset')::uuid;
begin
 if (select count(*) from sv_private.equipment_custodies where organization_id=a and asset_id=i and returned_at is not null)<>1 or (select count(*) from sv_private.equipment_maintenance where organization_id=a and asset_id=i and completed_at is not null)<>1 or (select count(*) from sv_private.equipment_losses where organization_id=a and asset_id=i and recovered_at is not null)<>1 then raise exception 'Lifecycle history lost';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type in ('equipment_asset','equipment_custody','equipment_maintenance','equipment_loss'))<>8 then raise exception 'Unexpected audit count';end if;
 if exists(select 1 from sv_private.audit_events where organization_id=a and entity_type in ('equipment_asset','equipment_custody','equipment_maintenance','equipment_loss') and (details - 'site_id' - 'asset_id')<>'{}'::jsonb) then raise exception 'Audit contains unapproved details';end if;
end $$;
rollback;
select 'F08.05 integrated equipment lifecycle passed' as result;
