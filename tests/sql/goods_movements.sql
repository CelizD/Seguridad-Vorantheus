\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000891','gm-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000892','gm-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000893','gm-guard@example.test',now()),
('00000000-0000-4000-8000-000000000894','gm-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000895','gm-supervisor@example.test',now());
set local role service_role;
select set_config('gm.a',public.provision_organization('90000000-0000-4000-8000-000000000891','Patrol A','00000000-0000-4000-8000-000000000891')::text,true);
select set_config('gm.b',public.provision_organization('90000000-0000-4000-8000-000000000892','Patrol B','00000000-0000-4000-8000-000000000892')::text,true);
reset role;
select set_config('gm.site','92000000-0000-4000-8000-000000000891',true);
select set_config('gm.other_site','92000000-0000-4000-8000-000000000892',true);
select set_config('gm.bsite','92000000-0000-4000-8000-000000000893',true);
select set_config('gm.post','93000000-0000-4000-8000-000000000891',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('gm.a')::uuid,'00000000-0000-4000-8000-000000000893','guard'),
(current_setting('gm.a')::uuid,'00000000-0000-4000-8000-000000000894','guard'),
(current_setting('gm.a')::uuid,'00000000-0000-4000-8000-000000000895','supervisor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000891',current_setting('gm.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000892',current_setting('gm.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('gm.site')::uuid,current_setting('gm.a')::uuid,'91000000-0000-4000-8000-000000000891','Site A1'),
(current_setting('gm.other_site')::uuid,current_setting('gm.a')::uuid,'91000000-0000-4000-8000-000000000891','Site A2'),
(current_setting('gm.bsite')::uuid,current_setting('gm.b')::uuid,'91000000-0000-4000-8000-000000000892','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('gm.post')::uuid,current_setting('gm.a')::uuid,current_setting('gm.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000000892',current_setting('gm.a')::uuid,current_setting('gm.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000000893',current_setting('gm.b')::uuid,current_setting('gm.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('gm.a')::uuid,current_setting('gm.site')::uuid,'00000000-0000-4000-8000-000000000895'),
(current_setting('gm.a')::uuid,current_setting('gm.site')::uuid,'00000000-0000-4000-8000-000000000893'),
(current_setting('gm.a')::uuid,current_setting('gm.site')::uuid,'00000000-0000-4000-8000-000000000894');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000891',true);
reset role;
insert into public.posts(id,organization_id,site_id,name) values('93000000-0000-4000-8000-000000000894',current_setting('gm.a')::uuid,current_setting('gm.site')::uuid,'Other entrance');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000891',true);
do $$
declare a uuid:=current_setting('gm.a')::uuid;si uuid:=current_setting('gm.site')::uuid;p uuid:=current_setting('gm.post')::uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');k uuid:=gen_random_uuid();i uuid;j uuid;o uuid;c uuid;n uuid;rec jsonb;actor uuid:='00000000-0000-4000-8000-000000000893';
begin
 perform public.upsert_personnel_profile(a,actor,'GM-93','Guard fictitious');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('gm.shift',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);
 actor:='00000000-0000-4000-8000-000000000894';perform public.upsert_personnel_profile(a,actor,'GM-94','Other guard');perform public.set_personnel_post(a,actor,'93000000-0000-4000-8000-000000000894',true);
 perform set_config('gm.other_shift',public.schedule_work_shift(a,actor,'93000000-0000-4000-8000-000000000894',t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);

 actor:='00000000-0000-4000-8000-000000000895';perform public.upsert_personnel_profile(a,actor,'GM-95','Supervisor synthetic');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('gm.relief',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);

 update public.organization_modules set enabled=true where organization_id=a and module_key='asset_goods';
 i:=public.register_goods_item(a,si,gen_random_uuid(),'REF-01','Herramienta','asset','piece');
 j:=public.register_goods_item(a,si,gen_random_uuid(),'REF-02','Material','merchandise','box');
 o:=public.register_goods_item(a,current_setting('gm.other_site')::uuid,gen_random_uuid(),'OTHER','Other site','asset','piece');
 c:=public.register_goods_item(a,si,gen_random_uuid(),'RETIRED','Retired','asset','piece');perform public.retire_goods_item(a,si,c);
 perform set_config('gm.item',i::text,true);perform set_config('gm.goods',j::text,true);
 update public.organization_modules set enabled=false where organization_id=a and module_key='asset_goods';
end $$;

select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000893',true);
do $$ declare a uuid:=current_setting('gm.a')::uuid;s uuid:=current_setting('gm.shift')::uuid;
begin
 begin perform public.record_goods_movement(a,s,gen_random_uuid(),'REF-01','entry',1,'none',null,true);raise exception 'Disabled record';exception when insufficient_privilege then null;end;
 begin perform public.list_shift_goods_movements(a,s);raise exception 'Disabled list';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000891',true);
update public.organization_modules set enabled=true where organization_id=current_setting('gm.a')::uuid and module_key='asset_goods';
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000893',true);
do $$ declare a uuid:=current_setting('gm.a')::uuid;s uuid:=current_setting('gm.shift')::uuid;
begin
 begin perform public.record_goods_movement(a,s,gen_random_uuid(),'REF-01','entry',1,'none',null,true);raise exception 'Unconfirmed shift';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.list_shift_goods_movements(a,s);raise exception 'Unconfirmed history';exception when insufficient_privilege then null;end;
end $$;
select public.submit_attendance_operation(current_setting('gm.a')::uuid,current_setting('gm.shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000894',true);
select public.submit_attendance_operation(current_setting('gm.a')::uuid,current_setting('gm.other_shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000895',true);
select public.submit_attendance_operation(current_setting('gm.a')::uuid,current_setting('gm.relief')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000893',true);
do $$ declare a uuid:=current_setting('gm.a')::uuid;s uuid:=current_setting('gm.shift')::uuid;k uuid:=gen_random_uuid();i uuid;j uuid;
begin
 begin perform public.record_goods_movement(a,s,k,'REF-01','entry',1,'none',null,false);raise exception 'Missing confirmation';exception when invalid_parameter_value then null;end;
 begin perform public.record_goods_movement(a,s,k,'REF-01','entry',0,'none',null,true);raise exception 'Zero quantity';exception when invalid_parameter_value then null;end;
 begin perform public.record_goods_movement(a,s,k,'REF-01','entry',100001,'none',null,true);raise exception 'Oversize quantity';exception when invalid_parameter_value then null;end;
 begin perform public.record_goods_movement(a,s,k,'REF-01','entry',1,'none','DOC-1',true);raise exception 'Unexpected ref';exception when invalid_parameter_value then null;end;
 begin perform public.record_goods_movement(a,s,k,'REF-01','entry',1,'delivery_note',null,true);raise exception 'Missing ref';exception when invalid_parameter_value then null;end;
 begin perform public.record_goods_movement(a,s,k,'REF-01','entry',1,'delivery_note','<bad>',true);raise exception 'Invalid ref';exception when invalid_parameter_value then null;end;
 begin perform public.record_goods_movement(a,s,k,'REF-01','other',1,'none',null,true);raise exception 'Invalid direction';exception when invalid_parameter_value then null;end;
 begin perform public.record_goods_movement(a,s,k,'RETIRED','entry',1,'none',null,true);raise exception 'Retired item';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.record_goods_movement(a,s,k,'OTHER','entry',1,'none',null,true);raise exception 'Cross site item';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.record_goods_movement(a,current_setting('gm.other_shift')::uuid,k,'REF-01','entry',1,'none',null,true);raise exception 'Forged shift';exception when insufficient_privilege then null;end;
 begin perform public.list_shift_goods_movements(current_setting('gm.b')::uuid,s);raise exception 'Foreign tenant list';exception when insufficient_privilege then null;end;
 begin perform public.record_goods_movement(current_setting('gm.b')::uuid,s,k,'REF-01','entry',1,'none',null,true);raise exception 'Foreign tenant write';exception when insufficient_privilege then null;end;
 begin perform public.record_goods_movement(a,s,gen_random_uuid(),'REF-02','entry',1,'none',null,true);raise exception 'Rollback observation' using errcode='P1802';exception when sqlstate 'P1802' then null;end;
 i:=public.record_goods_movement(a,s,k,' ref-01 ','exit',2,'internal_pass',' ref-123 ',true);
 if i is null or public.record_goods_movement(a,s,k,'REF-01','exit',2,'internal_pass','REF-123',true) is distinct from i then raise exception 'Idempotency';end if;
 begin perform public.record_goods_movement(a,s,k,'REF-01','entry',2,'internal_pass','REF-123',true);raise exception 'Changed direction replay';exception when unique_violation then null;end;
 begin perform public.record_goods_movement(a,s,k,'REF-01','exit',3,'internal_pass','REF-123',true);raise exception 'Changed quantity replay';exception when unique_violation then null;end;
 begin perform public.record_goods_movement(a,s,k,'REF-01','exit',2,'internal_pass','REF-124',true);raise exception 'Changed document replay';exception when unique_violation then null;end;
 j:=public.record_goods_movement(a,s,gen_random_uuid(),'REF-02','entry',10,'none',null,true);
 if (select count(*) from public.list_shift_goods_movements(a,s))<>2 or not exists(select 1 from public.list_shift_goods_movements(a,s) where movement_id=i and direction='exit' and quantity=2 and document_kind='internal_pass' and document_ref='REF-123' and unit='piece')
 or not exists(select 1 from public.list_shift_goods_movements(a,s) where movement_id=j and direction='entry' and quantity=10 and document_ref is null and unit='box') then raise exception 'Projection or receipt';end if;
 if exists(select 1 from public.list_shift_goods_movements(a,s) x where (select count(*) from jsonb_object_keys(to_jsonb(x)))<>10 or to_jsonb(x) ?| array['organization_id','site_id','post_id','actor_user_id','shift_id','request_id','authorization','stock']) then raise exception 'Private projection';end if;
 perform set_config('gm.move',i::text,true);perform set_config('gm.req',k::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000894',true);
do $$ declare a uuid:=current_setting('gm.a')::uuid;s uuid:=current_setting('gm.other_shift')::uuid;
begin
 if exists(select 1 from public.list_shift_goods_movements(a,s)) then raise exception 'Other post history leak';end if;
 begin perform public.list_shift_goods_movements(a,current_setting('gm.shift')::uuid);raise exception 'Other shift history';exception when insufficient_privilege then null;end;
 perform public.record_goods_movement(a,s,gen_random_uuid(),'REF-01','entry',1,'delivery_note','DOC-2',true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000895',true);
do $$ declare a uuid:=current_setting('gm.a')::uuid;s uuid:=current_setting('gm.relief')::uuid;
begin
 if exists(select 1 from public.list_shift_goods_movements(a,s)) then raise exception 'Same post history leak';end if;
 perform public.record_goods_movement(a,s,gen_random_uuid(),'REF-02','exit',5,'dispatch_note','DOC-3',true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000891',true);
do $$ declare a uuid:=current_setting('gm.a')::uuid;si uuid:=current_setting('gm.site')::uuid;s uuid:=current_setting('gm.shift')::uuid;
begin
 begin perform public.record_goods_movement(a,s,gen_random_uuid(),'REF-01','entry',1,'none',null,true);raise exception 'Manager impersonation';exception when insufficient_privilege then null;end;
 perform public.retire_goods_item(a,si,current_setting('gm.item')::uuid);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000893',true);
do $$ declare a uuid:=current_setting('gm.a')::uuid;s uuid:=current_setting('gm.shift')::uuid;
begin
 if public.record_goods_movement(a,s,current_setting('gm.req')::uuid,'REF-01','exit',2,'internal_pass','REF-123',true) is distinct from current_setting('gm.move')::uuid then raise exception 'Lost replay after retirement';end if;
 begin perform public.record_goods_movement(a,s,gen_random_uuid(),'REF-01','entry',1,'none',null,true);raise exception 'Retired new observation';exception when object_not_in_prerequisite_state then null;end;
 for n in 1..20 loop perform public.record_goods_movement(a,s,gen_random_uuid(),'REF-02','entry',1,'none',null,true);end loop;
 if (select count(*) from public.list_shift_goods_movements(a,s))<>20 then raise exception 'Unbounded history';end if;
end $$;
select public.submit_attendance_operation(current_setting('gm.a')::uuid,current_setting('gm.shift')::uuid,'out',gen_random_uuid(),clock_timestamp(),true);
do $$ declare a uuid:=current_setting('gm.a')::uuid;s uuid:=current_setting('gm.shift')::uuid;
begin
 begin perform public.record_goods_movement(a,s,gen_random_uuid(),'REF-02','entry',1,'none',null,true);raise exception 'Closed shift record';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.list_shift_goods_movements(a,s);raise exception 'Closed shift history';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('gm.a')::uuid;i uuid:=current_setting('gm.move')::uuid;f text;r text;priv text;
begin
 if (select count(*) from sv_private.goods_movements where organization_id=a)<>24 or (select count(*) from sv_private.audit_events where organization_id=a and entity_type='goods_movement')<>24 then raise exception 'Wrong movement or audit count';end if;
 if not exists(select 1 from sv_private.audit_events where entity_id=i::text and entity_type='goods_movement' and actor_user_id='00000000-0000-4000-8000-000000000893' and details->>'direction'='exit' and details->>'document_kind'='internal_pass') or exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='goods_movement' and (details - array['site_id','post_id','shift_id','item_id','direction','document_kind'])<>'{}'::jsonb) then raise exception 'Audit attribution or disclosure';end if;
 begin update sv_private.goods_movements set quantity=3 where id=i;raise exception 'Mutable movement';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.goods_movements where id=i;raise exception 'Deleted movement';exception when object_not_in_prerequisite_state then null;end;
 if not (select relrowsecurity from pg_class where oid='sv_private.goods_movements'::regclass) then raise exception 'Missing RLS';end if;
 foreach f in array array['record_goods_movement(uuid,uuid,uuid,text,text,integer,text,text,boolean)','list_shift_goods_movements(uuid,uuid)'] loop
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'public.'||f,'EXECUTE') is distinct from (r='authenticated') then raise exception 'RPC grant %',f;end if;
  end loop;
 end loop;
 foreach r in array array['anon','authenticated','service_role'] loop
  foreach priv in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
   if has_table_privilege(r,'sv_private.goods_movements',priv) then raise exception 'Direct table grant';end if;
  end loop;
  if has_any_column_privilege(r,'sv_private.goods_movements','SELECT,INSERT,UPDATE,REFERENCES') then raise exception 'Direct column grant';end if;
  foreach f in array array['guard_goods_movement()','lock_goods_operator_shift(uuid,uuid)'] loop
   if has_function_privilege(r,'sv_private.'||f,'EXECUTE') then raise exception 'Private helper grant';end if;
  end loop;
 end loop;
 if exists(select 1 from sv_private.vehicle_movements where organization_id=a) or exists(select 1 from sv_private.equipment_assets where organization_id=a) then raise exception 'Unexpected operational effects';end if;
end $$;
rollback;
select 'F18.02 confirmed shift, immutable independent movements, quantities, documentation, replay, audit and isolation passed' as result;
