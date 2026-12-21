\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000003191','prepay-owner-a@example.test',now()),
('00000000-0000-4000-8000-000000003192','prepay-owner-b@example.test',now()),
('00000000-0000-4000-8000-000000003193','prepay-admin@example.test',now()),
('00000000-0000-4000-8000-000000003194','prepay-hr@example.test',now()),
('00000000-0000-4000-8000-000000003195','prepay-guard@example.test',now()),
('00000000-0000-4000-8000-000000003196','prepay-auditor@example.test',now());
set local role service_role;
select set_config('pp.a',public.provision_organization('90000000-0000-4000-8000-000000003191','Prenomina synthetic A','00000000-0000-4000-8000-000000003191')::text,true);
select set_config('pp.b',public.provision_organization('90000000-0000-4000-8000-000000003192','Prenomina synthetic B','00000000-0000-4000-8000-000000003192')::text,true);
reset role;
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('pp.a')::uuid,'00000000-0000-4000-8000-000000003193','admin'),
(current_setting('pp.a')::uuid,'00000000-0000-4000-8000-000000003194','hr'),
(current_setting('pp.a')::uuid,'00000000-0000-4000-8000-000000003195','guard'),
(current_setting('pp.a')::uuid,'00000000-0000-4000-8000-000000003196','auditor');
do $$ declare f text;r text;t text;
begin
 foreach f in array array['create_prepayroll_period(uuid,date,date,uuid)','retire_prepayroll_period(uuid,uuid)','list_prepayroll_periods(uuid,uuid,text)'] loop
  if not exists(select 1 from pg_proc p where p.oid=to_regprocedure('public.'||f) and p.prosecdef and exists(select 1 from unnest(p.proconfig) s(value) where value like 'search_path=%' and btrim(substring(value from 13),'"')='')) then raise exception 'Unsafe RPC %',f;end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_function_privilege(r,'public.'||f,'EXECUTE') is distinct from (r='authenticated') then raise exception 'Grant % %',r,f;end if;
  end loop;
 end loop;
 foreach t in array array['prepayroll_periods','prepayroll_period_days'] loop
  if not exists(select 1 from pg_class where oid=to_regclass('sv_private.'||t) and relrowsecurity) then raise exception 'Missing RLS';end if;
  foreach r in array array['anon','authenticated','service_role'] loop
   if has_table_privilege(r,'sv_private.'||t,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') or has_any_column_privilege(r,'sv_private.'||t,'SELECT,INSERT,UPDATE,REFERENCES') then raise exception 'Direct access % %',r,t;end if;
  end loop;
 end loop;
 if (select count(*) from public.organization_modules where organization_id in (current_setting('pp.a')::uuid,current_setting('pp.b')::uuid) and module_key='prepayroll' and not enabled)<>2 then raise exception 'New tenant opt-in';end if;
 if (select count(*) from public.organizations)<>(select count(*) from public.organization_modules where module_key='prepayroll') then raise exception 'Existing tenant module seed';end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003191',true);
do $$ declare a uuid:=current_setting('pp.a')::uuid;b uuid:=current_setting('pp.b')::uuid;k uuid:=gen_random_uuid();i uuid;j uuid;d date;
begin
 begin perform public.create_prepayroll_period(a,'2027-01-01','2027-01-16',k);raise exception 'Disabled create';exception when insufficient_privilege then null;end;
 begin perform public.list_prepayroll_periods(a,null,'all');raise exception 'Disabled list';exception when insufficient_privilege then null;end;
 update public.organization_modules set enabled=true where organization_id=a and module_key='prepayroll';
 i:=public.create_prepayroll_period(a,'2027-01-01','2027-01-16',k);
 if public.create_prepayroll_period(a,'2027-01-01','2027-01-16',k) is distinct from i then raise exception 'Replay';end if;
 begin perform public.create_prepayroll_period(a,'2027-01-16','2027-01-20',k);raise exception 'Changed replay';exception when unique_violation then null;end;
 begin perform public.create_prepayroll_period(a,'2027-01-15','2027-01-20',gen_random_uuid());raise exception 'Overlap';exception when unique_violation then null;end;
 j:=public.create_prepayroll_period(a,'2027-01-16','2027-02-01',gen_random_uuid());
 if j=i or (select count(*) from public.list_prepayroll_periods(a,null,'draft'))<>2 then raise exception 'Adjacent periods';end if;
 if exists(select 1 from public.list_prepayroll_periods(a,null,'all') x where (select count(*) from jsonb_object_keys(to_jsonb(x)))<>5 or to_jsonb(x) ?| array['organization_id','created_by','retired_by','request_id','amount','employee_id']) then raise exception 'Minimal projection';end if;
 if (select count(*) from public.list_prepayroll_periods(a,(select period_id from public.list_prepayroll_periods(a,null,'all') limit 1),'all'))<>1 then raise exception 'Cursor';end if;
 foreach d in array array[null::date,'infinity'::date,'1999-01-01'::date,'2027-01-16'::date,'2027-01-17'::date,'2026-12-01'::date] loop
  begin perform public.create_prepayroll_period(a,d,'2027-01-16',gen_random_uuid());raise exception 'Invalid period accepted %',d;exception when invalid_parameter_value then null;end;
 end loop;
 begin perform public.create_prepayroll_period(a,'2027-02-01','2027-02-02',null);raise exception 'Missing request';exception when invalid_parameter_value then null;end;
 begin perform public.list_prepayroll_periods(a,null,'invalid');raise exception 'Bad state';exception when invalid_parameter_value then null;end;
 begin perform public.create_prepayroll_period(b,'2027-01-01','2027-01-02',gen_random_uuid());raise exception 'Cross tenant create';exception when insufficient_privilege then null;end;
 perform set_config('pp.i',i::text,true);
 perform set_config('pp.j',j::text,true);
 perform set_config('pp.req',k::text,true);
end $$;
reset role;
create function sv_private.pp_reject_audit() returns trigger language plpgsql set search_path='' as $$
begin
 if new.entity_type='prepayroll_period' then raise exception 'Synthetic audit outage' using errcode='P2101';end if;
 return new;
end $$;
create trigger pp_reject_audit before insert on sv_private.audit_events for each row execute function sv_private.pp_reject_audit();
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003193',true);
do $$ declare a uuid:=current_setting('pp.a')::uuid;i uuid:=current_setting('pp.i')::uuid;k uuid:=gen_random_uuid();
begin
 begin perform public.retire_prepayroll_period(a,i);raise exception 'Retirement without audit';exception when sqlstate 'P2101' then null;end;
 if not exists(select 1 from public.list_prepayroll_periods(a,null,'draft') where period_id=i) then raise exception 'Retire rollback';end if;
 begin perform public.create_prepayroll_period(a,'2027-02-01','2027-02-02',k);raise exception 'Create without audit';exception when sqlstate 'P2101' then null;end;
 if (select count(*) from public.list_prepayroll_periods(a,null,'all'))<>2 then raise exception 'Create rollback';end if;
 perform set_config('pp.new_req',k::text,true);
end $$;
reset role;
drop trigger pp_reject_audit on sv_private.audit_events;
drop function sv_private.pp_reject_audit();
do $$ declare a uuid:=current_setting('pp.a')::uuid;
begin
 if (select count(*) from sv_private.prepayroll_period_days where organization_id=a)<>31 then raise exception 'Slot rollback';end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003193',true);
do $$ declare a uuid:=current_setting('pp.a')::uuid;i uuid:=current_setting('pp.i')::uuid;k uuid:=current_setting('pp.new_req')::uuid;n uuid;
begin
 perform public.retire_prepayroll_period(a,i);
 perform public.retire_prepayroll_period(a,i);
 n:=public.create_prepayroll_period(a,'2027-01-01','2027-01-16',k);
 if n=i or (select count(*) from public.list_prepayroll_periods(a,null,'retired'))<>1 or (select count(*) from public.list_prepayroll_periods(a,null,'draft'))<>2 then raise exception 'Versioned replacement';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003191',true);
do $$ declare a uuid:=current_setting('pp.a')::uuid;i uuid:=current_setting('pp.i')::uuid;k uuid:=current_setting('pp.req')::uuid;
begin
 if public.create_prepayroll_period(a,'2027-01-01','2027-01-16',k) is distinct from i then raise exception 'Historical replay';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003192',true);
do $$ declare a uuid:=current_setting('pp.a')::uuid;b uuid:=current_setting('pp.b')::uuid;i uuid:=current_setting('pp.i')::uuid;
begin
 update public.organization_modules set enabled=true where organization_id=b and module_key='prepayroll';
 perform public.create_prepayroll_period(b,'2027-01-01','2027-01-16',gen_random_uuid());
 if (select count(*) from public.list_prepayroll_periods(b,null,'all'))<>1 then raise exception 'Tenant slot isolation';end if;
 begin perform public.list_prepayroll_periods(a,null,'all');raise exception 'Foreign list';exception when insufficient_privilege then null;end;
 begin perform public.retire_prepayroll_period(b,i);raise exception 'Foreign retire';exception when insufficient_privilege then null;end;
end $$;
do $$ declare a uuid:=current_setting('pp.a')::uuid;u uuid;
begin
 foreach u in array array['00000000-0000-4000-8000-000000003194'::uuid,'00000000-0000-4000-8000-000000003195'::uuid,'00000000-0000-4000-8000-000000003196'::uuid] loop
  perform set_config('request.jwt.claim.sub',u::text,true);
  begin perform public.list_prepayroll_periods(a,null,'all');raise exception 'Unauthorized role list';exception when insufficient_privilege then null;end;
  begin perform public.create_prepayroll_period(a,'2027-02-01','2027-02-02',gen_random_uuid());raise exception 'Unauthorized role create';exception when insufficient_privilege then null;end;
  begin perform public.retire_prepayroll_period(a,current_setting('pp.j')::uuid);raise exception 'Unauthorized role retire';exception when insufficient_privilege then null;end;
 end loop;
end $$;
reset role;
update public.organization_members set status='suspended' where organization_id=current_setting('pp.a')::uuid and user_id='00000000-0000-4000-8000-000000003193';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003193',true);
do $$ begin
 begin perform public.list_prepayroll_periods(current_setting('pp.a')::uuid,null,'all');raise exception 'Suspended list';exception when insufficient_privilege then null;end;
 begin perform public.create_prepayroll_period(current_setting('pp.a')::uuid,'2027-02-01','2027-02-02',gen_random_uuid());raise exception 'Suspended create';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000003191',true);
update public.organization_modules set enabled=false where organization_id=current_setting('pp.a')::uuid and module_key='prepayroll';
do $$ begin
 begin perform public.retire_prepayroll_period(current_setting('pp.a')::uuid,current_setting('pp.j')::uuid);raise exception 'Disabled retire';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('pp.a')::uuid;i uuid:=current_setting('pp.i')::uuid;
begin
 if (select count(*) from sv_private.prepayroll_period_days where organization_id=a)<>31 or exists(select 1 from sv_private.prepayroll_period_days where period_id=i) then raise exception 'Active slot integrity';end if;
 if (select count(*) from sv_private.prepayroll_periods where organization_id=a)<>3 then raise exception 'Period cardinality';end if;
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='prepayroll_period' and action='create')<>3 or (select count(*) from sv_private.audit_events where organization_id=a and entity_type='prepayroll_period' and action='retire')<>1 then raise exception 'Audit cardinality';end if;
 if not exists(select 1 from sv_private.audit_events where organization_id=a and entity_type='prepayroll_period' and action='retire' and actor_user_id='00000000-0000-4000-8000-000000003193' and entity_id=i::text) then raise exception 'Actor attribution';end if;
 begin update sv_private.prepayroll_periods set starts_on='2027-02-02' where id=i;raise exception 'Editable history';exception when object_not_in_prerequisite_state then null;end;
 begin delete from sv_private.prepayroll_periods where id=i;raise exception 'Deleted history';exception when object_not_in_prerequisite_state then null;end;
end $$;
rollback;
select 'F21.01 opt-in, draft overlap/adjacency, tenant isolation, role denial, immutable history, grants and atomic audit passed' as result;
