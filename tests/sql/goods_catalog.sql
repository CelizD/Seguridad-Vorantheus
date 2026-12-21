\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000001891','f18-owner@example.test',now()),
('00000000-0000-4000-8000-000000001892','f18-admin@example.test',now()),
('00000000-0000-4000-8000-000000001893','f18-guard@example.test',now()),
('00000000-0000-4000-8000-000000001894','f18-foreign-owner@example.test',now());
set local role service_role;
select set_config('f18.org',public.provision_organization('90000000-0000-4000-8000-000000001891','F18 synthetic A','00000000-0000-4000-8000-000000001891')::text,true);
select set_config('f18.foreign',public.provision_organization('90000000-0000-4000-8000-000000001894','F18 synthetic B','00000000-0000-4000-8000-000000001894')::text,true);
reset role;
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('f18.org')::uuid,'00000000-0000-4000-8000-000000001892','admin'),
(current_setting('f18.org')::uuid,'00000000-0000-4000-8000-000000001893','guard');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000001891',current_setting('f18.org')::uuid,'Synthetic A'),
('91000000-0000-4000-8000-000000001894',current_setting('f18.foreign')::uuid,'Synthetic B');
insert into public.sites(id,organization_id,client_id,name) values
('92000000-0000-4000-8000-000000001891',current_setting('f18.org')::uuid,'91000000-0000-4000-8000-000000001891','Synthetic A'),
('92000000-0000-4000-8000-000000001894',current_setting('f18.foreign')::uuid,'91000000-0000-4000-8000-000000001894','Synthetic B');
insert into auth.users(id,email,email_confirmed_at) values('00000000-0000-4000-8000-000000001895','f18-supervisor@example.test',now());
insert into public.organization_members(organization_id,user_id,role) values(current_setting('f18.org')::uuid,'00000000-0000-4000-8000-000000001895','supervisor');
insert into public.sites(id,organization_id,client_id,name) values('92000000-0000-4000-8000-000000001896',current_setting('f18.org')::uuid,'91000000-0000-4000-8000-000000001891','Second site A');
insert into public.site_assignments(organization_id,site_id,user_id) values(current_setting('f18.org')::uuid,'92000000-0000-4000-8000-000000001891','00000000-0000-4000-8000-000000001895');

set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001891',true);
do $$ declare a uuid:=current_setting('f18.org')::uuid;s uuid:='92000000-0000-4000-8000-000000001891';other uuid:='92000000-0000-4000-8000-000000001896';foreignsite uuid:='92000000-0000-4000-8000-000000001894';req uuid:=gen_random_uuid();i uuid;
begin
 if (select enabled from public.organization_modules where organization_id=a and module_key='asset_goods') is distinct from false then raise exception 'Not opt-in';end if;
 begin perform public.list_goods_items(a,s,null,'all',null);raise exception 'Disabled list';exception when insufficient_privilege then null;end;
 begin perform public.register_goods_item(a,s,req,'REF-01','Tool','asset','piece');raise exception 'Disabled record';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key='asset_goods';
 i:=public.register_goods_item(a,s,req,' ref-01 ',' Herramienta ','asset','piece');
 if public.register_goods_item(a,s,req,'REF-01','Herramienta','asset','piece') is distinct from i then raise exception 'Idempotency';end if;
 begin perform public.register_goods_item(a,s,req,'REF-01','Changed','asset','piece');raise exception 'Altered retry';exception when unique_violation then null;end;
 begin perform public.register_goods_item(a,other,req,'REF-01','Herramienta','asset','piece');raise exception 'Cross-site retry';exception when unique_violation then null;end;
 begin perform public.register_goods_item(a,s,gen_random_uuid(),'REF-01','Duplicate','asset','piece');raise exception 'Duplicate code';exception when unique_violation then null;end;
 perform public.register_goods_item(a,s,gen_random_uuid(),'REF-02','Material de empaque','merchandise','box');
 perform public.register_goods_item(a,other,gen_random_uuid(),'REF-01','Herramienta','asset','piece');
 begin perform public.register_goods_item(a,s,gen_random_uuid(),'--','Tool','asset','piece');raise exception 'Bad code';exception when invalid_parameter_value then null;end;
 begin perform public.register_goods_item(a,s,gen_random_uuid(),'REF-04','<tag>','asset','piece');raise exception 'Bad label';exception when invalid_parameter_value then null;end;
 begin perform public.register_goods_item(a,s,gen_random_uuid(),'REF-04','Tool','asset','box');raise exception 'Bad unit combination';exception when invalid_parameter_value then null;end;
 begin perform public.register_goods_item(a,s,gen_random_uuid(),'REF-04',repeat('a',81),'merchandise','box');raise exception 'Label limit';exception when invalid_parameter_value then null;end;
 begin perform public.register_goods_item(a,foreignsite,gen_random_uuid(),'REF-04','Tool','asset','piece');raise exception 'Cross tenant site';exception when insufficient_privilege then null;end;
 begin perform public.list_goods_items(a,s,null,'bad',null);raise exception 'Invalid state';exception when invalid_parameter_value then null;end;
 if (select count(*) from public.list_goods_items(a,s,null,'all',null))<>2 or not exists(select 1 from public.list_goods_items(a,s,null,'active','asset') where item_id=i and item_code='REF-01' and item_label='Herramienta') then raise exception 'Scope/filter';end if;
 if exists(select 1 from public.list_goods_items(a,s,null,'all',null) x where (select count(*) from jsonb_object_keys(to_jsonb(x)))<>7 or to_jsonb(x) ?| array['organization_id','site_id','created_by','retired_by','request_id','quantity','price']) then raise exception 'Projection';end if;
 perform set_config('f18.item',i::text,true);perform set_config('f18.req',req::text,true);
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001892',true);
do $$ declare a uuid:=current_setting('f18.org')::uuid;s uuid:='92000000-0000-4000-8000-000000001891';
begin
 perform public.register_goods_item(a,s,gen_random_uuid(),'REF-03','Equipo genérico','asset','piece');
 update public.organization_modules set enabled=false where organization_id=a and module_key='asset_goods';
 if found then raise exception 'Admin changed opt-in';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001895',true);
do $$ declare a uuid:=current_setting('f18.org')::uuid;s uuid:='92000000-0000-4000-8000-000000001891';
begin
 if (select count(*) from public.list_goods_items(a,s,null,'all',null))<>3 then raise exception 'Supervisor assigned view';end if;
 begin perform public.list_goods_items(a,'92000000-0000-4000-8000-000000001896',null,'all',null);raise exception 'Unassigned site';exception when insufficient_privilege then null;end;
 begin perform public.register_goods_item(a,s,gen_random_uuid(),'REF-04','Tool','asset','piece');raise exception 'Supervisor write';exception when insufficient_privilege then null;end;
 begin perform public.retire_goods_item(a,s,current_setting('f18.item')::uuid);raise exception 'Supervisor retire';exception when insufficient_privilege then null;end;
end $$;
do $$ declare a uuid:=current_setting('f18.org')::uuid;s uuid:='92000000-0000-4000-8000-000000001891';u uuid;
begin
 foreach u in array array['00000000-0000-4000-8000-000000001893'::uuid,'00000000-0000-4000-8000-000000001894'::uuid,null::uuid] loop
  perform set_config('request.jwt.claim.sub',coalesce(u::text,''),true);
  begin perform public.list_goods_items(a,s,null,'all',null);raise exception 'Unauthorized list';exception when insufficient_privilege then null;end;
  begin perform public.register_goods_item(a,s,gen_random_uuid(),'REF-04','Tool','asset','piece');raise exception 'Unauthorized write';exception when insufficient_privilege then null;end;
 end loop;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001891',true);
do $$ declare a uuid:=current_setting('f18.org')::uuid;s uuid:='92000000-0000-4000-8000-000000001891';i uuid:=current_setting('f18.item')::uuid;
begin
 begin perform public.retire_goods_item(a,'92000000-0000-4000-8000-000000001896',i);raise exception 'Wrong site retire';exception when insufficient_privilege then null;end;
 perform public.retire_goods_item(a,s,i);perform public.retire_goods_item(a,s,i);
 if public.register_goods_item(a,s,current_setting('f18.req')::uuid,'REF-01','Herramienta','asset','piece') is distinct from i then raise exception 'Lost receipt';end if;
 begin perform public.register_goods_item(a,s,gen_random_uuid(),'REF-01','Tool','asset','piece');raise exception 'Retired code reused';exception when unique_violation then null;end;
 if not exists(select 1 from public.list_goods_items(a,s,null,'retired',null) where item_id=i and retired_at is not null) then raise exception 'Retired history lost';end if;
 for n in 1..52 loop
  perform public.register_goods_item(a,s,gen_random_uuid(),'P-'||lpad(n::text,3,'0'),'Caja','merchandise','box');
 end loop;
 if (select count(*) from public.list_goods_items(a,s,null,'active','merchandise'))<>51 or (select count(*) from public.list_goods_items(a,s,'P-050','active','merchandise'))<>3 then raise exception 'Bounded pagination';end if;
 update public.organization_modules set enabled=false where organization_id=a and module_key='asset_goods';
 begin perform public.list_goods_items(a,s,null,'all',null);raise exception 'Revoked module list';exception when insufficient_privilege then null;end;
 begin perform public.retire_goods_item(a,s,i);raise exception 'Revoked module retire';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key='asset_goods';
end $$;
reset role;
delete from public.site_assignments where organization_id=current_setting('f18.org')::uuid and user_id='00000000-0000-4000-8000-000000001895';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001895',true);
do $$ begin
 begin perform public.list_goods_items(current_setting('f18.org')::uuid,'92000000-0000-4000-8000-000000001891',null,'all',null);raise exception 'Revoked assignment';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('f18.org')::uuid;i uuid:=current_setting('f18.item')::uuid;f text;r text;priv text;
begin
 if (select count(*) from sv_private.goods_catalog where organization_id=a)<>56 or (select count(*) from sv_private.audit_events where organization_id=a and entity_type='goods_item')<>57 then raise exception 'Wrong catalog/audit count';end if;
 if exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='goods_item' and (details - array['site_id','kind','unit'])<>'{}'::jsonb) then raise exception 'Audit disclosure';end if;
 begin update sv_private.goods_catalog set item_label='Altered' where id=i;raise exception 'Mutable reference';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.goods_catalog where id=i;raise exception 'Removed history';exception when object_not_in_prerequisite_state then null;end;
 if not (select relrowsecurity from pg_class where oid='sv_private.goods_catalog'::regclass) then raise exception 'Missing RLS';end if;
 foreach f in array array['register_goods_item(uuid,uuid,uuid,text,text,text,text)','retire_goods_item(uuid,uuid,uuid)','list_goods_items(uuid,uuid,text,text,text)'] loop
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened %',f;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'public.'||f,'EXECUTE') is distinct from (r='authenticated') then raise exception 'RPC grant % %',f,r;end if;
  end loop;
 end loop;
 foreach r in array array['anon','authenticated','service_role'] loop
  foreach priv in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'] loop
   if has_table_privilege(r,'sv_private.goods_catalog',priv) then raise exception 'Direct table grant';end if;
  end loop;
  if has_any_column_privilege(r,'sv_private.goods_catalog','SELECT,INSERT,UPDATE,REFERENCES') then raise exception 'Column grant';end if;
  foreach f in array array['seed_asset_goods_module()','guard_goods_catalog()','goods_catalog_access(uuid,uuid)','lock_goods_catalog_manager(uuid,uuid)'] loop
   if has_function_privilege(r,'sv_private.'||f,'EXECUTE') then raise exception 'Private helper grant';end if;
  end loop;
 end loop;
 if exists(select 1 from sv_private.equipment_assets where organization_id=a) or exists(select 1 from sv_private.automation_simulations where organization_id=a) then raise exception 'Unintended operational effects';end if;
end $$;
rollback;
select 'F18.01 opt-in catalog, scope, immutability, idempotency, pagination and audit passed' as result;
