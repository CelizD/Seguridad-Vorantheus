\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000002291','ph-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000002292','ph-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000002293','ph-guard@example.test',now()),
('00000000-0000-4000-8000-000000002294','ph-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000002295','ph-supervisor@example.test',now());
set local role service_role;
select set_config('ph.a',public.provision_organization('90000000-0000-4000-8000-000000002291','Patrol A','00000000-0000-4000-8000-000000002291')::text,true);
select set_config('ph.b',public.provision_organization('90000000-0000-4000-8000-000000002292','Patrol B','00000000-0000-4000-8000-000000002292')::text,true);
reset role;
select set_config('ph.site','92000000-0000-4000-8000-000000002291',true);
select set_config('ph.other_site','92000000-0000-4000-8000-000000002292',true);
select set_config('ph.bsite','92000000-0000-4000-8000-000000002293',true);
select set_config('ph.post','93000000-0000-4000-8000-000000002291',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('ph.a')::uuid,'00000000-0000-4000-8000-000000002293','guard'),
(current_setting('ph.a')::uuid,'00000000-0000-4000-8000-000000002294','guard'),
(current_setting('ph.a')::uuid,'00000000-0000-4000-8000-000000002295','supervisor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000002291',current_setting('ph.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000002292',current_setting('ph.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('ph.site')::uuid,current_setting('ph.a')::uuid,'91000000-0000-4000-8000-000000002291','Site A1'),
(current_setting('ph.other_site')::uuid,current_setting('ph.a')::uuid,'91000000-0000-4000-8000-000000002291','Site A2'),
(current_setting('ph.bsite')::uuid,current_setting('ph.b')::uuid,'91000000-0000-4000-8000-000000002292','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('ph.post')::uuid,current_setting('ph.a')::uuid,current_setting('ph.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000002292',current_setting('ph.a')::uuid,current_setting('ph.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000002293',current_setting('ph.b')::uuid,current_setting('ph.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('ph.a')::uuid,current_setting('ph.site')::uuid,'00000000-0000-4000-8000-000000002295'),
(current_setting('ph.a')::uuid,current_setting('ph.site')::uuid,'00000000-0000-4000-8000-000000002293'),
(current_setting('ph.a')::uuid,current_setting('ph.site')::uuid,'00000000-0000-4000-8000-000000002294');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002291',true);
reset role;
insert into public.posts(id,organization_id,site_id,name) values('93000000-0000-4000-8000-000000002294',current_setting('ph.a')::uuid,current_setting('ph.site')::uuid,'Other entrance');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002291',true);
do $$
declare a uuid:=current_setting('ph.a')::uuid;si uuid:=current_setting('ph.site')::uuid;p uuid:=current_setting('ph.post')::uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');k uuid:=gen_random_uuid();i uuid;j uuid;o uuid;c uuid;n uuid;rec jsonb;actor uuid:='00000000-0000-4000-8000-000000002293';
begin
 perform public.upsert_personnel_profile(a,actor,'PH-93','Guard fictitious');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('ph.shift',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);
 actor:='00000000-0000-4000-8000-000000002294';perform public.upsert_personnel_profile(a,actor,'PH-94','Other guard');perform public.set_personnel_post(a,actor,'93000000-0000-4000-8000-000000002294',true);
 perform set_config('ph.other_shift',public.schedule_work_shift(a,actor,'93000000-0000-4000-8000-000000002294',t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);

 actor:='00000000-0000-4000-8000-000000002295';perform public.upsert_personnel_profile(a,actor,'PH-95','Supervisor synthetic');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('ph.relief',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);


 update public.organization_modules set enabled=true where organization_id=a and module_key='parcels';
 i:=public.register_parcel_receiving_point(a,si,p,gen_random_uuid());
 perform set_config('ph.point',i::text,true);
end $$;

select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002293',true);
select public.submit_attendance_operation(current_setting('ph.a')::uuid,current_setting('ph.shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002294',true);
select public.submit_attendance_operation(current_setting('ph.a')::uuid,current_setting('ph.other_shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002295',true);
select public.submit_attendance_operation(current_setting('ph.a')::uuid,current_setting('ph.relief')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002293',true);

do $$ declare a uuid:=current_setting('ph.a')::uuid;s uuid:=current_setting('ph.shift')::uuid;i integer;v uuid;
begin
 for i in 1..52 loop
  v:=public.record_parcel_receipt(a,s,gen_random_uuid(),'box','unknown','AREA-01','carrier_label','DOC-1',true);
  if i<=6 then perform set_config('ph.receipt'||i,v::text,true);end if;
 end loop;
end $$;
reset role;
-- A historical synthetic receipt outside the 7-day window is delivered during this window.
do $$ declare i uuid;t timestamptz:=((statement_timestamp() at time zone 'UTC')::date-10)::timestamp at time zone 'UTC';
begin
 insert into sv_private.parcel_receipts(organization_id,site_id,post_id,receiving_point_id,shift_id,actor_user_id,request_id,parcel_kind,observed_condition,destination_code,document_kind,document_ref,recorded_at)
 values(current_setting('ph.a')::uuid,current_setting('ph.site')::uuid,current_setting('ph.post')::uuid,current_setting('ph.point')::uuid,current_setting('ph.shift')::uuid,'00000000-0000-4000-8000-000000002293',gen_random_uuid(),'envelope','unknown','AREA-OLD','none',null,t) returning id into i;
 perform set_config('ph.old',i::text,true);
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002291',true);
do $$ declare a uuid:=current_setting('ph.a')::uuid;s uuid:=current_setting('ph.site')::uuid;i integer;j uuid;
begin
 for i in 1..4 loop
  perform set_config('ph.pass'||i,public.create_parcel_delivery_authorization(a,s,current_setting('ph.receipt'||i)::uuid,gen_random_uuid(),60)::text,true);
 end loop;
 perform set_config('ph.pass5',public.create_parcel_delivery_authorization(a,s,current_setting('ph.old')::uuid,gen_random_uuid(),60)::text,true);
 j:=public.create_parcel_delivery_authorization(a,s,current_setting('ph.receipt5')::uuid,gen_random_uuid(),60);
 perform public.revoke_parcel_delivery_authorization(a,s,j);
 perform public.create_parcel_delivery_authorization(a,s,current_setting('ph.receipt6')::uuid,gen_random_uuid(),60);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002295',true);
do $$ declare a uuid:=current_setting('ph.a')::uuid;s uuid:=current_setting('ph.relief')::uuid;i integer;
begin
 for i in 1..5 loop perform public.record_parcel_delivery(a,s,gen_random_uuid(),current_setting('ph.pass'||i)::uuid,true);end loop;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002291',true);
do $$ declare a uuid:=current_setting('ph.a')::uuid;s uuid:=current_setting('ph.site')::uuid;j jsonb;m record;oldid uuid:=current_setting('ph.old')::uuid;
begin
 if (select count(*) from public.list_parcel_history(a,s,7))<>51 then raise exception 'Page limit';end if;
 select * into m from public.list_parcel_history(a,s,7) offset 49 limit 1;
 if (select count(*) from public.list_parcel_history(a,s,7,m.event_at,m.receipt_id,m.event_kind))<>7 then raise exception 'Second page';end if;
 if exists(select 1 from (select receipt_id,event_kind from public.list_parcel_history(a,s,7) limit 50) q join public.list_parcel_history(a,s,7,m.event_at,m.receipt_id,m.event_kind) p using(receipt_id,event_kind)) then raise exception 'Duplicate page';end if;
 if not exists(select 1 from public.list_parcel_history(a,s,7) where receipt_id=oldid and event_kind='delivered') or exists(select 1 from public.list_parcel_history(a,s,7) where receipt_id=oldid and event_kind='received') then raise exception 'Independent delivery window';end if;
 if exists(select 1 from public.list_parcel_history(a,s,7) h where (select count(*) from jsonb_object_keys(to_jsonb(h)))<>4 or to_jsonb(h) ?| array['destination_code','document_ref','actor_user_id','authorization_id','shift_id','delivery_id']) then raise exception 'History disclosure';end if;
 begin perform public.list_parcel_history(a,s,7,m.event_at,m.receipt_id,null);raise exception 'Partial cursor';exception when invalid_parameter_value then null;end;
 begin perform public.list_parcel_history(a,s,7,m.event_at,m.receipt_id,'other');raise exception 'Invalid event cursor';exception when invalid_parameter_value then null;end;
 begin perform public.list_parcel_history(a,s,7,'infinity',m.receipt_id,m.event_kind);raise exception 'Infinite cursor';exception when invalid_parameter_value then null;end;
 j:=public.get_parcel_report(a,s,7);
 if j->>'organization_id'<>a::text or j->>'site_id'<>s::text or jsonb_array_length(j->'rows')<>6 then raise exception 'Report scope';end if;
 if not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'key'='received' and x->>'status'='ok' and x->>'count'='52')
 or not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'key'='delivered' and x->>'status'='ok' and x->>'count'='5')
 or not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'key'='authorization_revoked' and x->>'status'='suppressed' and x->'count'='null'::jsonb)
 or not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'key'='authorization_valid' and x->>'status'='suppressed' and x->'count'='null'::jsonb)
 or not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'key'='authorization_expired' and x->>'status'='ok' and x->>'count'='0') then raise exception 'Threshold or group semantics';end if;
 j:=public.get_parcel_report(a,s,30);
 if not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'key'='received' and x->>'count'='53') or not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'key'='delivered' and x->>'count'='5') then raise exception '30-day window';end if;
 begin perform public.get_parcel_report(a,s,8);raise exception 'Invalid window';exception when invalid_parameter_value then null;end;
 begin perform public.export_parcel_report(a,current_setting('ph.bsite')::uuid,7);raise exception 'Cross site export';exception when insufficient_privilege then null;end;
end $$;
reset role;
create function sv_private.ph_test_reject_export() returns trigger language plpgsql set search_path='' as $$
begin
 if new.entity_type='parcel_report' and new.action='export' then raise exception 'Synthetic audit outage' using errcode='P1904';end if;
 return new;
end $$;
create trigger ph_test_reject_export before insert on sv_private.audit_events for each row execute function sv_private.ph_test_reject_export();
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002291',true);
do $$ declare a uuid:=current_setting('ph.a')::uuid;s uuid:=current_setting('ph.site')::uuid;
begin
 begin perform public.export_parcel_report(a,s,7);raise exception 'Export succeeded without audit';exception when sqlstate 'P1904' then null;end;
end $$;
reset role;
drop trigger ph_test_reject_export on sv_private.audit_events;
drop function sv_private.ph_test_reject_export();
do $$ begin
 if exists(select 1 from sv_private.audit_events where organization_id=current_setting('ph.a')::uuid and entity_type='parcel_report') then raise exception 'Preview or failed export audited';end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002291',true);
do $$ declare a uuid:=current_setting('ph.a')::uuid;s uuid:=current_setting('ph.site')::uuid;j jsonb;u uuid;f text;
begin
 j:=public.export_parcel_report(a,s,7);
 if j is distinct from public.get_parcel_report(a,s,7) then raise exception 'Export mismatch';end if;
 foreach u in array array['00000000-0000-4000-8000-000000002293'::uuid,'00000000-0000-4000-8000-000000002295'::uuid,'00000000-0000-4000-8000-000000002292'::uuid,null::uuid] loop
  perform set_config('request.jwt.claim.sub',coalesce(u::text,''),true);
  foreach f in array array['list_parcel_history','get_parcel_report','export_parcel_report'] loop
   begin execute format('select public.%I($1,$2,7)',f) using a,s;raise exception 'Unauthorized report % %',f,u;exception when insufficient_privilege then null;end;
  end loop;
 end loop;
end $$;
reset role;
update public.organization_modules set enabled=false where organization_id=current_setting('ph.a')::uuid and module_key='parcels';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000002291',true);
do $$ declare a uuid:=current_setting('ph.a')::uuid;s uuid:=current_setting('ph.site')::uuid;
begin
 begin perform public.list_parcel_history(a,s,7);raise exception 'Disabled history';exception when insufficient_privilege then null;end;
 begin perform public.export_parcel_report(a,s,7);raise exception 'Disabled export';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('ph.a')::uuid;f text;r text;
begin
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='parcel_report')<>1 then raise exception 'Wrong export count';end if;
 if not exists(select 1 from sv_private.audit_events e where e.organization_id=a and e.actor_user_id='00000000-0000-4000-8000-000000002291' and e.action='export' and e.entity_type='parcel_report' and e.entity_id=current_setting('ph.site') and e.scope='tenant' and e.details->>'days'='7' and e.details->>'site_id'=e.entity_id and e.details->>'format'='vorantheus-parcel-report-v1' and e.details->>'privacy_threshold'='5' and (select count(*) from jsonb_object_keys(e.details))=6) then raise exception 'Audit projection';end if;
 foreach f in array array['list_parcel_history(uuid,uuid,integer,timestamptz,uuid,text)','get_parcel_report(uuid,uuid,integer)','export_parcel_report(uuid,uuid,integer)'] loop
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'public.'||f,'EXECUTE') is distinct from (r='authenticated') then raise exception 'RPC grant % %',f,r;end if;
  end loop;
 end loop;
 foreach r in array array['anon','authenticated','service_role'] loop
  if has_function_privilege(r,'sv_private.require_parcel_history(uuid,uuid,integer)','EXECUTE') or has_function_privilege(r,'sv_private.parcel_report(uuid,uuid,integer)','EXECUTE') then raise exception 'Private helper grant %',r;end if;
 end loop;
end $$;
rollback;
select 'F19.04 UTC event windows, keyset pagination, privacy threshold, audit failure, isolation and grants passed' as result;
