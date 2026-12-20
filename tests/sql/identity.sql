\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
 ('00000000-0000-4000-8000-000000000011','owner@example.test',now()),
 ('00000000-0000-4000-8000-000000000012','other-owner@example.test',now()),
 ('00000000-0000-4000-8000-000000000013','guard@example.test',now()),
 ('00000000-0000-4000-8000-000000000014','admin@example.test',now()),
 ('00000000-0000-4000-8000-000000000015','unverified@example.test',null),
 ('00000000-0000-4000-8000-000000000016','other@example.test',now());
set local role service_role;
select set_config('svtest.orga',public.provision_organization('90000000-0000-4000-8000-000000000001','Identity A','00000000-0000-4000-8000-000000000011')::text,true);
select set_config('svtest.orgb',public.provision_organization('90000000-0000-4000-8000-000000000002','Identity B','00000000-0000-4000-8000-000000000012')::text,true);
do $$
begin
  if public.provision_organization('90000000-0000-4000-8000-000000000001','Identity A','00000000-0000-4000-8000-000000000011') <> current_setting('svtest.orga')::uuid then
    raise exception 'approval retry not idempotent';
  end if;
  begin
    perform public.provision_organization('90000000-0000-4000-8000-000000000001','Changed','00000000-0000-4000-8000-000000000011');
    raise exception 'approval reused with different data';
  exception when invalid_parameter_value then null; end;
  begin
    perform public.provision_organization('90000000-0000-4000-8000-000000000003','Unverified','00000000-0000-4000-8000-000000000015');
    raise exception 'unverified owner provisioning allowed';
  exception when invalid_parameter_value then null; end;
  begin
    perform public.bootstrap_organization('Bypass','00000000-0000-4000-8000-000000000011');
    raise exception 'legacy bootstrap still callable';
  exception when insufficient_privilege then null; end;
end $$;
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000011',true);
do $$
begin
  begin
    perform public.provision_organization('90000000-0000-4000-8000-000000000004','Unauthorized','00000000-0000-4000-8000-000000000011');
    raise exception 'public provisioning allowed';
  exception when insufficient_privilege then null; end;
  begin
    insert into public.organization_members(organization_id,user_id,role)
      values(current_setting('svtest.orga')::uuid,'00000000-0000-4000-8000-000000000013','guard');
    raise exception 'direct membership insertion allowed';
  exception when insufficient_privilege then null; end;
  begin
    perform public.create_organization_invitation(current_setting('svtest.orgb')::uuid,'other@example.test','admin');
    raise exception 'cross-tenant invitation allowed';
  exception when insufficient_privilege then null; end;
  begin
    perform public.create_organization_invitation(current_setting('svtest.orga')::uuid,'other@example.test','owner');
    raise exception 'owner invitation allowed';
  exception when invalid_parameter_value then null; end;
  begin
    perform 1 from sv_private.organization_invitations;
    raise exception 'direct access to invitation hashes allowed';
  exception when insufficient_privilege then null; end;
end $$;
select set_config('svtest.guardcode',code,true)
  from public.create_organization_invitation(current_setting('svtest.orga')::uuid,' GUARD@example.test ','guard');
select set_config('svtest.admincode',code,true)
  from public.create_organization_invitation(current_setting('svtest.orga')::uuid,'admin@example.test','admin');
select set_config('svtest.unverifiedcode',code,true)
  from public.create_organization_invitation(current_setting('svtest.orga')::uuid,'unverified@example.test','guard');
select set_config('svtest.oldcode',code,true)
  from public.create_organization_invitation(current_setting('svtest.orga')::uuid,'other@example.test','guard');
select set_config('svtest.revokedcode',code,true),set_config('svtest.revokedid',invitation_id::text,true)
  from public.create_organization_invitation(current_setting('svtest.orga')::uuid,'other@example.test','guard');
do $$
begin
  if not public.revoke_organization_invitation(current_setting('svtest.orga')::uuid,current_setting('svtest.revokedid')::uuid)
    then raise exception 'revoke failed'; end if;
  if (select count(*) from public.list_organization_invitations(current_setting('svtest.orga')::uuid) where status='revoked') <> 2
    then raise exception 'replacement or revoke failed'; end if;
end $$;
select set_config('svtest.expiredcode',code,true),set_config('svtest.expiredid',invitation_id::text,true)
  from public.create_organization_invitation(current_setting('svtest.orga')::uuid,'other@example.test','guard');
reset role;
-- Simulate a legacy unverified account; even a stored membership cannot bypass RLS.
insert into public.organization_members(organization_id,user_id,role)
 values(current_setting('svtest.orgb')::uuid,'00000000-0000-4000-8000-000000000015','guard');
update sv_private.organization_invitations set expires_at=now()-interval '1 hour'
  where id=current_setting('svtest.expiredid')::uuid;
do $$
begin
  if exists(select 1 from sv_private.organization_invitations where token_hash=current_setting('svtest.guardcode'))
    then raise exception 'raw invitation token persisted'; end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000016',true);
do $$
declare code text;
begin
  foreach code in array array[current_setting('svtest.guardcode'),current_setting('svtest.oldcode'),current_setting('svtest.revokedcode'),current_setting('svtest.expiredcode')] loop
    begin
      perform public.accept_organization_invitation(code);
      raise exception 'wrong email, replaced, revoked or expired invitation accepted';
    exception when invalid_parameter_value then null; end;
  end loop;
  if exists(select 1 from public.organizations) then raise exception 'unexpected membership'; end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000015',true);
do $$
begin
  begin
    perform public.accept_organization_invitation(current_setting('svtest.unverifiedcode'));
    raise exception 'unverified email accepted';
  exception when invalid_parameter_value then null; end;
  if exists(select 1 from public.organizations) then raise exception 'unverified legacy membership grants access'; end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000013',true);
do $$
begin
  if public.accept_organization_invitation(current_setting('svtest.guardcode')) <> current_setting('svtest.orga')::uuid
    then raise exception 'incorrect accepted organization'; end if;
  if (select role from public.organization_members where user_id=auth.uid()) <> 'guard'
    then raise exception 'incorrect invited role'; end if;
  if (select count(*) from public.organizations) <> 1 then raise exception 'tenant isolation lost'; end if;
  begin
    perform public.accept_organization_invitation(current_setting('svtest.guardcode'));
    raise exception 'code reuse permitted';
  exception when invalid_parameter_value then null; end;
  begin
    perform public.create_organization_invitation(current_setting('svtest.orga')::uuid,'other@example.test','admin');
    raise exception 'guard can issue invitation';
  exception when insufficient_privilege then null; end;
  begin
    perform 1 from public.list_organization_invitations(current_setting('svtest.orga')::uuid);
    raise exception 'guard can list invitations';
  exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000014',true);
select public.accept_organization_invitation(current_setting('svtest.admincode'));
do $$
begin
  if (select role from public.organization_members where user_id=auth.uid()) <> 'admin'
    then raise exception 'admin invitation failed'; end if;
  begin
    perform public.create_organization_invitation(current_setting('svtest.orga')::uuid,'other@example.test','admin');
    raise exception 'admin can issue invitations bypassing owner';
  exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000011',true);
update public.organization_members set status='suspended' where user_id='00000000-0000-4000-8000-000000000013';
do $$
begin
  begin
    perform public.create_organization_invitation(current_setting('svtest.orga')::uuid,'guard@example.test','admin');
    raise exception 'suspended membership replacement allowed';
  exception when invalid_parameter_value then null; end;
  if (select count(*) from public.list_organization_invitations(current_setting('svtest.orga')::uuid) where status='accepted') <> 2
    then raise exception 'acceptance status mismatch'; end if;
end $$;
reset role;
set local role anon;
do $$
begin
  begin
    perform public.accept_organization_invitation(repeat('a',64));
    raise exception 'anonymous acceptance allowed';
  exception when insufficient_privilege then null; end;
end $$;
reset role;
rollback;
select 'F01.02 identity integration passed' as result;
