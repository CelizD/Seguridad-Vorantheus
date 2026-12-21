\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000000891','ga-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000000892','ga-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000000893','ga-guard@example.test',now()),
('00000000-0000-4000-8000-000000000894','ga-second-guard@example.test',now()),
('00000000-0000-4000-8000-000000000895','ga-supervisor@example.test',now());
set local role service_role;
select set_config('ga.a',public.provision_organization('90000000-0000-4000-8000-000000000891','Patrol A','00000000-0000-4000-8000-000000000891')::text,true);
select set_config('ga.b',public.provision_organization('90000000-0000-4000-8000-000000000892','Patrol B','00000000-0000-4000-8000-000000000892')::text,true);
reset role;
select set_config('ga.site','92000000-0000-4000-8000-000000000891',true);
select set_config('ga.other_site','92000000-0000-4000-8000-000000000892',true);
select set_config('ga.bsite','92000000-0000-4000-8000-000000000893',true);
select set_config('ga.post','93000000-0000-4000-8000-000000000891',true);
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('ga.a')::uuid,'00000000-0000-4000-8000-000000000893','guard'),
(current_setting('ga.a')::uuid,'00000000-0000-4000-8000-000000000894','guard'),
(current_setting('ga.a')::uuid,'00000000-0000-4000-8000-000000000895','supervisor');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000891',current_setting('ga.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000892',current_setting('ga.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
(current_setting('ga.site')::uuid,current_setting('ga.a')::uuid,'91000000-0000-4000-8000-000000000891','Site A1'),
(current_setting('ga.other_site')::uuid,current_setting('ga.a')::uuid,'91000000-0000-4000-8000-000000000891','Site A2'),
(current_setting('ga.bsite')::uuid,current_setting('ga.b')::uuid,'91000000-0000-4000-8000-000000000892','Site B');
insert into public.posts(id,organization_id,site_id,name) values
(current_setting('ga.post')::uuid,current_setting('ga.a')::uuid,current_setting('ga.site')::uuid,'Post A1'),
('93000000-0000-4000-8000-000000000892',current_setting('ga.a')::uuid,current_setting('ga.other_site')::uuid,'Post A2'),
('93000000-0000-4000-8000-000000000893',current_setting('ga.b')::uuid,current_setting('ga.bsite')::uuid,'Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('ga.a')::uuid,current_setting('ga.site')::uuid,'00000000-0000-4000-8000-000000000895'),
(current_setting('ga.a')::uuid,current_setting('ga.site')::uuid,'00000000-0000-4000-8000-000000000893'),
(current_setting('ga.a')::uuid,current_setting('ga.site')::uuid,'00000000-0000-4000-8000-000000000894');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000891',true);
reset role;
insert into public.posts(id,organization_id,site_id,name) values('93000000-0000-4000-8000-000000000894',current_setting('ga.a')::uuid,current_setting('ga.site')::uuid,'Other entrance');
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000891',true);
do $$
declare a uuid:=current_setting('ga.a')::uuid;si uuid:=current_setting('ga.site')::uuid;p uuid:=current_setting('ga.post')::uuid;t timestamp:=date_trunc('minute',clock_timestamp() at time zone 'UTC');k uuid:=gen_random_uuid();i uuid;j uuid;o uuid;c uuid;n uuid;rec jsonb;actor uuid:='00000000-0000-4000-8000-000000000893';
begin
 perform public.upsert_personnel_profile(a,actor,'GA-93','Guard fictitious');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('ga.shift',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);
 actor:='00000000-0000-4000-8000-000000000894';perform public.upsert_personnel_profile(a,actor,'GA-94','Other guard');perform public.set_personnel_post(a,actor,'93000000-0000-4000-8000-000000000894',true);
 perform set_config('ga.other_shift',public.schedule_work_shift(a,actor,'93000000-0000-4000-8000-000000000894',t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);

 actor:='00000000-0000-4000-8000-000000000895';perform public.upsert_personnel_profile(a,actor,'GA-95','Supervisor synthetic');perform public.set_personnel_post(a,actor,p,true);
 perform set_config('ga.relief',public.schedule_work_shift(a,actor,p,t-interval '30 minutes',t+interval '3 hours','UTC',5)::text,true);

 update public.organization_modules set enabled=true where organization_id=a and module_key='asset_goods';
 i:=public.register_goods_item(a,si,gen_random_uuid(),'REF-01','Herramienta','asset','piece');
 j:=public.register_goods_item(a,si,gen_random_uuid(),'REF-02','Material','merchandise','box');
 o:=public.register_goods_item(a,current_setting('ga.other_site')::uuid,gen_random_uuid(),'OTHER','Other site','asset','piece');
 c:=public.register_goods_item(a,si,gen_random_uuid(),'RETIRED','Retired','asset','piece');perform public.retire_goods_item(a,si,c);
 perform set_config('ga.item',i::text,true);perform set_config('ga.goods',j::text,true);
end $$;
do $$ declare a uuid:=current_setting('ga.a')::uuid;si uuid:=current_setting('ga.site')::uuid;p uuid:=current_setting('ga.post')::uuid;k uuid:=gen_random_uuid();x uuid;y uuid;z uuid;w uuid;i uuid;
begin
 x:=public.create_goods_authorization(a,si,p,k,' ref-01 ','exit',2,'internal_pass',' doc-1 ',60);
 if public.create_goods_authorization(a,si,p,k,'REF-01','exit',2,'internal_pass','DOC-1',60) is distinct from x then raise exception 'Create replay';end if;
 begin perform public.create_goods_authorization(a,si,p,k,'REF-01','exit',3,'internal_pass','DOC-1',60);raise exception 'Changed create replay';exception when unique_violation then null;end;
 begin perform public.create_goods_authorization(a,si,p,gen_random_uuid(),'REF-01','exit',2,'none',null,60);raise exception 'Pass without document';exception when invalid_parameter_value then null;end;
 begin perform public.create_goods_authorization(a,si,p,gen_random_uuid(),'REF-01','exit',2,'internal_pass','DOC-1',481);raise exception 'Unbounded pass';exception when invalid_parameter_value then null;end;
 begin perform public.create_goods_authorization(a,si,'93000000-0000-4000-8000-000000000892',gen_random_uuid(),'REF-01','exit',2,'internal_pass','DOC-1',60);raise exception 'Wrong site post';exception when insufficient_privilege then null;end;
 begin perform public.create_goods_authorization(a,si,p,gen_random_uuid(),'OTHER','exit',2,'internal_pass','DOC-1',60);raise exception 'Foreign site item';exception when object_not_in_prerequisite_state then null;end;
 y:=public.create_goods_authorization(a,si,p,gen_random_uuid(),'REF-01','entry',1,'delivery_note','DOC-2',60);
 perform public.revoke_goods_authorization(a,si,y);perform public.revoke_goods_authorization(a,si,y);
 z:=public.create_goods_authorization(a,si,p,gen_random_uuid(),'REF-02','entry',4,'delivery_note','DOC-3',60);
 i:=public.register_goods_item(a,si,gen_random_uuid(),'RET-LATER','Retire later','asset','piece');
 w:=public.create_goods_authorization(a,si,p,gen_random_uuid(),'RET-LATER','entry',1,'internal_pass','DOC-4',60);
 perform public.retire_goods_item(a,si,i);
 if (select count(*) from public.list_goods_authorizations(a,si))<>4 or not exists(select 1 from public.list_goods_authorizations(a,si) where authorization_id=y and state='revoked') or not exists(select 1 from public.list_goods_authorizations(a,si) where authorization_id=w and state='unavailable') then raise exception 'Manager projection';end if;
 perform set_config('ga.pass',x::text,true);perform set_config('ga.revoked',y::text,true);perform set_config('ga.rollback',z::text,true);perform set_config('ga.retired',w::text,true);
 update public.organization_modules set enabled=false where organization_id=a and module_key='asset_goods';
 begin perform public.list_goods_authorizations(a,si);raise exception 'Disabled management';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key='asset_goods';
end $$;
reset role;
-- Synthetic expired fixture inserted only by the database test role, with coherent historical timestamps.
do $$ declare t timestamptz:=clock_timestamp()-interval '30 minutes';i uuid;
begin
 insert into sv_private.goods_authorizations(organization_id,site_id,post_id,item_id,direction,quantity,document_kind,document_ref,valid_minutes,created_at,expires_at,created_by,request_id)
 values(current_setting('ga.a')::uuid,current_setting('ga.site')::uuid,current_setting('ga.post')::uuid,current_setting('ga.item')::uuid,'entry',1,'internal_pass','OLD-1',15,t,t+interval '15 minutes','00000000-0000-4000-8000-000000000891',gen_random_uuid()) returning id into i;
 perform set_config('ga.expired',i::text,true);
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000893',true);
do $$ declare a uuid:=current_setting('ga.a')::uuid;s uuid:=current_setting('ga.shift')::uuid;si uuid:=current_setting('ga.site')::uuid;p uuid:=current_setting('ga.post')::uuid;
begin
 begin perform public.validate_goods_authorization(a,s,current_setting('ga.pass')::uuid);raise exception 'No confirmed shift';exception when insufficient_privilege then null;end;
 begin perform public.create_goods_authorization(a,si,p,gen_random_uuid(),'REF-01','exit',2,'internal_pass','DOC-1',60);raise exception 'Operator issued pass';exception when insufficient_privilege then null;end;
 begin perform public.revoke_goods_authorization(a,si,current_setting('ga.pass')::uuid);raise exception 'Operator revoked pass';exception when insufficient_privilege then null;end;
 begin perform public.list_goods_authorizations(a,si);raise exception 'Operator list';exception when insufficient_privilege then null;end;
end $$;
select public.submit_attendance_operation(current_setting('ga.a')::uuid,current_setting('ga.shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000894',true);
select public.submit_attendance_operation(current_setting('ga.a')::uuid,current_setting('ga.other_shift')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
do $$ declare a uuid:=current_setting('ga.a')::uuid;s uuid:=current_setting('ga.other_shift')::uuid;p uuid:=current_setting('ga.pass')::uuid;
begin
 begin perform public.validate_goods_authorization(a,s,p);raise exception 'Cross-post preview';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.record_authorized_goods_movement(a,s,gen_random_uuid(),'REF-01','exit',2,'internal_pass','DOC-1',true,p);raise exception 'Cross-post use';exception when object_not_in_prerequisite_state then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000895',true);
select public.submit_attendance_operation(current_setting('ga.a')::uuid,current_setting('ga.relief')::uuid,'in',gen_random_uuid(),clock_timestamp(),true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000893',true);
do $$ declare a uuid:=current_setting('ga.a')::uuid;s uuid:=current_setting('ga.shift')::uuid;p uuid:=current_setting('ga.pass')::uuid;k uuid:=gen_random_uuid();oldreq uuid:=gen_random_uuid();i uuid;j uuid;x jsonb;r text;
begin
 x:=public.validate_goods_authorization(a,s,p);
 if x->>'authorization_id'<>p::text or x->>'item_code'<>'REF-01' or x->>'direction'<>'exit' or x->>'quantity'<>'2' or x->>'document_ref'<>'DOC-1' or (select count(*) from jsonb_object_keys(x))<>10 or x ?| array['created_by','request_id','organization_id','post_id','site_id'] then raise exception 'Preview projection';end if;
 foreach r in array array['ga.revoked','ga.expired','ga.retired'] loop
  begin perform public.validate_goods_authorization(a,s,current_setting(r)::uuid);raise exception 'Unavailable pass %',r;exception when object_not_in_prerequisite_state then null;end;
 end loop;
 begin perform public.validate_goods_authorization(current_setting('ga.b')::uuid,s,p);raise exception 'Cross tenant preview';exception when insufficient_privilege then null;end;
 begin perform public.record_authorized_goods_movement(a,s,k,'REF-01','entry',2,'internal_pass','DOC-1',true,p);raise exception 'Direction mismatch';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.record_authorized_goods_movement(a,s,k,'REF-01','exit',3,'internal_pass','DOC-1',true,p);raise exception 'Quantity mismatch';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.record_authorized_goods_movement(a,s,k,'REF-01','exit',2,'internal_pass','DOC-2',true,p);raise exception 'Document mismatch';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.record_authorized_goods_movement(a,s,k,'REF-02','exit',2,'internal_pass','DOC-1',true,p);raise exception 'Item mismatch';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.record_authorized_goods_movement(a,s,k,'REF-01','exit',2,'internal_pass','DOC-1',false,p);raise exception 'No physical confirmation';exception when invalid_parameter_value then null;end;
 begin perform public.record_authorized_goods_movement(a,s,k,'REF-01','entry',1,'delivery_note','DOC-2',true,current_setting('ga.revoked')::uuid);raise exception 'Revoked use';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.record_authorized_goods_movement(a,s,k,'REF-01','entry',1,'internal_pass','OLD-1',true,current_setting('ga.expired')::uuid);raise exception 'Expired use';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.record_authorized_goods_movement(a,s,k,'RET-LATER','entry',1,'internal_pass','DOC-4',true,current_setting('ga.retired')::uuid);raise exception 'Retired use';exception when object_not_in_prerequisite_state then null;end;
 i:=public.record_goods_movement(a,s,oldreq,'REF-01','exit',2,'internal_pass','DOC-1',true);
 begin perform public.record_authorized_goods_movement(a,s,oldreq,'REF-01','exit',2,'internal_pass','DOC-1',true,p);raise exception 'Retroactive link';exception when unique_violation then null;end;
 j:=public.record_authorized_goods_movement(a,s,k,'REF-01','exit',2,'internal_pass','DOC-1',true,p);
 if j=i or public.record_authorized_goods_movement(a,s,k,'REF-01','exit',2,'internal_pass','DOC-1',true,p) is distinct from j then raise exception 'Authorized replay';end if;
 begin perform public.record_goods_movement(a,s,k,'REF-01','exit',2,'internal_pass','DOC-1',true);raise exception 'Replay stripped link';exception when unique_violation then null;end;
 begin perform public.record_authorized_goods_movement(a,s,gen_random_uuid(),'REF-01','exit',2,'internal_pass','DOC-1',true,p);raise exception 'Double consume';exception when object_not_in_prerequisite_state then null;end;
 begin perform public.validate_goods_authorization(a,s,p);raise exception 'Consumed preview';exception when object_not_in_prerequisite_state then null;end;
 if not exists(select 1 from public.list_shift_goods_movement_access(a,s) where movement_id=i and authorization_id is null) or not exists(select 1 from public.list_shift_goods_movement_access(a,s) where movement_id=j and authorization_id=p) then raise exception 'Link projection';end if;
 begin perform public.record_authorized_goods_movement(a,s,gen_random_uuid(),'REF-02','entry',4,'delivery_note','DOC-3',true,current_setting('ga.rollback')::uuid);raise exception 'Rollback' using errcode='P1803';exception when sqlstate 'P1803' then null;end;
 if public.validate_goods_authorization(a,s,current_setting('ga.rollback')::uuid)->>'document_ref'<>'DOC-3' then raise exception 'Rollback lost pass';end if;
 perform set_config('ga.receipt',j::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000895',true);
do $$ declare a uuid:=current_setting('ga.a')::uuid;s uuid:=current_setting('ga.relief')::uuid;
begin
 begin perform public.record_authorized_goods_movement(a,s,gen_random_uuid(),'REF-01','exit',2,'internal_pass','DOC-1',true,current_setting('ga.pass')::uuid);raise exception 'Another actor reused pass';exception when object_not_in_prerequisite_state then null;end;
 perform public.record_authorized_goods_movement(a,s,gen_random_uuid(),'REF-02','entry',4,'delivery_note','DOC-3',true,current_setting('ga.rollback')::uuid);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000891',true);
do $$ declare a uuid:=current_setting('ga.a')::uuid;si uuid:=current_setting('ga.site')::uuid;
begin
 begin perform public.revoke_goods_authorization(a,si,current_setting('ga.pass')::uuid);raise exception 'Consumed revoked';exception when object_not_in_prerequisite_state then null;end;
 if not exists(select 1 from public.list_goods_authorizations(a,si) where authorization_id=current_setting('ga.pass')::uuid and state='consumed' and movement_id=current_setting('ga.receipt')::uuid) then raise exception 'Consumed management missing';end if;
end $$;
-- F18.04: manager-only minimized history, report and transactional export.
do $$ declare a uuid:=current_setting('ga.a')::uuid;si uuid:=current_setting('ga.site')::uuid;x jsonb;y jsonb;m record;
begin
 if (select count(*) from public.list_goods_history(a,si,7))<>3 then raise exception 'History count';end if;
 select * into m from public.list_goods_history(a,si,7) limit 1;
 if (select count(*) from public.list_goods_history(a,si,7,m.recorded_at,m.movement_id))<>2 then raise exception 'History cursor';end if;
 if exists(select 1 from public.list_goods_history(a,si,7) h where to_jsonb(h) ?| array['document_ref','actor_user_id','request_id','authorization_id','shift_id']) then raise exception 'History leaked';end if;
 x:=public.get_goods_report(a,si,7);y:=public.export_goods_report(a,si,7);
 if x is distinct from y or jsonb_array_length(x->'rows')<>9 or exists(select 1 from jsonb_array_elements(x->'rows') r where (r->>'count')::int between 1 and 4)
 or not exists(select 1 from jsonb_array_elements(x->'rows') r where r->>'key'='exit_linked' and r->>'status'='suppressed' and r->'count'='null'::jsonb) then raise exception 'Report privacy';end if;
 begin perform public.get_goods_report(a,si,8);raise exception 'Invalid period';exception when invalid_parameter_value then null;end;
 begin perform public.export_goods_report(a,gen_random_uuid(),7);raise exception 'Cross site';exception when insufficient_privilege then null;end;
 begin perform public.list_goods_history(current_setting('ga.b')::uuid,si,7);raise exception 'Cross tenant';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000893',true);
do $$ declare a uuid:=current_setting('ga.a')::uuid;si uuid:=current_setting('ga.site')::uuid;
begin
 begin perform public.list_goods_history(a,si,7);raise exception 'Operator history';exception when insufficient_privilege then null;end;
 begin perform public.get_goods_report(a,si,7);raise exception 'Operator report';exception when insufficient_privilege then null;end;
 begin perform public.export_goods_report(a,si,7);raise exception 'Operator export';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare r text;s text;
begin
 foreach s in array array['list_goods_history(uuid,uuid,integer,timestamptz,uuid)','get_goods_report(uuid,uuid,integer)','export_goods_report(uuid,uuid,integer)'] loop
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||s) and p.prosecdef and exists(select 1 from unnest(p.proconfig) c(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'History RPC not hardened %',s;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'public.'||s,'EXECUTE') is distinct from (r='authenticated') then raise exception 'History RPC grant % %',s,r;end if;
  end loop;
 end loop;
 foreach r in array array['anon','authenticated','service_role'] loop
  if has_function_privilege(r,'sv_private.require_goods_history(uuid,uuid,integer)','EXECUTE') or has_function_privilege(r,'sv_private.goods_report(uuid,uuid,integer)','EXECUTE') then raise exception 'Private history grant %',r;end if;
 end loop;
 if (select count(*) from sv_private.audit_events where entity_type='goods_report' and action='export' and organization_id=current_setting('ga.a')::uuid)<>1 then raise exception 'Missing or duplicate export audit';end if;
end $$;
set constraints all immediate;
do $$ declare a uuid:=current_setting('ga.a')::uuid;p uuid:=current_setting('ga.pass')::uuid;r text;f text;
begin
 if (select count(*) from sv_private.goods_movements where organization_id=a)<>3 or (select count(*) from sv_private.goods_authorizations where organization_id=a and consumed_at is not null)<>2 then raise exception 'Wrong consumption count';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='goods_movement')<>3 or (select count(*) from sv_private.audit_events where organization_id=a and entity_type='goods_authorization')<>7 then raise exception 'Wrong audit count';end if;
 if exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='goods_authorization' and details ?| array['document_ref','quantity','request_id']) then raise exception 'Audit disclosure';end if;
 if not exists(select 1 from sv_private.audit_events where entity_type='goods_authorization' and action='consume' and entity_id=p::text and actor_user_id='00000000-0000-4000-8000-000000000893' and details->>'movement_id'=current_setting('ga.receipt')) then raise exception 'Actor trace';end if;
 begin update sv_private.goods_authorizations set consumed_at=null,consumed_movement_id=null where id=p;raise exception 'Reopened pass';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.goods_authorizations where id=p;raise exception 'Deleted pass';exception when object_not_in_prerequisite_state then null;end;
 if not (select relrowsecurity from pg_class where oid='sv_private.goods_authorizations'::regclass) then raise exception 'Missing RLS';end if;
 foreach f in array array['create_goods_authorization(uuid,uuid,uuid,uuid,text,text,integer,text,text,integer)','revoke_goods_authorization(uuid,uuid,uuid)','list_goods_authorizations(uuid,uuid)','validate_goods_authorization(uuid,uuid,uuid)','record_authorized_goods_movement(uuid,uuid,uuid,text,text,integer,text,text,boolean,uuid)','list_shift_goods_movement_access(uuid,uuid)'] loop
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'public.'||f,'EXECUTE') is distinct from (r='authenticated') then raise exception 'RPC grant % %',f,r;end if;
  end loop;
 end loop;
 foreach r in array array['anon','authenticated','service_role'] loop
  if has_table_privilege(r,'sv_private.goods_authorizations','SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') or has_any_column_privilege(r,'sv_private.goods_authorizations','SELECT,INSERT,UPDATE,REFERENCES') or has_function_privilege(r,'sv_private.record_goods_movement_checked(uuid,uuid,uuid,text,text,integer,text,text,boolean,uuid)','EXECUTE') or has_function_privilege(r,'sv_private.guard_goods_authorization()','EXECUTE') then raise exception 'Private grant %',r;end if;
 end loop;
end $$;
rollback;
select 'F18.03 scoped one-use authorization, revoke, expiry, exact payload, legacy observations, rollback and trace passed' as result;
