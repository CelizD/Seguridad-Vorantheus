\set ON_ERROR_STOP on
begin;
insert into auth.users(id) values
 ('00000000-0000-4000-8000-000000000001'),
 ('00000000-0000-4000-8000-000000000002'),
 ('00000000-0000-4000-8000-000000000003'),
 ('00000000-0000-4000-8000-000000000004'),
 ('00000000-0000-4000-8000-000000000005');

-- Exercise server-only creation. Keep resulting IDs as transaction-local settings for test blocks.
set local role service_role;
select set_config('svtest.a',public.bootstrap_organization('Empresa A','00000000-0000-4000-8000-000000000001')::text,true);
select set_config('svtest.b',public.bootstrap_organization('Empresa B','00000000-0000-4000-8000-000000000002')::text,true);
reset role;
insert into public.organization_members(organization_id,user_id,role) values
 (current_setting('svtest.a')::uuid,'00000000-0000-4000-8000-000000000003','guard'),
 (current_setting('svtest.a')::uuid,'00000000-0000-4000-8000-000000000004','admin'),
 (current_setting('svtest.b')::uuid,'00000000-0000-4000-8000-000000000005','guard');
insert into public.clients(id,organization_id,name) values
 ('10000000-0000-4000-8000-000000000001',current_setting('svtest.a')::uuid,'Cliente A'),
 ('10000000-0000-4000-8000-000000000002',current_setting('svtest.a')::uuid,'Cliente A2'),
 ('10000000-0000-4000-8000-000000000003',current_setting('svtest.b')::uuid,'Cliente B');
insert into public.sites(id,organization_id,client_id,name) values
 ('20000000-0000-4000-8000-000000000001',current_setting('svtest.a')::uuid,'10000000-0000-4000-8000-000000000001','Sitio A'),
 ('20000000-0000-4000-8000-000000000002',current_setting('svtest.a')::uuid,'10000000-0000-4000-8000-000000000002','Sitio A2'),
 ('20000000-0000-4000-8000-000000000003',current_setting('svtest.b')::uuid,'10000000-0000-4000-8000-000000000003','Sitio B');
insert into public.posts(organization_id,site_id,name) values
 (current_setting('svtest.a')::uuid,'20000000-0000-4000-8000-000000000001','Puesto A'),
 (current_setting('svtest.a')::uuid,'20000000-0000-4000-8000-000000000002','Puesto A2'),
 (current_setting('svtest.b')::uuid,'20000000-0000-4000-8000-000000000003','Puesto B');
insert into public.site_assignments(organization_id,site_id,user_id) values
 (current_setting('svtest.a')::uuid,'20000000-0000-4000-8000-000000000001','00000000-0000-4000-8000-000000000003');

set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
do $$
declare n integer;
begin
  if (select count(*) from public.organizations) <> 1 then raise exception 'owner tenant isolation failed'; end if;
  if (select count(*) from public.clients) <> 2 then raise exception 'owner client isolation failed'; end if;
  if (select count(*) from public.sites) <> 2 then raise exception 'owner site isolation failed'; end if;
  if (select count(*) from public.posts) <> 2 then raise exception 'owner post isolation failed'; end if;
  if (select count(*) from public.organization_members) <> 3 then raise exception 'owner membership isolation failed'; end if;
  if (select count(*) from public.organization_modules) <> 3 then raise exception 'owner module isolation failed'; end if;
  update public.organization_modules set enabled=false where module_key='visitors';
  get diagnostics n = row_count;
  if n <> 1 then raise exception 'owner could not change own module'; end if;
  update public.organization_modules set enabled=false where organization_id=current_setting('svtest.b')::uuid;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'cross-tenant module write'; end if;
  begin
    insert into public.clients(organization_id,name) values (current_setting('svtest.b')::uuid,'Forbidden');
    raise exception 'cross-tenant client insert allowed';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.bootstrap_organization('Forbidden','00000000-0000-4000-8000-000000000001');
    raise exception 'authenticated bootstrap allowed';
  exception when insufficient_privilege then null;
  end;
  begin
    update public.organization_members set role='owner' where user_id='00000000-0000-4000-8000-000000000003';
    raise exception 'owner role escalation allowed';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.sites(organization_id,client_id,name) values
      (current_setting('svtest.a')::uuid,'10000000-0000-4000-8000-000000000003','Cross-tenant');
    raise exception 'cross-tenant foreign key allowed';
  exception when foreign_key_violation then null;
  end;
  begin
    update public.clients set organization_id=current_setting('svtest.b')::uuid;
    raise exception 'tenant reparenting allowed';
  exception when insufficient_privilege then null;
  end;
end $$;

select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000003',true);
do $$
declare n integer;
begin
  if (select count(*) from public.organizations) <> 1 then raise exception 'guard tenant isolation failed'; end if;
  if (select count(*) from public.sites) <> 1 then raise exception 'guard site assignment scope failed'; end if;
  if (select count(*) from public.posts) <> 1 then raise exception 'guard post scope failed'; end if;
  if (select count(*) from public.clients) <> 1 then raise exception 'guard client scope failed'; end if;
  if (select count(*) from public.organization_members) <> 1 then raise exception 'guard member scope failed'; end if;
  update public.organization_members set role='admin' where user_id=auth.uid();
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'guard escalated role'; end if;
  update public.organization_modules set enabled=true;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'guard changed module settings'; end if;
  begin
    insert into public.site_assignments(organization_id,site_id,user_id) values
      (current_setting('svtest.a')::uuid,'20000000-0000-4000-8000-000000000002',auth.uid());
    raise exception 'guard self-assignment allowed';
  exception when insufficient_privilege then null;
  end;
end $$;

select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000004',true);
do $$
declare n integer;
begin
  update public.clients set name='Updated' where id='10000000-0000-4000-8000-000000000001';
  get diagnostics n = row_count;
  if n <> 1 then raise exception 'admin cannot manage own client'; end if;
  update public.organization_members set role='admin' where user_id='00000000-0000-4000-8000-000000000003';
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'admin can change roles'; end if;
  begin
    insert into public.site_assignments(organization_id,site_id,user_id) values
      (current_setting('svtest.a')::uuid,'20000000-0000-4000-8000-000000000002','00000000-0000-4000-8000-000000000005');
    raise exception 'cross-tenant member assignment allowed';
  exception when foreign_key_violation then null;
  end;
end $$;

-- Owner suspends a guard. Existing assignments must not grant access afterward.
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
update public.organization_members set status='suspended' where user_id='00000000-0000-4000-8000-000000000003';
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000003',true);
do $$
begin
  if exists(select 1 from public.organizations) or exists(select 1 from public.clients)
    or exists(select 1 from public.sites) or exists(select 1 from public.posts)
    or exists(select 1 from public.site_assignments) or exists(select 1 from public.organization_modules)
    then raise exception 'suspended member still has access'; end if;
end $$;

reset role;
set local role anon;
do $$
begin
  begin
    perform 1 from public.organizations;
    raise exception 'anonymous read allowed';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;
rollback;
select 'F01.01 RLS integration passed' as result;
