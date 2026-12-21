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
 d uuid;od uuid;empty_d uuid;asset_b uuid;asset_c uuid;k uuid:=gen_random_uuid();cursor_id uuid;v jsonb;w jsonb;x jsonb;y jsonb;z jsonb;unknown_ref jsonb;large jsonb;
begin
 update public.organization_modules set enabled=true where organization_id=a and module_key in ('integrations','equipment');
 d:=public.create_integration_draft(a,s,gen_random_uuid(),'QSS-01','qss','maintenance_reference','sandbox');
 od:=public.create_integration_draft(a,o,gen_random_uuid(),'QSS-01','qss','maintenance_reference','sandbox');
 perform public.create_integration_site_mapping(a,s,d,gen_random_uuid(),'SIM-PLANT-A',1);
 x:='{"schema_version":1,"mode":"sandbox","operation":"maintenance_reference","plant_ref":"SIM-PLANT-A","asset_ref":"SIM-ASSET-A"}'::jsonb;
 y:=x||'{"asset_ref":"SIM-ASSET-B"}'::jsonb;z:=x||'{"asset_ref":"SIM-ASSET-C"}'::jsonb;unknown_ref:=x||'{"asset_ref":"SIM-ASSET-UNKNOWN"}'::jsonb;
 begin perform public.reconcile_integration_draft(a,o,od,gen_random_uuid(),'[]');raise exception 'Plant missing';exception when object_not_in_prerequisite_state then null;end;
 perform public.create_integration_site_mapping(a,o,od,gen_random_uuid(),'SIM-PLANT-A',1);
 perform public.register_equipment(a,s,'RADIO-A','Synthetic A','radio');
 asset_b:=public.register_equipment(a,s,'RADIO-B','Synthetic B','radio');
 asset_c:=public.register_equipment(a,s,'RADIO-C','Synthetic C','radio');
 perform public.register_equipment(a,o,'RADIO-OTHER','Synthetic other site','radio');
 perform public.create_integration_asset_mapping(a,s,d,gen_random_uuid(),'RADIO-A','SIM-ASSET-A',1);
 perform public.create_integration_asset_mapping(a,s,d,gen_random_uuid(),'RADIO-B','SIM-ASSET-B',1);
 perform public.create_integration_asset_mapping(a,s,d,gen_random_uuid(),'RADIO-C','SIM-ASSET-C',1);
 perform public.retire_equipment(a,asset_c);
 begin perform public.reconcile_integration_draft(a,s,d,k,null);raise exception 'Null input';exception when invalid_parameter_value then null;end;
 begin perform public.reconcile_integration_draft(a,s,d,k,x);raise exception 'Object batch';exception when invalid_parameter_value then null;end;
 begin perform public.reconcile_integration_draft(a,s,d,k,'[null]');raise exception 'Nonobject item';exception when invalid_parameter_value then null;end;
 begin perform public.reconcile_integration_draft(a,s,d,k,jsonb_build_array(x,x));raise exception 'Duplicate';exception when invalid_parameter_value then null;end;
 begin perform public.reconcile_integration_draft(a,s,d,k,jsonb_build_array(x||'{"schema_version":2}'));raise exception 'Version';exception when invalid_parameter_value then null;end;
 begin perform public.reconcile_integration_draft(a,s,d,k,jsonb_build_array(x||'{"mode":"live"}'));raise exception 'Live';exception when invalid_parameter_value then null;end;
 begin perform public.reconcile_integration_draft(a,s,d,k,jsonb_build_array(x||'{"operation":"create_order"}'));raise exception 'Write';exception when invalid_parameter_value then null;end;
 begin perform public.reconcile_integration_draft(a,s,d,k,jsonb_build_array(x||'{"plant_ref":"SIM-PLANT-OTHER"}'));raise exception 'Wrong plant';exception when invalid_parameter_value then null;end;
 begin perform public.reconcile_integration_draft(a,s,d,k,jsonb_build_array(x||'{"asset_ref":"https://example.test"}'));raise exception 'URL';exception when invalid_parameter_value then null;end;
 begin perform public.reconcile_integration_draft(a,s,d,k,jsonb_build_array(x||'{"token":"secret"}'));raise exception 'Extra field';exception when invalid_parameter_value then null;end;
 begin perform public.reconcile_integration_draft(a,s,d,k,jsonb_build_array(x-'asset_ref'));raise exception 'Missing field';exception when invalid_parameter_value then null;end;
 select jsonb_agg(x||jsonb_build_object('asset_ref','SIM-ASSET-'||n)) into large from generate_series(1,101) n;
 begin perform public.reconcile_integration_draft(a,s,d,k,large);raise exception 'Large batch';exception when invalid_parameter_value then null;end;
 begin perform public.reconcile_integration_draft(a,o,d,k,jsonb_build_array(x));raise exception 'Other site';exception when insufficient_privilege then null;end;
 begin perform public.reconcile_integration_draft(a,s,d,k,jsonb_build_array(x,y));raise exception 'Rollback' using errcode='P1603';exception when sqlstate 'P1603' then null;end;
 v:=public.reconcile_integration_draft(a,s,d,k,jsonb_build_array(x,y));
 if v->>'status'<>'matched' or v->>'local_count'<>'2' or v->>'input_count'<>'2' or v->>'matched_count'<>'2' or v->>'retired_count'<>'1' or v->>'missing_count'<>'0' or v->>'unknown_count'<>'0' or v->>'effect'<>'none' then raise exception 'Incorrect exact match %',v;end if;
 if v is distinct from public.reconcile_integration_draft(a,s,d,k,jsonb_build_array(y,x)) then raise exception 'Order-dependent retry';end if;
 if (select count(*) from jsonb_object_keys(v))<>12 or v ?| array['actor_user_id','input_digest','request_id','asset_ref','plant_ref','items'] then raise exception 'Privacy leak';end if;
 begin perform public.reconcile_integration_draft(a,s,d,k,jsonb_build_array(x,z));raise exception 'Changed batch';exception when unique_violation then null;end;
 begin perform public.reconcile_integration_draft(a,o,od,k,jsonb_build_array(x,y));raise exception 'Cross draft request';exception when unique_violation then null;end;
 w:=public.reconcile_integration_draft(a,s,d,gen_random_uuid(),jsonb_build_array(x,z,unknown_ref));
 if w->>'status'<>'differences' or w->>'matched_count'<>'1' or w->>'missing_count'<>'1' or w->>'unknown_count'<>'2' then raise exception 'Incorrect differences %',w;end if;
 w:=public.reconcile_integration_draft(a,s,d,gen_random_uuid(),'[]');
 if w->>'status'<>'differences' or w->>'missing_count'<>'2' then raise exception 'Empty input not evaluated';end if;
 w:=public.reconcile_integration_draft(a,o,od,gen_random_uuid(),'[]');
 if w->>'status'<>'no_data' or w->>'local_count'<>'0' then raise exception 'Empty local scope';end if;
 update public.organization_modules set enabled=false where organization_id=a and module_key='equipment';
 begin perform public.reconcile_integration_draft(a,s,d,k,jsonb_build_array(x,y));raise exception 'Source disabled replay';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key='equipment';
 perform public.retire_equipment(a,asset_b);
 if v is distinct from public.reconcile_integration_draft(a,s,d,k,jsonb_build_array(x,y)) then raise exception 'Retry reevaluated';end if;
 w:=public.reconcile_integration_draft(a,s,d,gen_random_uuid(),jsonb_build_array(x));
 if w->>'status'<>'matched' or w->>'local_count'<>'1' or w->>'retired_count'<>'2' then raise exception 'Retirement not reflected';end if;
 perform public.archive_integration_draft(a,s,d);
 begin perform public.reconcile_integration_draft(a,s,d,k,jsonb_build_array(x,y));raise exception 'Archived replay';exception when insufficient_privilege then null;end;
 -- F16.04: archived historical receipts remain readable with exactly the original projection.
 if (select count(*) from public.list_integration_reconciliations(a,s,d,null,null))<>4
 or (select count(*) from public.list_integration_reconciliations(a,s,d,null,'matched'))<>2
 or (select count(*) from public.list_integration_reconciliations(a,s,d,null,'differences'))<>2
 or exists(select 1 from public.list_integration_reconciliations(a,s,d,null,'no_data')) then raise exception 'History scope/filter';end if;
 if not exists(select 1 from public.list_integration_reconciliations(a,s,d,null,null) h where to_jsonb(h)=v) then raise exception 'History changed receipt or exposed fields';end if;
 select h.run_id into cursor_id from public.list_integration_reconciliations(a,s,d,null,null) h limit 1;
 if cursor_id is distinct from (w->>'run_id')::uuid or (select count(*) from public.list_integration_reconciliations(a,s,d,cursor_id,null))<>3 then raise exception 'History order/cursor';end if;
 begin perform public.list_integration_reconciliations(a,o,od,cursor_id,null);raise exception 'Cross draft cursor';exception when invalid_parameter_value then null;end;
 begin perform public.list_integration_reconciliations(a,s,d,cursor_id,'differences');raise exception 'Cross filter cursor';exception when invalid_parameter_value then null;end;
 begin perform public.list_integration_reconciliations(a,s,d,null,'connected');raise exception 'Invalid filter';exception when invalid_parameter_value then null;end;
 begin perform public.list_integration_reconciliations(a,o,d,null,null);raise exception 'Wrong draft scope';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=false where organization_id=a and module_key='equipment';
 begin perform public.list_integration_reconciliations(a,s,d,null,null);raise exception 'Disabled equipment history';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key='equipment';
 -- Exercise a full page inside a savepoint without changing the original fixture totals.
 begin
  for i in 1..51 loop perform public.reconcile_integration_draft(a,o,od,gen_random_uuid(),'[]');end loop;
  if (select count(*) from public.list_integration_reconciliations(a,o,od,null,'no_data'))<>51 then raise exception 'Page bound';end if;
  select h.run_id into cursor_id from public.list_integration_reconciliations(a,o,od,null,'no_data') h offset 49 limit 1;
  if (select count(*) from public.list_integration_reconciliations(a,o,od,cursor_id,'no_data'))<>2 then raise exception 'Page continuation';end if;
  raise exception 'Rollback page fixture' using errcode='P1604';
 exception when sqlstate 'P1604' then null;end;
 perform set_config('int.d',d::text,true);perform set_config('int.od',od::text,true);perform set_config('int.run',v->>'run_id',true);
end $$;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;o uuid:=current_setting('visitors.other_site')::uuid;od uuid:=current_setting('int.od')::uuid;u uuid;
begin
 foreach u in array array['00000000-0000-4000-8000-000000000994'::uuid,'00000000-0000-4000-8000-000000000993'::uuid,'00000000-0000-4000-8000-000000000995'::uuid,'00000000-0000-4000-8000-000000000992'::uuid] loop
  perform set_config('request.jwt.claim.sub',u::text,true);
  begin perform public.reconcile_integration_draft(a,o,od,gen_random_uuid(),'[]');raise exception 'Unauthorized reconciliation';exception when insufficient_privilege then null;end;
  if u='00000000-0000-4000-8000-000000000994'::uuid then
   if (select count(*) from public.list_integration_reconciliations(a,current_setting('visitors.site')::uuid,current_setting('int.d')::uuid,null,null))<>4 then raise exception 'Admin history denied';end if;
  else
   begin perform public.list_integration_reconciliations(a,current_setting('visitors.site')::uuid,current_setting('int.d')::uuid,null,null);raise exception 'Unauthorized history';exception when insufficient_privilege then null;end;
  end if;
 end loop;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
update public.organization_modules set enabled=false where organization_id=current_setting('visitors.a')::uuid and module_key='integrations';
do $$ begin
 begin perform public.list_integration_reconciliations(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid,current_setting('int.d')::uuid,null,null);raise exception 'Disabled integration history';exception when insufficient_privilege then null;end;
 begin perform public.reconcile_integration_draft(current_setting('visitors.a')::uuid,current_setting('visitors.other_site')::uuid,current_setting('int.od')::uuid,gen_random_uuid(),'[]');raise exception 'Disabled integration';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare id_run uuid:=current_setting('int.run')::uuid;r text;
begin
 if (select count(*) from sv_private.integration_reconciliations)<>5 or (select count(*) from sv_private.audit_events where entity_type='integration_reconciliation')<>5 then raise exception 'Receipt/audit count';end if;
 if (select count(*) from sv_private.integration_asset_mappings)<>3 or (select count(*) from sv_private.integration_site_mappings)<>2 or (select count(*) from sv_private.equipment_assets)<>4
 or exists(select 1 from sv_private.equipment_maintenance) or exists(select 1 from sv_private.automation_simulations) or exists(select 1 from sv_private.communication_messages) or exists(select 1 from sv_private.integration_drafts where connection_state<>'not_connected') then raise exception 'Unexpected operational effect';end if;
 begin update sv_private.integration_reconciliations set matched_count=0 where id=id_run;raise exception 'Mutable receipt';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.integration_reconciliations where id=id_run;raise exception 'Deleted receipt';exception when object_not_in_prerequisite_state then null;end;
 if not exists(select 1 from pg_class where oid='sv_private.integration_reconciliations'::regclass and relrowsecurity) then raise exception 'No RLS';end if;
 foreach r in array array['anon','authenticated','service_role'] loop
  if has_table_privilege(r,'sv_private.integration_reconciliations','SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') or has_any_column_privilege(r,'sv_private.integration_reconciliations','SELECT,INSERT,UPDATE,REFERENCES') or has_function_privilege(r,'sv_private.guard_integration_reconciliation()','EXECUTE') then raise exception 'Direct grants';end if;
  if has_function_privilege(r,'public.list_integration_reconciliations(uuid,uuid,uuid,uuid,text)','EXECUTE') is distinct from (r='authenticated') then raise exception 'History RPC grant';end if;
  if has_function_privilege(r,'public.reconcile_integration_draft(uuid,uuid,uuid,uuid,jsonb)','EXECUTE') is distinct from (r='authenticated') then raise exception 'RPC grant';end if;
 end loop;
end $$;
rollback;
select 'F16.03 synthetic contract, reconciliation counts, idempotency, scope, rollback and no effects passed' as result;
