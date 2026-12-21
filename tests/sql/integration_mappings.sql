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
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;o uuid:=current_setting('visitors.other_site')::uuid;
 d uuid;od uuid;p uuid;m uuid;asset uuid;other_asset uuid;retired uuid;k uuid:=gen_random_uuid();ak uuid:=gen_random_uuid();j jsonb;
begin
 update public.organization_modules set enabled=true where organization_id=a and module_key in ('integrations','equipment');
 d:=public.create_integration_draft(a,s,gen_random_uuid(),'QSS-01','qss','maintenance_reference','sandbox');
 od:=public.create_integration_draft(a,o,gen_random_uuid(),'QSS-01','qss','maintenance_reference','sandbox');
 asset:=public.register_equipment(a,s,'RADIO-01','Synthetic radio','radio');
 other_asset:=public.register_equipment(a,o,'RADIO-OTHER','Other site radio','radio');
 retired:=public.register_equipment(a,s,'RADIO-RETIRED','Retired radio','radio');
 perform public.retire_equipment(a,retired);
 if public.get_integration_mappings(a,s,d,null)->'site_mapping' is distinct from 'null'::jsonb then raise exception 'Unexpected plant';end if;
 begin perform public.create_integration_asset_mapping(a,s,d,ak,'RADIO-01','SIM-ASSET-01',1);raise exception 'Mapping without plant';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.create_integration_site_mapping(a,s,d,k,'REAL-PLANT',1);raise exception 'Real reference accepted';exception when invalid_parameter_value then null;end;
 begin perform public.create_integration_site_mapping(a,s,d,k,'SIM-PLANT-01',2);raise exception 'Version accepted';exception when invalid_parameter_value then null;end;
 begin perform public.create_integration_site_mapping(a,o,d,k,'SIM-PLANT-01',1);raise exception 'Wrong site';exception when insufficient_privilege then null;end;
 begin perform public.create_integration_site_mapping(a,s,d,k,'SIM-PLANT-01',1);raise exception 'Rollback' using errcode='P1602';exception when sqlstate 'P1602' then null;end;
 p:=public.create_integration_site_mapping(a,s,d,k,'SIM-PLANT-01',1);
 if p is distinct from public.create_integration_site_mapping(a,s,d,k,'SIM-PLANT-01',1) then raise exception 'Plant retry';end if;
 begin perform public.create_integration_site_mapping(a,s,d,k,'SIM-PLANT-02',1);raise exception 'Changed plant accepted';exception when unique_violation then null;end;
 begin perform public.create_integration_site_mapping(a,s,d,gen_random_uuid(),'SIM-PLANT-02',1);raise exception 'Second plant';exception when unique_violation then null;end;
 perform public.create_integration_site_mapping(a,o,od,gen_random_uuid(),'SIM-PLANT-OTHER',1);
 begin perform public.create_integration_asset_mapping(a,s,d,ak,'RADIO-OTHER','SIM-ASSET-01',1);raise exception 'Other site asset';exception when insufficient_privilege then null;end;
 begin perform public.create_integration_asset_mapping(a,s,d,ak,'RADIO-RETIRED','SIM-ASSET-01',1);raise exception 'Retired asset';exception when insufficient_privilege then null;end;
 begin perform public.create_integration_asset_mapping(a,s,d,ak,'RADIO-01','https://test.invalid',1);raise exception 'Endpoint accepted';exception when invalid_parameter_value then null;end;
 begin perform public.create_integration_asset_mapping(a,s,d,ak,'RADIO-01','SIM-ASSET-01',2);raise exception 'Version accepted';exception when invalid_parameter_value then null;end;
 begin perform public.create_integration_asset_mapping(a,s,d,ak,'RADIO-01','SIM-ASSET-01',1);raise exception 'Rollback asset' using errcode='P1602';exception when sqlstate 'P1602' then null;end;
 m:=public.create_integration_asset_mapping(a,s,d,ak,' radio-01 ','SIM-ASSET-01',1);
 if m is distinct from public.create_integration_asset_mapping(a,s,d,ak,'RADIO-01','SIM-ASSET-01',1) then raise exception 'Asset retry';end if;
 begin perform public.create_integration_asset_mapping(a,s,d,ak,'RADIO-01','SIM-ASSET-02',1);raise exception 'Changed reference';exception when unique_violation then null;end;
 begin perform public.create_integration_asset_mapping(a,s,d,gen_random_uuid(),'RADIO-01','SIM-ASSET-02',1);raise exception 'Second local mapping';exception when unique_violation then null;end;
 perform public.register_equipment(a,s,'RADIO-02','Second radio','radio');
 begin perform public.create_integration_asset_mapping(a,s,d,gen_random_uuid(),'RADIO-02','SIM-ASSET-01',1);raise exception 'Second remote ref';exception when unique_violation then null;end;
 j:=public.get_integration_mappings(a,s,d,null);
 if j#>>'{site_mapping,plant_ref}'<>'SIM-PLANT-01' or jsonb_array_length(j->'assets')<>1 or j#>>'{assets,0,asset_ref}'<>'SIM-ASSET-01' or j#>>'{assets,0,asset_code}'<>'RADIO-01' or j->>'connection_state'<>'not_connected' then raise exception 'Wrong mapping projection';end if;
 if (select count(*) from jsonb_object_keys(j#>'{assets,0}'))<>6 or (j#>'{assets,0}') ?| array['asset_id','created_by','request_id','name','tenant_id'] then raise exception 'Private fields';end if;
 if jsonb_array_length(public.get_integration_mappings(a,s,d,m)->'assets')<>0 then raise exception 'Cursor';end if;
 begin perform public.get_integration_mappings(a,o,od,m);raise exception 'Foreign cursor';exception when invalid_parameter_value then null;end;
 update public.organization_modules set enabled=false where organization_id=a and module_key='equipment';
 if (public.get_integration_mappings(a,s,d,null)->>'equipment_enabled')::boolean or jsonb_array_length(public.get_integration_mappings(a,s,d,null)->'assets')<>0 then raise exception 'Disabled equipment leakage';end if;
 begin perform public.create_integration_asset_mapping(a,s,d,ak,'RADIO-01','SIM-ASSET-01',1);raise exception 'Disabled equipment replay';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key='equipment';
 perform public.retire_equipment(a,asset);
 if (public.get_integration_mappings(a,s,d,null)#>>'{assets,0,retired}')::boolean is distinct from true then raise exception 'Retired history missing';end if;
 begin perform public.create_integration_asset_mapping(a,s,d,ak,'RADIO-01','SIM-ASSET-01',1);raise exception 'Retired replay';exception when insufficient_privilege then null;end;
 perform public.archive_integration_draft(a,s,d);
 if (public.get_integration_mappings(a,s,d,null)->>'archived')::boolean is distinct from true then raise exception 'Archived history missing';end if;
 begin perform public.create_integration_site_mapping(a,s,d,k,'SIM-PLANT-01',1);raise exception 'Archived plant';exception when insufficient_privilege then null;end;
 begin perform public.create_integration_asset_mapping(a,s,d,gen_random_uuid(),'RADIO-02','SIM-ASSET-02',1);raise exception 'Archived asset';exception when insufficient_privilege then null;end;
 perform set_config('int.d',d::text,true);perform set_config('int.od',od::text,true);perform set_config('int.mapping',m::text,true);perform set_config('int.plant',p::text,true);perform set_config('int.otherasset',other_asset::text,true);
end $$;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;o uuid:=current_setting('visitors.other_site')::uuid;d uuid:=current_setting('int.d')::uuid;od uuid:=current_setting('int.od')::uuid;u uuid;
begin
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000994',true);
 if jsonb_array_length(public.get_integration_mappings(a,s,d,null)->'assets')<>1 then raise exception 'Admin read';end if;
 begin perform public.create_integration_site_mapping(a,o,od,gen_random_uuid(),'SIM-PLANT-02',1);raise exception 'Admin create';exception when insufficient_privilege then null;end;
 begin perform public.create_integration_asset_mapping(a,o,od,gen_random_uuid(),'RADIO-OTHER','SIM-ASSET-02',1);raise exception 'Admin asset';exception when insufficient_privilege then null;end;
 foreach u in array array['00000000-0000-4000-8000-000000000993'::uuid,'00000000-0000-4000-8000-000000000995'::uuid,'00000000-0000-4000-8000-000000000992'::uuid] loop
  perform set_config('request.jwt.claim.sub',u::text,true);
  begin perform public.get_integration_mappings(a,s,d,null);raise exception 'Unauthorized read';exception when insufficient_privilege then null;end;
  begin perform public.create_integration_asset_mapping(a,o,od,gen_random_uuid(),'RADIO-OTHER','SIM-ASSET-02',1);raise exception 'Unauthorized write';exception when insufficient_privilege then null;end;
 end loop;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
update public.organization_modules set enabled=false where organization_id=current_setting('visitors.a')::uuid and module_key='integrations';
do $$ begin
 begin perform public.get_integration_mappings(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('int.d')::uuid,null);raise exception 'Disabled integration read';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;d uuid:=current_setting('int.d')::uuid;m uuid:=current_setting('int.mapping')::uuid;p uuid:=current_setting('int.plant')::uuid;r text;t text;fn text;
begin
 if (select count(*) from sv_private.integration_site_mappings)<>2 or (select count(*) from sv_private.integration_asset_mappings)<>1 or (select count(*) from sv_private.audit_events where entity_type in ('integration_site_mapping','integration_asset_mapping'))<>3 then raise exception 'Rollback/audit mismatch';end if;
 if exists(select 1 from sv_private.integration_drafts where connection_state<>'not_connected') or exists(select 1 from sv_private.equipment_maintenance) or exists(select 1 from sv_private.communication_messages) then raise exception 'Operational effect';end if;
 begin update sv_private.integration_site_mappings set plant_ref='SIM-PLANT-02' where id=p;raise exception 'Mutable plant';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.integration_asset_mappings where id=m;raise exception 'Deleted mapping';exception when object_not_in_prerequisite_state then null;end;
 begin insert into sv_private.integration_asset_mappings(organization_id,site_id,draft_id,site_mapping_id,asset_id,asset_ref,created_by,request_id)
 select a,x.site_id,x.draft_id,x.id,(select asset_id from sv_private.integration_asset_mappings where id=m),'SIM-ASSET-OTHER',gen_random_uuid(),gen_random_uuid()
 from sv_private.integration_site_mappings x where x.organization_id=a and x.site_id=current_setting('visitors.other_site')::uuid;
 raise exception 'Cross site FK';exception when foreign_key_violation then null;end;
 foreach t in array array['integration_site_mappings','integration_asset_mappings'] loop
  if not exists(select 1 from pg_class where oid=to_regclass('sv_private.'||t) and relrowsecurity) then raise exception 'RLS missing';end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_table_privilege(r,'sv_private.'||t,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') or has_any_column_privilege(r,'sv_private.'||t,'SELECT,INSERT,UPDATE,REFERENCES') then raise exception 'Direct grants';end if;
  end loop;
 end loop;
 foreach fn in array array['create_integration_site_mapping(uuid,uuid,uuid,uuid,text,integer)','create_integration_asset_mapping(uuid,uuid,uuid,uuid,text,text,integer)','get_integration_mappings(uuid,uuid,uuid,uuid)'] loop
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'public.'||fn,'EXECUTE') is distinct from (r='authenticated') then raise exception 'RPC grant';end if;
  end loop;
 end loop;
end $$;
rollback;
select 'F16.02 scoped mapping, contract version, idempotency, retirement, privacy and no effects passed' as result;
