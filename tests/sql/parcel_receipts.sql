\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000002091','pr-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000002092','pr-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000002093','pr-guard@example.test',now()),
('00000000-0000-4000-8000-000000002094','pr-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000002095','pr-supervisor@example.test',now());
set local role service_role;
select set_config('pr.a',public.provision_organization('90000000-0000-4000-8000-000000002091','Patrol A','00000000-0000-4000-8000-000000002091')::text,true);
select set_config('pr.b',public.provision_organization('90000000-0000-4000-8000-000000002092','Patrol B','00000000-0000-4000-8000-000000002092')::text,true);
reset role;
select set_config('pr.site','92000000-0000-4000-8000-000000002091',true);
select set_config('pr.other_site','92000000-0000-4000-8000-000000002092',true);
select set_config('pr.bsite','92000000-0000-4000-8000-000000002093',true);
select set_config('pr.post','93000000-0000-4000-8000-000000002091',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('pr.a')::uuid,'00000000-0000-4000-8000-000000002093','guard'),
(current_setting('pr.a')::uuid,'00000000-0000-4000-8000-000000002094','guard'),
(current_setting('pr.a')::uuid,'00000000-0000-4000-8000-000000002095','supervisor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000002091',current_setting('pr.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000002092',current_setting('pr.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('pr.site')::uuid,current_setting('pr.a')::uuid,'91000000-0000-4000-8000-000000002091','Site A1'),
(current_setting('pr.other_site')::uuid,current_setting('pr.a')::uuid,'91000000-0000-4000-8000-000000002091','Site A2'),
(current_setting('pr.bsite')::uuid,current_setting('pr.b')::uuid,'91000000-0000-4000-8000-000000002092','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('pr.post')::uuid,current_setting('pr.a')::uuid,current_setting('pr.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000002092',current_setting('pr.a')::uuid,current_setting('pr.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000002093',current_setting('pr.b')::uuid,current_setting('pr.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('pr.a')::uuid,current_setting('pr.site')::uuid,'00000000-0000-4000-8000-000000002095'),
(current_setting('pr.a')::uuid,current_setting('pr.site')::uuid,'00000000-0000-4000-8000-000000002093'),
(current_setting('pr.a')::uuid,current_setting('pr.site')::uuid,'00000000-0000-4000-8000-000000002094');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002091',true);
reset role;
insert into public.posts(id,organization_id,site_id,name) values('93000000-0000-4000-8000-000000002094',current_setting('pr.a')::uuid,current_setting('pr.site')::uuid,'Other entrance');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002091',true);
do $$
declare a uuid:=current_setting('pr.a')::uuid;si uuid:=current_setting('pr.site')::uuid;p uuid:=current_setting('pr.post')::uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');k uuid:=gen_random_uuid();i uuid;j uuid;o uuid;c uuid;n uuid;rec jsonb;actor uuid:='00000000-0000-4000-8000-000000002093';
begin
 perform public.upsert_personnel_profile(a,actor,'PR-93','Guard fictitious');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('pr.shift',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);
 actor:='00000000-0000-4000-8000-000000002094';perform public.upsert_personnel_profile(a,actor,'PR-94','Other guard');perform public.set_personnel_post(a,actor,'93000000-0000-4000-8000-000000002094',true);
 perform set_config('pr.other_shift',public.schedule_work_shift(a,actor,'93000000-0000-4000-8000-000000002094',t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);

 actor:='00000000-0000-4000-8000-000000002095';perform public.upsert_personnel_profile(a,actor,'PR-95','Supervisor synthetic');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('pr.relief',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);


 update public.organization_modules set enabled=true where organization_id=a and module_key='parcels';
 i:=public.register_parcel_receiving_point(a,si,p,gen_random_uuid());
 perform set_config('pr.point',i::text,true);
 update public.organization_modules set enabled=false where organization_id=a and module_key='parcels';
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002093',true);
do $$ declare a uuid:=current_setting('pr.a')::uuid;s uuid:=current_setting('pr.shift')::uuid;
begin
 begin perform public.record_parcel_receipt(a,s,gen_random_uuid(),'box','unknown','AREA-01','none',null,true);raise exception 'Disabled record';exception when insufficient_privilege then null;end;
 begin perform public.list_shift_parcel_receipts(a,s);raise exception 'Disabled list';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002091',true);
update public.organization_modules set enabled=true where organization_id=current_setting('pr.a')::uuid and module_key='parcels';
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002093',true);
do $$ declare a uuid:=current_setting('pr.a')::uuid;s uuid:=current_setting('pr.shift')::uuid;
begin
 begin perform public.record_parcel_receipt(a,s,gen_random_uuid(),'box','unknown','AREA-01','none',null,true);raise exception 'Unconfirmed shift';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.can_receive_parcels(a,s);raise exception 'Unconfirmed availability';exception when insufficient_privilege then null;end;
end $$;
select public.submit_attendance_operation(current_setting('pr.a')::uuid,current_setting('pr.shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002094',true);
select public.submit_attendance_operation(current_setting('pr.a')::uuid,current_setting('pr.other_shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
do $$ declare a uuid:=current_setting('pr.a')::uuid;s uuid:=current_setting('pr.other_shift')::uuid;
begin
 if public.can_receive_parcels(a,s) is distinct from false then raise exception 'Unconfigured post available';end if;
 begin perform public.record_parcel_receipt(a,s,gen_random_uuid(),'box','unknown','AREA-01','none',null,true);raise exception 'Unconfigured post accepted';exception when object_not_in_prerequisite_state then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002095',true);
select public.submit_attendance_operation(current_setting('pr.a')::uuid,current_setting('pr.relief')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002093',true);
do $$ declare a uuid:=current_setting('pr.a')::uuid;s uuid:=current_setting('pr.shift')::uuid;k uuid:=gen_random_uuid();i uuid;
begin
 if public.can_receive_parcels(a,s) is distinct from true then raise exception 'Active point not available';end if;
 begin perform public.record_parcel_receipt(a,s,k,'box','unknown','AREA-01','none',null,false);raise exception 'Missing confirmation';exception when invalid_parameter_value then null;end;
 begin perform public.record_parcel_receipt(a,s,k,'invalid','unknown','AREA-01','none',null,true);raise exception 'Invalid kind';exception when invalid_parameter_value then null;end;
 begin perform public.record_parcel_receipt(a,s,k,'box','invalid','AREA-01','none',null,true);raise exception 'Invalid condition';exception when invalid_parameter_value then null;end;
 begin perform public.record_parcel_receipt(a,s,k,'box','unknown','Full name','none',null,true);raise exception 'Invalid destination';exception when invalid_parameter_value then null;end;
 begin perform public.record_parcel_receipt(a,s,k,'box','unknown','AREA-01','none','DOC-1',true);raise exception 'Unexpected ref';exception when invalid_parameter_value then null;end;
 begin perform public.record_parcel_receipt(a,s,k,'box','unknown','AREA-01','carrier_label',null,true);raise exception 'Missing ref';exception when invalid_parameter_value then null;end;
 begin perform public.record_parcel_receipt(a,s,k,'box','unknown','AREA-01','delivery_note','<bad>',true);raise exception 'Invalid ref';exception when invalid_parameter_value then null;end;
 begin perform public.record_parcel_receipt(a,current_setting('pr.relief')::uuid,k,'box','unknown','AREA-01','none',null,true);raise exception 'Foreign shift';exception when insufficient_privilege then null;end;
 begin perform public.list_shift_parcel_receipts(a,current_setting('pr.relief')::uuid);raise exception 'Foreign shift list';exception when insufficient_privilege then null;end;
 begin perform public.record_parcel_receipt(current_setting('pr.b')::uuid,s,k,'box','unknown','AREA-01','none',null,true);raise exception 'Foreign tenant';exception when insufficient_privilege then null;end;
 i:=public.record_parcel_receipt(a,s,k,'box','damaged',' area-01 ','carrier_label',' doc-01 ',true);
 if public.record_parcel_receipt(a,s,k,'box','damaged','AREA-01','carrier_label','DOC-01',true) is distinct from i then raise exception 'Replay changed receipt';end if;
 begin perform public.record_parcel_receipt(a,s,k,'box','intact','AREA-01','carrier_label','DOC-01',true);raise exception 'Altered retry';exception when unique_violation then null;end;
 if not exists(select 1 from public.list_shift_parcel_receipts(a,s) where receipt_id=i and observed_condition='damaged' and destination_code='AREA-01' and document_ref='DOC-01') then raise exception 'Receipt projection';end if;
 if exists(select 1 from public.list_shift_parcel_receipts(a,s) x where (select count(*) from jsonb_object_keys(to_jsonb(x)))<>7 or to_jsonb(x) ?| array['actor_user_id','request_id','site_id','post_id','shift_id','receiving_point_id','recipient']) then raise exception 'Private projection';end if;
 perform set_config('pr.request',k::text,true);perform set_config('pr.receipt',i::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002091',true);
select public.retire_parcel_receiving_point(current_setting('pr.a')::uuid,current_setting('pr.site')::uuid,current_setting('pr.point')::uuid);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002093',true);
do $$ declare a uuid:=current_setting('pr.a')::uuid;s uuid:=current_setting('pr.shift')::uuid;
begin
 if public.can_receive_parcels(a,s) is distinct from false then raise exception 'Retired point';end if;
 begin perform public.record_parcel_receipt(a,s,gen_random_uuid(),'box','unknown','AREA-01','none',null,true);raise exception 'Retired point receipt';exception when object_not_in_prerequisite_state then null;end;
 if public.record_parcel_receipt(a,s,current_setting('pr.request')::uuid,'box','damaged','AREA-01','carrier_label','DOC-01',true) is distinct from current_setting('pr.receipt')::uuid then raise exception 'Existing replay after retirement';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002091',true);
select set_config('pr.new_point',public.register_parcel_receiving_point(current_setting('pr.a')::uuid,current_setting('pr.site')::uuid,current_setting('pr.post')::uuid,gen_random_uuid())::text,true);
reset role;
-- Reject the audit insert to prove the receipt transaction fails closed.
create function sv_private.pr_test_reject_audit() returns trigger language plpgsql set search_path='' as $$
begin
 if new.entity_type='parcel_receipt' then raise exception 'Synthetic audit outage' using errcode='P1902';end if;
 return new;
end $$;
create trigger pr_test_reject_audit before insert on sv_private.audit_events for each row execute function sv_private.pr_test_reject_audit();
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002093',true);
do $$ declare a uuid:=current_setting('pr.a')::uuid;s uuid:=current_setting('pr.shift')::uuid;k uuid:=gen_random_uuid();
begin
 begin perform public.record_parcel_receipt(a,s,k,'envelope','unknown','AREA-02','none',null,true);raise exception 'Receipt succeeded without audit';exception when sqlstate 'P1902' then null;end;
 perform set_config('pr.retry',k::text,true);
end $$;
reset role;
drop trigger pr_test_reject_audit on sv_private.audit_events;
drop function sv_private.pr_test_reject_audit();
do $$ begin
 if (select count(*) from sv_private.parcel_receipts where organization_id=current_setting('pr.a')::uuid)<>1 then raise exception 'Failed receipt persisted';end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002093',true);
do $$ declare a uuid:=current_setting('pr.a')::uuid;s uuid:=current_setting('pr.shift')::uuid;i integer;
begin
 perform set_config('pr.second',public.record_parcel_receipt(a,s,current_setting('pr.retry')::uuid,'envelope','unknown','AREA-02','none',null,true)::text,true);
 for i in 1..20 loop perform public.record_parcel_receipt(a,s,gen_random_uuid(),'bag','intact','AREA-03','none',null,true);end loop;
 if (select count(*) from public.list_shift_parcel_receipts(a,s))<>20 then raise exception 'Unbounded recent receipt list';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002095',true);
do $$ declare a uuid:=current_setting('pr.a')::uuid;s uuid:=current_setting('pr.relief')::uuid;
begin
 if (select count(*) from public.list_shift_parcel_receipts(a,s))<>0 then raise exception 'Supervisor saw foreign receipts';end if;
 perform public.record_parcel_receipt(a,s,gen_random_uuid(),'other','unknown','AREA-03','none',null,true);
 if (select count(*) from public.list_shift_parcel_receipts(a,s))<>1 then raise exception 'Own supervisor receipt';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002091',true);
do $$ declare a uuid:=current_setting('pr.a')::uuid;s uuid:=current_setting('pr.shift')::uuid;
begin
 begin perform public.list_shift_parcel_receipts(a,s);raise exception 'Manager read operational shift';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002093',true);
select public.submit_attendance_operation(current_setting('pr.a')::uuid,current_setting('pr.shift')::uuid,'out',gen_random_uuid(),clock_timestamp(),true);
do $$ declare a uuid:=current_setting('pr.a')::uuid;s uuid:=current_setting('pr.shift')::uuid;
begin
 begin perform public.record_parcel_receipt(a,s,current_setting('pr.request')::uuid,'box','damaged','AREA-01','carrier_label','DOC-01',true);raise exception 'Closed shift replay';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.list_shift_parcel_receipts(a,s);raise exception 'Closed shift list';exception when insufficient_privilege then null;end;
 begin perform public.can_receive_parcels(a,s);raise exception 'Closed shift availability';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('pr.a')::uuid;f text;r text;
begin
 if (select count(*) from sv_private.parcel_receipts where organization_id=a)<>23 or (select count(*) from sv_private.audit_events where organization_id=a and entity_type='parcel_receipt')<>23 then raise exception 'Receipt or audit count';end if;
 if not exists(select 1 from sv_private.parcel_receipts where id=current_setting('pr.receipt')::uuid and receiving_point_id=current_setting('pr.point')::uuid) or not exists(select 1 from sv_private.parcel_receipts where id=current_setting('pr.second')::uuid and receiving_point_id=current_setting('pr.new_point')::uuid) then raise exception 'Point version binding';end if;
 if exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='parcel_receipt' and (details ?| array['destination_code','document_ref','request_id','observed_condition'] or (select count(*) from jsonb_object_keys(details))<>6)) then raise exception 'Audit leakage';end if;
 begin update sv_private.parcel_receipts set destination_code='OTHER' where id=current_setting('pr.receipt')::uuid;raise exception 'Mutated receipt';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.parcel_receipts where id=current_setting('pr.receipt')::uuid;raise exception 'Deleted receipt';exception when object_not_in_prerequisite_state then null;end;
 if not (select relrowsecurity from pg_class where oid='sv_private.parcel_receipts'::regclass) then raise exception 'Missing RLS';end if;
 foreach f in array array['can_receive_parcels(uuid,uuid)','record_parcel_receipt(uuid,uuid,uuid,text,text,text,text,text,boolean)','list_shift_parcel_receipts(uuid,uuid)'] loop
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'public.'||f,'EXECUTE') is distinct from (r='authenticated') then raise exception 'RPC grant % %',f,r;end if;
  end loop;
 end loop;
 foreach r in array array['anon','authenticated','service_role'] loop
  if has_table_privilege(r,'sv_private.parcel_receipts','SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') or has_any_column_privilege(r,'sv_private.parcel_receipts','SELECT,INSERT,UPDATE,REFERENCES') or has_function_privilege(r,'sv_private.guard_parcel_receipt()','EXECUTE') or has_function_privilege(r,'sv_private.lock_parcel_operator_shift(uuid,uuid)','EXECUTE') or has_function_privilege(r,'sv_private.read_parcel_operator_shift(uuid,uuid)','EXECUTE') then raise exception 'Private grants %',r;end if;
 end loop;
end $$;
rollback;
select 'F19.02 receipt scope, point version, idempotency, documentation, rollback, privacy and audit passed' as result;
