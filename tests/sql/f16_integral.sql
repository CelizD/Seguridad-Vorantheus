\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000991','auto-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000992','auto-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000993','auto-guard@example.test',now()),
('00000000-0000-4000-8000-000000000994','auto-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000995','auto-supervisor@example.test',now());
set local role service_role;
select set_config('visitors.a',public.provision_organization('90000000-0000-4000-8000-000000000991','Automation A','00000000-0000-4000-8000-000000000991')::text,true);
select set_config('visitors.b',public.provision_organization('90000000-0000-4000-8000-000000000992','Automation B','00000000-0000-4000-8000-000000000992')::text,true);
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
update public.organization_members set role='admin' where organization_id=current_setting('visitors.a')::uuid and user_id='00000000-0000-4000-8000-000000000994';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;d uuid;p uuid;asset uuid;k uuid:=gen_random_uuid();v jsonb;
begin
 update public.organization_modules set enabled=true where organization_id=a and module_key in ('integrations','equipment');
 d:=public.create_integration_draft(a,s,gen_random_uuid(),'F16-TEST','qss','maintenance_reference','sandbox');
 p:=public.create_integration_site_mapping(a,s,d,gen_random_uuid(),'SIM-PLANT-A',1);
 perform public.register_equipment(a,s,'RADIO-A','Synthetic A','radio');
 asset:=public.register_equipment(a,s,'RADIO-B','Synthetic B','radio');
 perform public.create_integration_asset_mapping(a,s,d,gen_random_uuid(),'RADIO-A','SIM-ASSET-A',1);
 begin perform public.reconcile_integration_draft(a,s,d,k,'[]');raise exception 'Rollback' using errcode='P1605';exception when sqlstate 'P1605' then null;end;
 v:=public.reconcile_integration_draft(a,s,d,k,'[]');
 if v is distinct from public.reconcile_integration_draft(a,s,d,k,'[]') then raise exception 'Retry changed receipt';end if;
 perform public.archive_integration_draft(a,s,d);
 if not exists(select 1 from public.list_integration_reconciliations(a,s,d,null,null) h where to_jsonb(h)=v) then raise exception 'Archived history inconsistent';end if;
 perform set_config('f16.draft',d::text,true);perform set_config('f16.plant',p::text,true);perform set_config('f16.asset',asset::text,true);
 perform set_config('f16.open',public.create_integration_draft(a,s,gen_random_uuid(),'F16-OPEN','qss','maintenance_reference','sandbox')::text,true);
end $$;
reset role;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;d uuid:=current_setting('f16.draft')::uuid;
 p uuid:=current_setting('f16.plant')::uuid;asset uuid:=current_setting('f16.asset')::uuid;u uuid:=current_setting('f16.open')::uuid;
 actor uuid:='00000000-0000-4000-8000-000000000991';t timestamptz;future_time timestamptz;new_plant uuid;
begin
 select evaluated_at into t from sv_private.integration_reconciliations where draft_id=d;
 if not exists(select 1 from sv_private.integration_drafts where id=d and last_activity_at>=t and archived_at>=last_activity_at) then raise exception 'Watermark or chronology';end if;
 begin insert into sv_private.integration_reconciliations(organization_id,site_id,draft_id,site_mapping_id,actor_user_id,request_id,input_digest,evaluated_at,local_count,input_count,matched_count,retired_count)
 values(a,s,d,p,actor,gen_random_uuid(),sha256(''::bytea),t,0,0,0,0);raise exception 'Archived receipt';exception when object_not_in_prerequisite_state then null;end;
 begin insert into sv_private.integration_asset_mappings(organization_id,site_id,draft_id,site_mapping_id,asset_id,asset_ref,created_at,created_by,request_id)
 values(a,s,d,p,asset,'SIM-ASSET-B',t,actor,gen_random_uuid());raise exception 'Archived mapping';exception when object_not_in_prerequisite_state then null;end;
 begin insert into sv_private.integration_site_mappings(organization_id,site_id,draft_id,plant_ref,created_at,created_by,request_id)
 values(a,s,u,'SIM-PLANT-B',t-interval '1 day',actor,gen_random_uuid());raise exception 'Plant before draft';exception when object_not_in_prerequisite_state then null;end;
 begin update sv_private.integration_drafts set last_activity_at=clock_timestamp() where id=u;raise exception 'Direct watermark';exception when object_not_in_prerequisite_state then null;end;
 begin
  future_time:=clock_timestamp()+interval '1 hour';
  insert into sv_private.integration_site_mappings(organization_id,site_id,draft_id,plant_ref,created_at,created_by,request_id)
  values(a,s,u,'SIM-PLANT-B',future_time,actor,gen_random_uuid()) returning id into new_plant;
  begin insert into sv_private.integration_asset_mappings(organization_id,site_id,draft_id,site_mapping_id,asset_id,asset_ref,created_at,created_by,request_id)
  values(a,s,u,new_plant,asset,'SIM-ASSET-B',future_time-interval '1 second',actor,gen_random_uuid());raise exception 'Asset before plant';exception when object_not_in_prerequisite_state then null;end;
  begin insert into sv_private.integration_reconciliations(organization_id,site_id,draft_id,site_mapping_id,actor_user_id,request_id,input_digest,evaluated_at,local_count,input_count,matched_count,retired_count)
  values(a,s,u,new_plant,actor,gen_random_uuid(),sha256(''::bytea),future_time-interval '1 second',0,0,0,0);raise exception 'Receipt before plant';exception when object_not_in_prerequisite_state then null;end;
  begin update sv_private.integration_drafts set archived_at=future_time-interval '1 second',archived_by=actor where id=u;raise exception 'Retroactive archive';exception when object_not_in_prerequisite_state then null;end;
  raise exception 'Rollback synthetic fixture' using errcode='P1606';
 exception when sqlstate 'P1606' then null;end;
 -- An archived draft without plant may not receive its first mapping.
 begin
  update sv_private.integration_drafts set archived_at=greatest(clock_timestamp(),created_at),archived_by=actor where id=u;
  begin insert into sv_private.integration_site_mappings(organization_id,site_id,draft_id,plant_ref,created_by,request_id)
  values(a,s,u,'SIM-PLANT-B',actor,gen_random_uuid());raise exception 'Archived plant';exception when object_not_in_prerequisite_state then null;end;
  raise exception 'Rollback archival fixture' using errcode='P1607';
 exception when sqlstate 'P1607' then null;end;
 if exists(select 1 from sv_private.integration_drafts where id=u and (last_activity_at is not null or archived_at is not null))
 or (select count(*) from sv_private.integration_reconciliations)<>1 or (select count(*) from sv_private.integration_site_mappings)<>1 or (select count(*) from sv_private.integration_asset_mappings)<>1
 or (select count(*) from sv_private.audit_events where entity_type='integration_reconciliation')<>1 then raise exception 'Rollback/audit mismatch';end if;
 if exists(select 1 from sv_private.integration_drafts where connection_state<>'not_connected') or exists(select 1 from sv_private.equipment_maintenance) or exists(select 1 from sv_private.communication_messages) or exists(select 1 from sv_private.automation_simulations) then raise exception 'Unexpected operational effect';end if;
end $$;
rollback;
select 'F16.05 end-to-end, chronology, rollback, and no effects passed' as result;
