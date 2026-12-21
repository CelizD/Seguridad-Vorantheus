\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000002191','pd-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000002192','pd-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000002193','pd-guard@example.test',now()),
('00000000-0000-4000-8000-000000002194','pd-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000002195','pd-supervisor@example.test',now());
set local role service_role;
select set_config('pd.a',public.provision_organization('90000000-0000-4000-8000-000000002191','Patrol A','00000000-0000-4000-8000-000000002191')::text,true);
select set_config('pd.b',public.provision_organization('90000000-0000-4000-8000-000000002192','Patrol B','00000000-0000-4000-8000-000000002192')::text,true);
reset role;
select set_config('pd.site','92000000-0000-4000-8000-000000002191',true);
select set_config('pd.other_site','92000000-0000-4000-8000-000000002192',true);
select set_config('pd.bsite','92000000-0000-4000-8000-000000002193',true);
select set_config('pd.post','93000000-0000-4000-8000-000000002191',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('pd.a')::uuid,'00000000-0000-4000-8000-000000002193','guard'),
(current_setting('pd.a')::uuid,'00000000-0000-4000-8000-000000002194','guard'),
(current_setting('pd.a')::uuid,'00000000-0000-4000-8000-000000002195','supervisor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000002191',current_setting('pd.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000002192',current_setting('pd.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('pd.site')::uuid,current_setting('pd.a')::uuid,'91000000-0000-4000-8000-000000002191','Site A1'),
(current_setting('pd.other_site')::uuid,current_setting('pd.a')::uuid,'91000000-0000-4000-8000-000000002191','Site A2'),
(current_setting('pd.bsite')::uuid,current_setting('pd.b')::uuid,'91000000-0000-4000-8000-000000002192','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('pd.post')::uuid,current_setting('pd.a')::uuid,current_setting('pd.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000002192',current_setting('pd.a')::uuid,current_setting('pd.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000002193',current_setting('pd.b')::uuid,current_setting('pd.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('pd.a')::uuid,current_setting('pd.site')::uuid,'00000000-0000-4000-8000-000000002195'),
(current_setting('pd.a')::uuid,current_setting('pd.site')::uuid,'00000000-0000-4000-8000-000000002193'),
(current_setting('pd.a')::uuid,current_setting('pd.site')::uuid,'00000000-0000-4000-8000-000000002194');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002191',true);
reset role;
insert into public.posts(id,organization_id,site_id,name) values('93000000-0000-4000-8000-000000002194',current_setting('pd.a')::uuid,current_setting('pd.site')::uuid,'Other entrance');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002191',true);
do $$
declare a uuid:=current_setting('pd.a')::uuid;si uuid:=current_setting('pd.site')::uuid;p uuid:=current_setting('pd.post')::uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');k uuid:=gen_random_uuid();i uuid;j uuid;o uuid;c uuid;n uuid;rec jsonb;actor uuid:='00000000-0000-4000-8000-000000002193';
begin
 perform public.upsert_personnel_profile(a,actor,'PD-93','Guard fictitious');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('pd.shift',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);
 actor:='00000000-0000-4000-8000-000000002194';perform public.upsert_personnel_profile(a,actor,'PD-94','Other guard');perform public.set_personnel_post(a,actor,'93000000-0000-4000-8000-000000002194',true);
 perform set_config('pd.other_shift',public.schedule_work_shift(a,actor,'93000000-0000-4000-8000-000000002194',t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);

 actor:='00000000-0000-4000-8000-000000002195';perform public.upsert_personnel_profile(a,actor,'PD-95','Supervisor synthetic');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('pd.relief',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);


 update public.organization_modules set enabled=true where organization_id=a and module_key='parcels';
 i:=public.register_parcel_receiving_point(a,si,p,gen_random_uuid());
 perform set_config('pd.point',i::text,true);
end $$;

select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002193',true);
select public.submit_attendance_operation(current_setting('pd.a')::uuid,current_setting('pd.shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002194',true);
select public.submit_attendance_operation(current_setting('pd.a')::uuid,current_setting('pd.other_shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002195',true);
select public.submit_attendance_operation(current_setting('pd.a')::uuid,current_setting('pd.relief')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002193',true);
do $$ declare a uuid:=current_setting('pd.a')::uuid;s uuid:=current_setting('pd.shift')::uuid;i integer;
begin
 for i in 1..4 loop
  perform set_config('pd.receipt'||i,public.record_parcel_receipt(a,s,gen_random_uuid(),'box','unknown','AREA-01','carrier_label','DOC-1',true)::text,true);
 end loop;
 begin perform public.create_parcel_delivery_authorization(a,current_setting('pd.site')::uuid,current_setting('pd.receipt1')::uuid,gen_random_uuid(),60);raise exception 'Operator authorized';exception when insufficient_privilege then null;end;
 begin perform public.list_parcel_custody(a,current_setting('pd.site')::uuid,null);raise exception 'Operator custody';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002191',true);
do $$ declare a uuid:=current_setting('pd.a')::uuid;s uuid:=current_setting('pd.site')::uuid;k uuid:=gen_random_uuid();r uuid:=current_setting('pd.receipt1')::uuid;i uuid;j uuid;l uuid;
begin
 if (select count(*) from public.list_parcel_custody(a,s,null) where state='received')<>4 then raise exception 'Initial custody';end if;
 i:=public.create_parcel_delivery_authorization(a,s,r,k,60);
 if public.create_parcel_delivery_authorization(a,s,r,k,60) is distinct from i then raise exception 'Authorize replay';end if;
 begin perform public.create_parcel_delivery_authorization(a,s,r,k,30);raise exception 'Altered replay';exception when unique_violation then null;end;
 begin perform public.create_parcel_delivery_authorization(a,s,r,gen_random_uuid(),60);raise exception 'Duplicate outstanding';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.create_parcel_delivery_authorization(a,s,current_setting('pd.receipt2')::uuid,gen_random_uuid(),481);raise exception 'Unbounded validity';exception when invalid_parameter_value then null;end;
 begin perform public.create_parcel_delivery_authorization(a,current_setting('pd.other_site')::uuid,r,gen_random_uuid(),60);raise exception 'Cross-site receipt';exception when insufficient_privilege then null;end;
 j:=public.create_parcel_delivery_authorization(a,s,current_setting('pd.receipt2')::uuid,gen_random_uuid(),60);
 perform public.revoke_parcel_delivery_authorization(a,s,j);perform public.revoke_parcel_delivery_authorization(a,s,j);
 l:=public.create_parcel_delivery_authorization(a,s,current_setting('pd.receipt4')::uuid,gen_random_uuid(),60);
 if (select count(*) from public.list_parcel_custody(a,s,null) where state='authorized')<>2 or (select count(*) from public.list_parcel_custody(a,s,null) where state='received')<>2 then raise exception 'Custody state';end if;
 if exists(select 1 from public.list_parcel_custody(a,s,null) x where (select count(*) from jsonb_object_keys(to_jsonb(x)))<>11 or to_jsonb(x) ?| array['actor_user_id','request_id','document_ref','shift_id','created_by','delivered_by']) then raise exception 'Admin projection';end if;
 perform set_config('pd.pass1',i::text,true);perform set_config('pd.revoked',j::text,true);perform set_config('pd.pass4',l::text,true);perform set_config('pd.create_request',k::text,true);
end $$;
-- Expired authorization fixture with coherent internal times; no external data.
reset role;
do $$ declare t timestamptz:=clock_timestamp()-interval '30 minutes';i uuid;
begin
 insert into sv_private.parcel_delivery_authorizations(organization_id,site_id,post_id,receipt_id,valid_minutes,created_at,expires_at,created_by,request_id)
 values(current_setting('pd.a')::uuid,current_setting('pd.site')::uuid,current_setting('pd.post')::uuid,current_setting('pd.receipt3')::uuid,15,t,t+interval '15 minutes','00000000-0000-4000-8000-000000002191',gen_random_uuid()) returning id into i;
 perform set_config('pd.expired',i::text,true);
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002191',true);
do $$ declare a uuid:=current_setting('pd.a')::uuid;s uuid:=current_setting('pd.site')::uuid;
begin
 if not exists(select 1 from public.list_parcel_custody(a,s,null) where authorization_id=current_setting('pd.expired')::uuid and state='expired') then raise exception 'Expired state';end if;
 begin perform public.create_parcel_delivery_authorization(a,s,current_setting('pd.receipt3')::uuid,gen_random_uuid(),60);raise exception 'Expired not revoked';exception when object_not_in_prerequisite_state then null;end;
 perform public.retire_parcel_receiving_point(a,s,current_setting('pd.point')::uuid);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002194',true);
do $$ declare a uuid:=current_setting('pd.a')::uuid;s uuid:=current_setting('pd.other_shift')::uuid;p uuid:=current_setting('pd.pass1')::uuid;
begin
 begin perform public.validate_parcel_delivery(a,s,p);raise exception 'Cross-post preview';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.record_parcel_delivery(a,s,gen_random_uuid(),p,true);raise exception 'Cross-post delivery';exception when object_not_in_prerequisite_state then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002195',true);
do $$ declare a uuid:=current_setting('pd.a')::uuid;s uuid:=current_setting('pd.relief')::uuid;p uuid:=current_setting('pd.pass1')::uuid;k uuid:=gen_random_uuid();d uuid;x jsonb;r text;
begin
 x:=public.validate_parcel_delivery(a,s,p);
 if x->>'authorization_id'<>p::text or x->>'receipt_id'<>current_setting('pd.receipt1') or x->>'destination_code'<>'AREA-01' or (select count(*) from jsonb_object_keys(x))<>6 or x ?| array['document_ref','actor_user_id','request_id','shift_id'] then raise exception 'Preview projection';end if;
 foreach r in array array['pd.revoked','pd.expired'] loop
  begin perform public.validate_parcel_delivery(a,s,current_setting(r)::uuid);raise exception 'Invalid preview';exception when object_not_in_prerequisite_state then null;end;
  begin perform public.record_parcel_delivery(a,s,gen_random_uuid(),current_setting(r)::uuid,true);raise exception 'Invalid delivery';exception when object_not_in_prerequisite_state then null;end;
 end loop;
 begin perform public.validate_parcel_delivery(current_setting('pd.b')::uuid,s,p);raise exception 'Foreign tenant';exception when insufficient_privilege then null;end;
 begin perform public.record_parcel_delivery(a,s,k,p,false);raise exception 'No confirmation';exception when invalid_parameter_value then null;end;
 d:=public.record_parcel_delivery(a,s,k,p,true);
 if public.record_parcel_delivery(a,s,k,p,true) is distinct from d then raise exception 'Delivery replay';end if;
 begin perform public.record_parcel_delivery(a,s,k,current_setting('pd.pass4')::uuid,true);raise exception 'Changed replay';exception when unique_violation then null;end;
 begin perform public.record_parcel_delivery(a,s,gen_random_uuid(),p,true);raise exception 'Double delivery';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.validate_parcel_delivery(a,s,p);raise exception 'Consumed preview';exception when object_not_in_prerequisite_state then null;end;
 perform set_config('pd.delivery',d::text,true);
end $$;
-- A failed audit must roll back every delivery field.
reset role;
create function sv_private.pd_test_reject_delivery() returns trigger language plpgsql set search_path='' as $$
begin
 if new.entity_type='parcel_delivery' and new.action='deliver' then raise exception 'Synthetic audit outage' using errcode='P1903';end if;
 return new;
end $$;
create trigger pd_test_reject_delivery before insert on sv_private.audit_events for each row execute function sv_private.pd_test_reject_delivery();
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002193',true);
do $$ declare a uuid:=current_setting('pd.a')::uuid;s uuid:=current_setting('pd.shift')::uuid;p uuid:=current_setting('pd.pass4')::uuid;k uuid:=gen_random_uuid();
begin
 begin perform public.record_parcel_delivery(a,s,k,p,true);raise exception 'Delivery succeeded without audit';exception when sqlstate 'P1903' then null;end;
 if public.validate_parcel_delivery(a,s,p)->>'authorization_id'<>p::text then raise exception 'Rollback did not restore authorization';end if;
 perform set_config('pd.retry',k::text,true);
end $$;
reset role;
drop trigger pd_test_reject_delivery on sv_private.audit_events;
drop function sv_private.pd_test_reject_delivery();
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002193',true);
select public.record_parcel_delivery(current_setting('pd.a')::uuid,current_setting('pd.shift')::uuid,current_setting('pd.retry')::uuid,current_setting('pd.pass4')::uuid,true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002191',true);
do $$ declare a uuid:=current_setting('pd.a')::uuid;s uuid:=current_setting('pd.site')::uuid;p uuid:=current_setting('pd.pass1')::uuid;r uuid:=current_setting('pd.receipt1')::uuid;
begin
 if not exists(select 1 from public.list_parcel_custody(a,s,null) where receipt_id=r and state='delivered' and delivery_id=current_setting('pd.delivery')::uuid) then raise exception 'Delivered status';end if;
 begin perform public.revoke_parcel_delivery_authorization(a,s,p);raise exception 'Revoked delivered';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.create_parcel_delivery_authorization(a,s,r,gen_random_uuid(),60);raise exception 'Reauthorized delivered';exception when object_not_in_prerequisite_state then null;end;
 if public.create_parcel_delivery_authorization(a,s,r,current_setting('pd.create_request')::uuid,60) is distinct from p then raise exception 'Original request replay';end if;
 perform public.revoke_parcel_delivery_authorization(a,s,current_setting('pd.expired')::uuid);
 perform public.create_parcel_delivery_authorization(a,s,current_setting('pd.receipt3')::uuid,gen_random_uuid(),60);
 if (select count(*) from public.list_parcel_custody(a,s,null) where state='delivered')<>2 then raise exception 'Wrong delivered count';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002195',true);
select public.submit_attendance_operation(current_setting('pd.a')::uuid,current_setting('pd.relief')::uuid,'out',gen_random_uuid(),clock_timestamp(),true);
do $$ declare a uuid:=current_setting('pd.a')::uuid;s uuid:=current_setting('pd.relief')::uuid;
begin
 begin perform public.validate_parcel_delivery(a,s,current_setting('pd.pass4')::uuid);raise exception 'Closed shift preview';exception when insufficient_privilege then null;end;
 begin perform public.record_parcel_delivery(a,s,gen_random_uuid(),current_setting('pd.pass4')::uuid,true);raise exception 'Closed shift delivery';exception when object_not_in_prerequisite_state then null;end;
end $$;
reset role;
update public.organization_modules set enabled=false where organization_id=current_setting('pd.a')::uuid and module_key='parcels';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002191',true);
do $$ declare a uuid:=current_setting('pd.a')::uuid;s uuid:=current_setting('pd.site')::uuid;
begin
 begin perform public.list_parcel_custody(a,s,null);raise exception 'Disabled custody';exception when insufficient_privilege then null;end;
 begin perform public.create_parcel_delivery_authorization(a,s,current_setting('pd.receipt2')::uuid,gen_random_uuid(),60);raise exception 'Disabled authorization';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('pd.a')::uuid;f text;r text;p uuid:=current_setting('pd.pass1')::uuid;t timestamptz:=clock_timestamp();
begin
 if (select count(*) from sv_private.parcel_delivery_authorizations where organization_id=a and delivered_at is not null)<>2 or (select count(*) from sv_private.audit_events where organization_id=a and entity_type='parcel_delivery' and action='deliver')<>2 then raise exception 'Delivery audit count';end if;
 if not exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='parcel_delivery' and action='deliver' and entity_id=p::text and actor_user_id='00000000-0000-4000-8000-000000002195' and details->>'delivery_id'=current_setting('pd.delivery')) then raise exception 'Delivery attribution';end if;
 if exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='parcel_delivery' and details ?| array['destination_code','document_ref','request_id','recipient']) then raise exception 'Audit disclosure';end if;
 begin update sv_private.parcel_delivery_authorizations set delivered_at=null,delivery_id=null,delivered_by=null,delivery_shift_id=null,delivery_request_id=null where id=p;raise exception 'Reopened delivery';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.parcel_delivery_authorizations where id=p;raise exception 'Deleted delivery';exception when object_not_in_prerequisite_state then null;end;
 begin insert into sv_private.parcel_delivery_authorizations(organization_id,site_id,post_id,receipt_id,valid_minutes,created_at,expires_at,created_by,request_id) values(a,current_setting('pd.site')::uuid,current_setting('pd.post')::uuid,current_setting('pd.receipt1')::uuid,60,t,t+interval '60 minutes','00000000-0000-4000-8000-000000002191',gen_random_uuid());raise exception 'Database permitted new authorization after delivery';exception when unique_violation then null;end;
 if not (select relrowsecurity from pg_class where oid='sv_private.parcel_delivery_authorizations'::regclass) then raise exception 'Missing RLS';end if;
 foreach f in array array['create_parcel_delivery_authorization(uuid,uuid,uuid,uuid,integer)','revoke_parcel_delivery_authorization(uuid,uuid,uuid)','list_parcel_custody(uuid,uuid,uuid)','validate_parcel_delivery(uuid,uuid,uuid)','record_parcel_delivery(uuid,uuid,uuid,uuid,boolean)'] loop
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'public.'||f,'EXECUTE') is distinct from (r='authenticated') then raise exception 'RPC grant % %',f,r;end if;
  end loop;
 end loop;
 foreach r in array array['anon','authenticated','service_role'] loop
  if has_table_privilege(r,'sv_private.parcel_delivery_authorizations','SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') or has_any_column_privilege(r,'sv_private.parcel_delivery_authorizations','SELECT,INSERT,UPDATE,REFERENCES') or has_function_privilege(r,'sv_private.guard_parcel_delivery_authorization()','EXECUTE') then raise exception 'Private grant %',r;end if;
 end loop;
end $$;
rollback;
select 'F19.03 scoped custody, one-use delivery, expiry, revocation, replay, rollback, privacy and traceability passed' as result;
