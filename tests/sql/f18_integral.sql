\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000001881','f18-owner@example.test',now()),
('00000000-0000-4000-8000-000000001882','f18-admin@example.test',now()),
('00000000-0000-4000-8000-000000001883','f18-guard@example.test',now()),
('00000000-0000-4000-8000-000000001884','f18-supervisor@example.test',now()),
('00000000-0000-4000-8000-000000001885','f18-foreign@example.test',now());
set local role service_role;
select set_config('f18.org',public.provision_organization('90000000-0000-4000-8000-000000001881','F18 synthetic A','00000000-0000-4000-8000-000000001881')::text,true);
select set_config('f18.foreign',public.provision_organization('90000000-0000-4000-8000-000000001885','F18 synthetic B','00000000-0000-4000-8000-000000001885')::text,true);
reset role;
select set_config('f18.site','92000000-0000-4000-8000-000000001881',true);
select set_config('f18.other','92000000-0000-4000-8000-000000001885',true);
select set_config('f18.post','93000000-0000-4000-8000-000000001881',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('f18.org')::uuid,'00000000-0000-4000-8000-000000001882','admin'),
(current_setting('f18.org')::uuid,'00000000-0000-4000-8000-000000001883','guard'),
(current_setting('f18.org')::uuid,'00000000-0000-4000-8000-000000001884','supervisor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000001881',current_setting('f18.org')::uuid,'Synthetic A'),
('91000000-0000-4000-8000-000000001885',current_setting('f18.foreign')::uuid,'Synthetic B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('f18.site')::uuid,current_setting('f18.org')::uuid,'91000000-0000-4000-8000-000000001881','Synthetic A'),
(current_setting('f18.other')::uuid,current_setting('f18.foreign')::uuid,'91000000-0000-4000-8000-000000001885','Synthetic B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('f18.post')::uuid,current_setting('f18.org')::uuid,current_setting('f18.site')::uuid,'Synthetic post');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('f18.org')::uuid,current_setting('f18.site')::uuid,'00000000-0000-4000-8000-000000001883'),
(current_setting('f18.org')::uuid,current_setting('f18.site')::uuid,'00000000-0000-4000-8000-000000001884');
-- New organization defaults to opt-out.
do $$ begin
 if not exists(select 1 from public.organization_modules where organization_id=current_setting('f18.org')::uuid and module_key='asset_goods' and not enabled) then raise exception 'Missing disabled default';end if;
end $$;
update public.organization_modules set enabled=true where organization_id=current_setting('f18.org')::uuid and module_key='asset_goods';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001881',true);
do $$ declare a uuid:=current_setting('f18.org')::uuid;si uuid:=current_setting('f18.site')::uuid;p uuid:=current_setting('f18.post')::uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');u uuid;
begin
 u:='00000000-0000-4000-8000-000000001883';perform public.upsert_personnel_profile(a,u,'F18-83','Synthetic guard');perform public.set_personnel_post(a,u,p,true);
 perform set_config('f18.shift',public.schedule_work_shift(a,u,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);
 u:='00000000-0000-4000-8000-000000001884';perform public.upsert_personnel_profile(a,u,'F18-84','Synthetic supervisor');perform public.set_personnel_post(a,u,p,true);
 perform set_config('f18.relief',public.schedule_work_shift(a,u,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);
 perform set_config('f18.item',public.register_goods_item(a,si,gen_random_uuid(),'F18-REF','Synthetic reference','asset','piece')::text,true);
 perform set_config('f18.pass',public.create_goods_authorization(a,si,p,gen_random_uuid(),'F18-REF','exit',2,'internal_pass','F18-DOC',60)::text,true);
 perform set_config('f18.pass2',public.create_goods_authorization(a,si,p,gen_random_uuid(),'F18-REF','exit',2,'internal_pass','F18-DOC',60)::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001883',true);
select public.submit_attendance_operation(current_setting('f18.org')::uuid,current_setting('f18.shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001884',true);
select public.submit_attendance_operation(current_setting('f18.org')::uuid,current_setting('f18.relief')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
reset role;
-- Synthetic audit outages: no receipt, consumption or export is committed.
create function sv_private.f18_test_reject_audit() returns trigger language plpgsql set search_path='' as $$
begin
 if (new.entity_type='goods_report' and new.action='export') or (new.entity_type='goods_authorization' and new.action='consume') then raise exception 'Synthetic audit outage' using errcode='P1805';end if;
 return new;
end $$;
create trigger f18_test_reject_audit before insert on sv_private.audit_events for each row execute function sv_private.f18_test_reject_audit();
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001883',true);
do $$ declare a uuid:=current_setting('f18.org')::uuid;s uuid:=current_setting('f18.shift')::uuid;p uuid:=current_setting('f18.pass')::uuid;k uuid:=gen_random_uuid();
begin
 begin perform public.record_authorized_goods_movement(a,s,k,'F18-REF','exit',2,'internal_pass','F18-DOC',true,p);raise exception 'Consumption succeeded without audit';exception when sqlstate 'P1805' then null;end;
 if public.validate_goods_authorization(a,s,p)->>'authorization_id'<>p::text then raise exception 'Pass not restored';end if;
 perform set_config('f18.retry',k::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001881',true);
do $$ declare a uuid:=current_setting('f18.org')::uuid;s uuid:=current_setting('f18.site')::uuid;j jsonb;
begin
 j:=public.get_goods_report(a,s,7);
 if not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'key'='exit_linked' and x->>'status'='ok' and x->'count'='0'::jsonb) then raise exception 'Missing real zero';end if;
 begin perform public.export_goods_report(a,s,7);raise exception 'Export succeeded without audit';exception when sqlstate 'P1805' then null;end;
end $$;
reset role;
drop trigger f18_test_reject_audit on sv_private.audit_events;
drop function sv_private.f18_test_reject_audit();
do $$ declare a uuid:=current_setting('f18.org')::uuid;
begin
 if exists(select 1 from sv_private.goods_movements where organization_id=a) or exists(select 1 from sv_private.goods_authorizations where organization_id=a and consumed_at is not null) or exists(select 1 from sv_private.audit_events where organization_id=a and entity_type in ('goods_movement','goods_report')) then raise exception 'Failed audit left side effects';end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001883',true);
do $$ declare a uuid:=current_setting('f18.org')::uuid;s uuid:=current_setting('f18.shift')::uuid;k uuid:=current_setting('f18.retry')::uuid;p uuid:=current_setting('f18.pass')::uuid;v uuid;i integer;
begin
 v:=public.record_authorized_goods_movement(a,s,k,'F18-REF','exit',2,'internal_pass','F18-DOC',true,p);
 if public.record_authorized_goods_movement(a,s,k,'F18-REF','exit',2,'internal_pass','F18-DOC',true,p) is distinct from v then raise exception 'Retry not idempotent';end if;
 for i in 1..52 loop perform public.record_goods_movement(a,s,gen_random_uuid(),'F18-REF','entry',1,'none',null,true);end loop;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001882',true);
do $$ declare a uuid:=current_setting('f18.org')::uuid;s uuid:=current_setting('f18.site')::uuid;j jsonb;m record;u uuid;f text;
begin
 -- 51 returned, 50 displayed; second page contains remaining three, no overlap.
 if (select count(*) from public.list_goods_history(a,s,7))<>51 then raise exception 'Bounded page';end if;
 select * into m from public.list_goods_history(a,s,7) offset 49 limit 1;
 if (select count(*) from public.list_goods_history(a,s,7,m.recorded_at,m.movement_id))<>3 then raise exception 'Second page';end if;
 if exists(select 1 from (select movement_id from public.list_goods_history(a,s,7) limit 50) q join public.list_goods_history(a,s,7,m.recorded_at,m.movement_id) b using(movement_id)) then raise exception 'Duplicate cursor row';end if;
 begin perform public.list_goods_history(a,s,7,m.recorded_at,null);raise exception 'Partial cursor';exception when invalid_parameter_value then null;end;
 begin perform public.list_goods_history(a,s,7,'infinity',m.movement_id);raise exception 'Unbounded cursor';exception when invalid_parameter_value then null;end;
 j:=public.get_goods_report(a,s,30);
 if j->>'organization_id'<>a::text or j->>'site_id'<>s::text or j is distinct from public.export_goods_report(a,s,30) then raise exception 'Report scope mismatch';end if;
 if not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'key'='entry_unlinked' and x->>'status'='ok' and x->>'count'='52') or
 not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'key'='exit_linked' and x->>'status'='suppressed' and x->'count'='null'::jsonb) then raise exception 'Threshold incorrect';end if;
 begin perform public.get_goods_report(a,current_setting('f18.other')::uuid,7);raise exception 'Cross site report';exception when insufficient_privilege then null;end;
 foreach u in array array['00000000-0000-4000-8000-000000001883'::uuid,'00000000-0000-4000-8000-000000001884'::uuid,'00000000-0000-4000-8000-000000001885'::uuid,'00000000-0000-4000-8000-000000000000'::uuid,null::uuid] loop
  perform set_config('request.jwt.claim.sub',coalesce(u::text,''),true);
  foreach f in array array['list_goods_history','get_goods_report','export_goods_report'] loop
   begin execute format('select public.%I($1,$2,7)',f) using a,s;raise exception 'Unauthorized report RPC % %',f,u;exception when insufficient_privilege then null;end;
  end loop;
 end loop;
end $$;
reset role;
update public.organization_members set status='suspended' where organization_id=current_setting('f18.org')::uuid and user_id='00000000-0000-4000-8000-000000001882';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001882',true);
do $$ declare a uuid:=current_setting('f18.org')::uuid;s uuid:=current_setting('f18.site')::uuid;
begin
 begin perform public.list_goods_history(a,s,7);raise exception 'Suspended history';exception when insufficient_privilege then null;end;
 begin perform public.export_goods_report(a,s,7);raise exception 'Suspended export';exception when insufficient_privilege then null;end;
end $$;
reset role;
update public.organization_modules set enabled=false where organization_id=current_setting('f18.org')::uuid and module_key='asset_goods';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001881',true);
do $$ declare a uuid:=current_setting('f18.org')::uuid;s uuid:=current_setting('f18.site')::uuid;
begin
 begin perform public.get_goods_report(a,s,7);raise exception 'Disabled report';exception when insufficient_privilege then null;end;
 begin perform public.export_goods_report(a,s,7);raise exception 'Disabled export';exception when insufficient_privilege then null;end;
end $$;
reset role;
set constraints all immediate;
do $$ declare a uuid:=current_setting('f18.org')::uuid;
begin
 if (select count(*) from sv_private.goods_movements where organization_id=a)<>53 or (select count(*) from sv_private.goods_authorizations where organization_id=a and consumed_at is not null)<>1 then raise exception 'Unexpected movement count';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='goods_report')<>1 then raise exception 'Wrong export count';end if;
 if not exists(select 1 from sv_private.audit_events e where e.organization_id=a and e.actor_user_id='00000000-0000-4000-8000-000000001882' and e.action='export' and e.entity_type='goods_report' and e.entity_id=current_setting('f18.site') and e.scope='tenant' and e.details->>'days'='30' and e.details->>'site_id'=e.entity_id and e.details->>'format'='vorantheus-goods-report-v1' and e.details->>'privacy_threshold'='5' and (select count(*) from jsonb_object_keys(e.details))=6) then raise exception 'Wrong audit attribution or projection';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='goods_movement')<>53 or (select count(*) from sv_private.audit_events where organization_id=a and entity_type='goods_authorization' and action='consume')<>1 then raise exception 'Wrong movement audit count';end if;
end $$;
rollback;
select 'F18.05 audit outages, replay, pagination, threshold, revocation and exact audit passed' as result;
