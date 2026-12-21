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
do $$ declare a uuid:=current_setting('visitors.a')::uuid;b uuid:=current_setting('visitors.b')::uuid;s uuid:=current_setting('visitors.site')::uuid;bs uuid:=current_setting('visitors.bsite')::uuid;
begin
 if (select enabled from public.organization_modules where organization_id=a and module_key='indicators') is distinct from false then raise exception 'Module not opt-in';end if;
 begin perform public.list_indicator_definitions(a,s);raise exception 'Disabled read';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key='indicators';
 update public.organization_modules set enabled=false where organization_id=a and module_key in ('monitoring','equipment');
 if (select count(*) from public.list_indicator_definitions(a,s))<>3 or exists(select 1 from public.list_indicator_definitions(a,s) where source_enabled) then raise exception 'Disabled source projection';end if;
 update public.organization_modules set enabled=true where organization_id=a and module_key='monitoring';
 if (select count(*) from public.list_indicator_definitions(a,s) where source_enabled)<>2 then raise exception 'Source state';end if;
 if not exists(select 1 from public.list_indicator_definitions(a,s) where metric_key='patrol_completion_pct' and unit='percent' and temporal_kind='period' and definition_version=1 and source_enabled) then raise exception 'Contract';end if;
 if not exists(select 1 from public.list_indicator_definitions(a,s) where metric_key='coverage_gap_posts' and unit='count' and temporal_kind='snapshot' and source_enabled) then raise exception 'Coverage contract';end if;
 if not exists(select 1 from public.list_indicator_definitions(a,s) where metric_key='maintenance_open_count' and source_module='equipment' and not source_enabled) then raise exception 'Maintenance contract';end if;
 if exists(select 1 from public.list_indicator_definitions(a,s) x where (select count(*) from jsonb_object_keys(to_jsonb(x)))<>6 or to_jsonb(x) ?| array['value','user_id','person_id','organization_id','site_id']) then raise exception 'Private data projection';end if;
 begin perform public.list_indicator_definitions(a,bs);raise exception 'Foreign site';exception when insufficient_privilege then null;end;
 begin perform public.list_indicator_definitions(b,bs);raise exception 'Foreign tenant';exception when insufficient_privilege then null;end;
 begin perform public.list_indicator_definitions(a,null);raise exception 'Missing site';exception when insufficient_privilege then null;end;
end $$;
do $$ declare a uuid:=current_setting('visitors.a')::uuid;s uuid:=current_setting('visitors.site')::uuid;u uuid;
begin
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000994',true);
 if (select count(*) from public.list_indicator_definitions(a,s))<>3 then raise exception 'Admin denied';end if;
 update public.organization_modules set enabled=false where organization_id=a and module_key='indicators';
 if (select enabled from public.organization_modules where organization_id=a and module_key='indicators') is distinct from true then raise exception 'Admin changed module';end if;
 foreach u in array array['00000000-0000-4000-8000-000000000993'::uuid,'00000000-0000-4000-8000-000000000995'::uuid,'00000000-0000-4000-8000-000000000992'::uuid] loop
  perform set_config('request.jwt.claim.sub',u::text,true);
  begin perform public.list_indicator_definitions(a,s);raise exception 'Unauthorized read';exception when insufficient_privilege then null;end;
 end loop;
end $$;
reset role;
update public.organization_members set status='suspended' where organization_id=current_setting('visitors.a')::uuid and user_id='00000000-0000-4000-8000-000000000994';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000994',true);
do $$ begin
 begin perform public.list_indicator_definitions(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid);raise exception 'Revoked admin';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000991',true);
update public.organization_modules set enabled=false where organization_id=current_setting('visitors.a')::uuid and module_key='indicators';
do $$ begin
 begin perform public.list_indicator_definitions(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid);raise exception 'Revoked module';exception when insufficient_privilege then null;end;
end $$;
update public.organization_modules set enabled=true where organization_id=current_setting('visitors.a')::uuid and module_key='indicators';
reset role;
update public.organizations set status='suspended' where id=current_setting('visitors.a')::uuid;
set local role authenticated;
do $$ begin
 begin perform public.list_indicator_definitions(current_setting('visitors.a')::uuid,current_setting('visitors.site')::uuid);raise exception 'Suspended company';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare r text;
begin
 foreach r in array array['anon','authenticated','service_role'] loop
  if has_function_privilege(r,'public.list_indicator_definitions(uuid,uuid)','EXECUTE') is distinct from (r='authenticated') or has_function_privilege(r,'sv_private.seed_indicators_module()','EXECUTE') then raise exception 'RPC privileges';end if;
 end loop;
 if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.list_indicator_definitions(uuid,uuid)') and p.prosecdef and p.provolatile='s' and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'RPC not hardened';end if;
 if (select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname like '%indicator%')<>3 then raise exception 'Unexpected indicator RPC';end if;
 if exists(select 1 from sv_private.integration_drafts) or exists(select 1 from sv_private.equipment_maintenance) or exists(select 1 from sv_private.automation_simulations) then raise exception 'Unexpected operational effect';end if;
end $$;
rollback;
select 'F17.01 opt-in, scope, exact definition metadata and privacy passed' as result;
