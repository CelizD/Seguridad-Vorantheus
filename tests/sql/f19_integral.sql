\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000002491','pi19-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000002492','pi19-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000002493','pi19-guard@example.test',now()),
('00000000-0000-4000-8000-000000002494','pi19-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000002495','pi19-supervisor@example.test',now()),
('00000000-0000-4000-8000-000000002496','pi19-admin@example.test',now());
set local role service_role;
select set_config('p19.a',public.provision_organization('90000000-0000-4000-8000-000000002491','Patrol A','00000000-0000-4000-8000-000000002491')::text,true);
select set_config('p19.b',public.provision_organization('90000000-0000-4000-8000-000000002492','Patrol B','00000000-0000-4000-8000-000000002492')::text,true);
reset role;
select set_config('p19.site','92000000-0000-4000-8000-000000002491',true);
select set_config('p19.other_site','92000000-0000-4000-8000-000000002492',true);
select set_config('p19.bsite','92000000-0000-4000-8000-000000002493',true);
select set_config('p19.post','93000000-0000-4000-8000-000000002491',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('p19.a')::uuid,'00000000-0000-4000-8000-000000002493','guard'),
(current_setting('p19.a')::uuid,'00000000-0000-4000-8000-000000002494','guard'),
(current_setting('p19.a')::uuid,'00000000-0000-4000-8000-000000002495','supervisor'),
(current_setting('p19.a')::uuid,'00000000-0000-4000-8000-000000002496','admin');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000002491',current_setting('p19.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000002492',current_setting('p19.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('p19.site')::uuid,current_setting('p19.a')::uuid,'91000000-0000-4000-8000-000000002491','Site A1'),
(current_setting('p19.other_site')::uuid,current_setting('p19.a')::uuid,'91000000-0000-4000-8000-000000002491','Site A2'),
(current_setting('p19.bsite')::uuid,current_setting('p19.b')::uuid,'91000000-0000-4000-8000-000000002492','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('p19.post')::uuid,current_setting('p19.a')::uuid,current_setting('p19.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000002492',current_setting('p19.a')::uuid,current_setting('p19.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000002493',current_setting('p19.b')::uuid,current_setting('p19.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('p19.a')::uuid,current_setting('p19.site')::uuid,'00000000-0000-4000-8000-000000002495'),
(current_setting('p19.a')::uuid,current_setting('p19.site')::uuid,'00000000-0000-4000-8000-000000002493'),
(current_setting('p19.a')::uuid,current_setting('p19.site')::uuid,'00000000-0000-4000-8000-000000002494');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002491',true);
reset role;
insert into public.posts(id,organization_id,site_id,name) values('93000000-0000-4000-8000-000000002494',current_setting('p19.a')::uuid,current_setting('p19.site')::uuid,'Other entrance');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002491',true);
do $$
declare a uuid:=current_setting('p19.a')::uuid;si uuid:=current_setting('p19.site')::uuid;p uuid:=current_setting('p19.post')::uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');k uuid:=gen_random_uuid();i uuid;j uuid;o uuid;c uuid;n uuid;rec jsonb;actor uuid:='00000000-0000-4000-8000-000000002493';
begin
 perform public.upsert_personnel_profile(a,actor,'P19-93','Guard fictitious');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('p19.shift',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);
 actor:='00000000-0000-4000-8000-000000002494';perform public.upsert_personnel_profile(a,actor,'P19-94','Other guard');perform public.set_personnel_post(a,actor,'93000000-0000-4000-8000-000000002494',true);
 perform set_config('p19.other_shift',public.schedule_work_shift(a,actor,'93000000-0000-4000-8000-000000002494',t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);

 actor:='00000000-0000-4000-8000-000000002495';perform public.upsert_personnel_profile(a,actor,'P19-95','Supervisor synthetic');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('p19.relief',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);


 update public.organization_modules set enabled=true where organization_id=a and module_key='parcels';
 i:=public.register_parcel_receiving_point(a,si,p,gen_random_uuid());
 perform set_config('p19.point',i::text,true);
end $$;

select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002493',true);
select public.submit_attendance_operation(current_setting('p19.a')::uuid,current_setting('p19.shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002494',true);
select public.submit_attendance_operation(current_setting('p19.a')::uuid,current_setting('p19.other_shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002495',true);
select public.submit_attendance_operation(current_setting('p19.a')::uuid,current_setting('p19.relief')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002493',true);
reset role;
-- A synthetic outage at each mutation stage must roll back business state and audit.
create function sv_private.p19_test_audit_failure() returns trigger language plpgsql set search_path='' as $$
begin
 if new.entity_type=current_setting('p19.fail',true) then raise exception 'Synthetic audit outage' using errcode='P1905';end if;
 return new;
end $$;
create trigger p19_test_audit_failure before insert on sv_private.audit_events for each row execute function sv_private.p19_test_audit_failure();
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002493',true);
do $$ declare a uuid:=current_setting('p19.a')::uuid;s uuid:=current_setting('p19.shift')::uuid;k uuid:=gen_random_uuid();r uuid;i integer;
begin
 perform set_config('p19.fail','parcel_receipt',true);
 begin perform public.record_parcel_receipt(a,s,k,'box','unknown','AREA-01','carrier_label','DOC-1',true);raise exception 'Receipt without audit';exception when sqlstate 'P1905' then null;end;
 if exists(select 1 from public.list_shift_parcel_receipts(a,s)) then raise exception 'Receipt did not roll back';end if;
 perform set_config('p19.fail','',true);
 r:=public.record_parcel_receipt(a,s,k,'box','unknown','AREA-01','carrier_label','DOC-1',true);
 if public.record_parcel_receipt(a,s,k,'box','unknown','AREA-01','carrier_label','DOC-1',true) is distinct from r then raise exception 'Receipt replay';end if;
 perform set_config('p19.receipt',r::text,true);
 for i in 1..4 loop
  perform public.record_parcel_receipt(a,s,gen_random_uuid(),'bag','intact','AREA-02','none',null,true);
 end loop;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002496',true);
do $$ declare a uuid:=current_setting('p19.a')::uuid;s uuid:=current_setting('p19.site')::uuid;r uuid:=current_setting('p19.receipt')::uuid;k uuid:=gen_random_uuid();p uuid;
begin
 perform set_config('p19.fail','parcel_delivery',true);
 begin perform public.create_parcel_delivery_authorization(a,s,r,k,60);raise exception 'Authorization without audit';exception when sqlstate 'P1905' then null;end;
 if not exists(select 1 from public.list_parcel_custody(a,s,null) where receipt_id=r and state='received') then raise exception 'Authorization did not roll back';end if;
 perform set_config('p19.fail','',true);
 p:=public.create_parcel_delivery_authorization(a,s,r,k,60);
 if public.create_parcel_delivery_authorization(a,s,r,k,60) is distinct from p then raise exception 'Authorization replay';end if;
 perform set_config('p19.pass',p::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002495',true);
do $$ declare a uuid:=current_setting('p19.a')::uuid;s uuid:=current_setting('p19.relief')::uuid;p uuid:=current_setting('p19.pass')::uuid;k uuid:=gen_random_uuid();d uuid;
begin
 perform set_config('p19.fail','parcel_delivery',true);
 begin perform public.record_parcel_delivery(a,s,k,p,true);raise exception 'Delivery without audit';exception when sqlstate 'P1905' then null;end;
 if public.validate_parcel_delivery(a,s,p)->>'authorization_id'<>p::text then raise exception 'Delivery did not roll back';end if;
 perform set_config('p19.fail','',true);
 d:=public.record_parcel_delivery(a,s,k,p,true);
 if public.record_parcel_delivery(a,s,k,p,true) is distinct from d then raise exception 'Delivery replay';end if;
 perform set_config('p19.delivery',d::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002496',true);
do $$ declare a uuid:=current_setting('p19.a')::uuid;s uuid:=current_setting('p19.site')::uuid;j jsonb;
begin
 if (select count(*) from public.list_parcel_history(a,s,7))<>6 then raise exception 'Wrong history count';end if;
 if exists(select 1 from public.list_parcel_history(a,s,7) x where to_jsonb(x) ?| array['actor_user_id','document_ref','destination_code','authorization_id','delivery_id']) then raise exception 'History disclosure';end if;
 j:=public.get_parcel_report(a,s,7);
 if not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'key'='received' and x->>'count'='5') or not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'key'='delivered' and x->>'status'='suppressed' and x->'count'='null'::jsonb) then raise exception 'Report privacy';end if;
 perform set_config('p19.fail','parcel_report',true);
 begin perform public.export_parcel_report(a,s,7);raise exception 'Export without audit';exception when sqlstate 'P1905' then null;end;
 perform set_config('p19.fail','',true);
 if public.export_parcel_report(a,s,7) is distinct from j then raise exception 'Export report mismatch';end if;
end $$;
reset role;
drop trigger p19_test_audit_failure on sv_private.audit_events;
drop function sv_private.p19_test_audit_failure();
update public.organization_members set status='suspended' where organization_id=current_setting('p19.a')::uuid and user_id='00000000-0000-4000-8000-000000002496';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002496',true);
do $$ declare a uuid:=current_setting('p19.a')::uuid;s uuid:=current_setting('p19.site')::uuid;f text;
begin
 foreach f in array array['list_parcel_history','get_parcel_report','export_parcel_report'] loop
  begin execute format('select public.%I($1,$2,7)',f) using a,s;raise exception 'Suspended manager %',f;exception when insufficient_privilege then null;end;
 end loop;
 begin perform public.list_parcel_custody(a,s,null);raise exception 'Suspended custody';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('p19.a')::uuid;p uuid:=current_setting('p19.pass')::uuid;
begin
 if (select count(*) from sv_private.parcel_receipts where organization_id=a)<>5 or (select count(*) from sv_private.parcel_delivery_authorizations where organization_id=a)<>1 then raise exception 'Business state count';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='parcel_receipt' and action='record')<>5 or (select count(*) from sv_private.audit_events where organization_id=a and entity_type='parcel_delivery')<>2 or (select count(*) from sv_private.audit_events where organization_id=a and entity_type='parcel_report' and action='export')<>1 then raise exception 'Audit cardinality';end if;
 if not exists(select 1 from sv_private.parcel_delivery_authorizations where id=p and delivered_by='00000000-0000-4000-8000-000000002495' and delivery_id=current_setting('p19.delivery')::uuid and revoked_at is null) then raise exception 'Delivery identity';end if;
 if exists(select 1 from sv_private.audit_events where organization_id=a and entity_type in ('parcel_receipt','parcel_delivery','parcel_report') and details ?| array['destination_code','document_ref','request_id','recipient']) then raise exception 'Audit disclosure';end if;
end $$;
rollback;
select 'F19.05 end-to-end receipt, authorization, delivery, report rollback/replay, suppression and suspended access passed' as result;
