\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
 ('00000000-0000-4000-8000-000000000031','super@example.test',now()),
 ('00000000-0000-4000-8000-000000000032','platform@example.test',now()),
 ('00000000-0000-4000-8000-000000000033','support@example.test',now()),
 ('00000000-0000-4000-8000-000000000034','ownera@example.test',now()),
 ('00000000-0000-4000-8000-000000000035','ownerb@example.test',now()),
 ('00000000-0000-4000-8000-000000000036','guard@example.test',now()),
 ('00000000-0000-4000-8000-000000000037','tenantadmin@example.test',now()),
 ('00000000-0000-4000-8000-000000000038','auditor@example.test',now()),
 ('00000000-0000-4000-8000-000000000039','unverified@example.test',null),
 ('00000000-0000-4000-8000-000000000040','candidate@example.test',now());
set local role service_role;
do $$
begin
  begin
    perform public.bootstrap_platform_staff('00000000-0000-4000-8000-000000000039');
    raise exception 'unverified bootstrap allowed';
  exception when invalid_parameter_value then null; end;
  if public.bootstrap_platform_staff('00000000-0000-4000-8000-000000000031') <> '00000000-0000-4000-8000-000000000031'::uuid then raise exception 'bootstrap failed'; end if;
  perform public.bootstrap_platform_staff('00000000-0000-4000-8000-000000000031');
  begin
    perform public.bootstrap_platform_staff('00000000-0000-4000-8000-000000000032');
    raise exception 'bootstrap creates multiple staff'; 
  exception when insufficient_privilege then null; end;
end $$;
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000031',true);
do $$
begin
  if public.my_staff_role() <> 'superadmin' then raise exception 'superadmin missing'; end if;
  perform public.staff_set_member('platform@example.test','platform_admin','active');
  perform public.staff_set_member('support@example.test','support','active');
  if (select count(*) from public.staff_list_members())<>3 then raise exception 'staff roster incorrect'; end if;
  begin
    perform public.staff_set_member('super@example.test','support','suspended');
    raise exception 'superadmin can demote self';
  exception when invalid_parameter_value then null; end;
  begin
    perform public.staff_set_member('unverified@example.test','platform_admin','active');
    raise exception 'unverified staff elevation allowed';
  exception when invalid_parameter_value then null; end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000032',true);
select set_config('svtest.orga',public.staff_provision_organization('90000000-0000-4000-8000-000000000031','Staff A','ownera@example.test')::text,true);
select set_config('svtest.orgb',public.staff_provision_organization('90000000-0000-4000-8000-000000000032','Staff B','ownerb@example.test')::text,true);
do $$
begin
  if (select count(*) from public.staff_list_organizations())<>2 then raise exception 'staff tenant list incomplete'; end if;
  if exists(select 1 from public.organizations) or exists(select 1 from public.organization_members) then raise exception 'Staff got tenant membership'; end if;
  if public.staff_provision_organization('90000000-0000-4000-8000-000000000031','Staff A','ownera@example.test')<>current_setting('svtest.orga')::uuid then raise exception 'provision retry not idempotent'; end if;
  begin
    perform public.staff_set_member('support@example.test','superadmin','active');
    raise exception 'platform admin elevated staff';
  exception when insufficient_privilege then null; end;
  begin
    perform 1 from public.list_organization_members(current_setting('svtest.orga')::uuid);
    raise exception 'staff got tenant roster';
  exception when insufficient_privilege then null; end;
  begin
    perform 1 from public.list_organization_audit(current_setting('svtest.orga')::uuid);
    raise exception 'staff got tenant audit';
  exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000033',true);
do $$
begin
  if public.my_staff_role()<>'support' or (select count(*) from public.staff_list_organizations())<>2 then raise exception 'support read access failed'; end if;
  begin
    perform public.staff_set_organization(current_setting('svtest.orga')::uuid,'suspended','standard');
    raise exception 'support can suspend org';
  exception when insufficient_privilege then null; end;
  begin
    perform public.staff_provision_organization('90000000-0000-4000-8000-000000000033','Bypass','support@example.test');
    raise exception 'support can provision';
  exception when insufficient_privilege then null; end;
  begin
    perform 1 from public.staff_list_audit();
    raise exception 'support can read platform audit';
  exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000034',true);
select set_config('svtest.guardcode',code,true) from public.create_organization_invitation(current_setting('svtest.orga')::uuid,'guard@example.test','guard');
select set_config('svtest.admincode',code,true) from public.create_organization_invitation(current_setting('svtest.orga')::uuid,'tenantadmin@example.test','admin');
select set_config('svtest.auditorcode',code,true) from public.create_organization_invitation(current_setting('svtest.orga')::uuid,'auditor@example.test','auditor');
select set_config('svtest.candidatecode',code,true) from public.create_organization_invitation(current_setting('svtest.orga')::uuid,'candidate@example.test','guard');
do $$
begin
  if public.my_staff_role() is not null then raise exception 'tenant owner accidental staff'; end if;
  begin
    update public.organizations set status='suspended' where id=current_setting('svtest.orga')::uuid;
    raise exception 'tenant owner can suspend company';
  exception when insufficient_privilege then null; end;
  begin
    update public.organizations set plan_code='standard' where id=current_setting('svtest.orga')::uuid;
    raise exception 'tenant owner can change commercial plan';
  exception when insufficient_privilege then null; end;
  begin
    perform 1 from public.staff_list_organizations();
    raise exception 'tenant owner can list all companies';
  exception when insufficient_privilege then null; end;
  begin
    perform public.bootstrap_platform_staff('00000000-0000-4000-8000-000000000034');
    raise exception 'owner bootstrap allowed';
  exception when insufficient_privilege then null; end;
  begin
    perform 1 from public.list_organization_members(current_setting('svtest.orgb')::uuid);
    raise exception 'cross-tenant roster';
  exception when insufficient_privilege then null; end;
  begin
    perform 1 from public.list_organization_audit(current_setting('svtest.orgb')::uuid);
    raise exception 'cross-tenant audit';
  exception when insufficient_privilege then null; end;
  begin
    perform 1 from sv_private.audit_events;
    raise exception 'direct audit read permitted';
  exception when insufficient_privilege then null; end;
  begin
    insert into sv_private.audit_events(scope,action,entity_type,entity_id) values('tenant','fake','fake','fake');
    raise exception 'direct audit write permitted';
  exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000036',true);
select public.accept_organization_invitation(current_setting('svtest.guardcode'));
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000037',true);
select public.accept_organization_invitation(current_setting('svtest.admincode'));
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000038',true);
select public.accept_organization_invitation(current_setting('svtest.auditorcode'));
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000034',true);
update public.organization_modules set enabled=false where organization_id=current_setting('svtest.orga')::uuid and module_key='visitors';
do $$
begin
  if (select count(*) from public.list_organization_members(current_setting('svtest.orga')::uuid))<>4 then raise exception 'tenant roster not complete'; end if;
  if not public.update_organization_member(current_setting('svtest.orga')::uuid,'00000000-0000-4000-8000-000000000036','supervisor','active') then raise exception 'owner update failed'; end if;
  begin
    perform public.update_organization_member(current_setting('svtest.orga')::uuid,'00000000-0000-4000-8000-000000000034','guard','suspended');
    raise exception 'owner can edit self';
  exception when invalid_parameter_value then null; end;
  begin
    update public.organization_members set role='admin' where user_id='00000000-0000-4000-8000-000000000036';
    raise exception 'direct role change bypass';
  exception when insufficient_privilege then null; end;
  if not exists(select 1 from public.list_organization_audit(current_setting('svtest.orga')::uuid)
    where entity_type='organization_modules' and action='update' and details->>'enabled'='false') then raise exception 'module audit missing'; end if;
  if not exists(select 1 from public.list_organization_audit(current_setting('svtest.orga')::uuid)
    where entity_type='organization_members' and action='update' and details->>'role'='supervisor' and details->>'previous_role'='guard'
      and actor_user_id='00000000-0000-4000-8000-000000000034') then raise exception 'membership audit missing'; end if;
  if exists(select 1 from public.list_organization_audit(current_setting('svtest.orga')::uuid)
    where details::text like '%@example.test%' or details::text like '%'||current_setting('svtest.guardcode')||'%' or details ? 'token_hash') then raise exception 'audit leaks PII/token'; end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000037',true);
do $$
begin
  if (select count(*) from public.list_organization_members(current_setting('svtest.orga')::uuid))<>4 then raise exception 'admin roster access failed'; end if;
  update public.organization_modules set enabled=true where organization_id=current_setting('svtest.orga')::uuid and module_key='visitors';
  if found then raise exception 'admin can change owner module preferences'; end if;
  begin
    perform public.update_organization_member(current_setting('svtest.orga')::uuid,'00000000-0000-4000-8000-000000000036','admin','active');
    raise exception 'admin role escalation';
  exception when insufficient_privilege then null; end;
end $$;
do $$
declare n bigint;
begin
  select count(*) into n from public.list_organization_audit(current_setting('svtest.orga')::uuid);
  begin
    insert into public.clients(organization_id,name) values(current_setting('svtest.orga')::uuid,'Rolled Back');
    raise exception 'rollback test' using errcode='P0002';
  exception when no_data_found then null; end;
  if exists(select 1 from public.clients where name='Rolled Back') or
      (select count(*) from public.list_organization_audit(current_setting('svtest.orga')::uuid))<>n
    then raise exception 'audit is not transactional'; end if;
end $$;
with c as (insert into public.clients(organization_id,name) values(current_setting('svtest.orga')::uuid,'Client A') returning id)
select set_config('svtest.client',id::text,true) from c;
with s as (insert into public.sites(organization_id,client_id,name) values(current_setting('svtest.orga')::uuid,current_setting('svtest.client')::uuid,'Site A') returning id)
select set_config('svtest.site',id::text,true) from s;
insert into public.site_assignments(organization_id,site_id,user_id) values(current_setting('svtest.orga')::uuid,current_setting('svtest.site')::uuid,'00000000-0000-4000-8000-000000000036');
do $$
begin
  begin
    insert into public.site_assignments(organization_id,site_id,user_id) values(current_setting('svtest.orga')::uuid,current_setting('svtest.site')::uuid,'00000000-0000-4000-8000-000000000038');
    raise exception 'auditor site assignment allowed';
  exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000036',true);
do $$
begin
  if (select count(*) from public.sites)<>1 then raise exception 'assignment did not grant scoped access'; end if;
  begin perform 1 from public.list_organization_audit(current_setting('svtest.orga')::uuid);
    raise exception 'scoped role can read audit';
  exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000038',true);
do $$
begin
  if not exists(select 1 from public.list_organization_audit(current_setting('svtest.orga')::uuid) where entity_type='site_assignments') then raise exception 'auditor audit missing'; end if;
  begin perform 1 from public.list_organization_members(current_setting('svtest.orga')::uuid);
    raise exception 'auditor can read roster';
  exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000032',true);
select public.staff_set_organization(current_setting('svtest.orga')::uuid,'suspended','standard');
do $$
begin
  if exists(select 1 from public.staff_list_audit() where scope<>'platform' or entity_type='clients' or entity_type='organization_members') then raise exception 'platform audit sees tenant actions'; end if;
  if not exists(select 1 from public.staff_list_audit() where entity_type='organizations' and details->>'status'='suspended' and actor_user_id='00000000-0000-4000-8000-000000000032') then raise exception 'platform suspend audit missing'; end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000034',true);
do $$
begin
  if exists(select 1 from public.organizations) or exists(select 1 from public.organization_members) or exists(select 1 from public.clients) then raise exception 'suspended tenant retains access'; end if;
  begin perform 1 from public.list_organization_audit(current_setting('svtest.orga')::uuid);
    raise exception 'suspended tenant audit available';
  exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000040',true);
do $$
begin
  begin perform public.accept_organization_invitation(current_setting('svtest.candidatecode'));
    raise exception 'suspended org can accept invitation';
  exception when invalid_parameter_value then null; end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000032',true);
select public.staff_set_organization(current_setting('svtest.orga')::uuid,'active','standard');
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000034',true);
do $$
begin
  if (select count(*) from public.organizations)<>1 then raise exception 'reactivation failed'; end if;
  if not public.update_organization_member(current_setting('svtest.orga')::uuid,'00000000-0000-4000-8000-000000000036','supervisor','suspended') then raise exception 'suspension failed'; end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000036',true);
do $$
begin
  if exists(select 1 from public.sites) then raise exception 'suspended member retains site access'; end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000031',true);
select public.staff_set_member('support@example.test','support','suspended');
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000033',true);
do $$
begin
  if public.my_staff_role() is not null then raise exception 'suspended staff retains role'; end if;
  begin perform 1 from public.staff_list_organizations(); raise exception 'suspended staff retains access';
  exception when insufficient_privilege then null; end;
end $$;
reset role;
set local role anon;
do $$
begin
  begin perform 1 from public.staff_list_organizations(); raise exception 'anon staff access';
  exception when insufficient_privilege then null; end;
end $$;
reset role;
rollback;
select 'F01.03 staff and audit integration passed' as result;
