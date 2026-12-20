-- F01.02: identity verification, controlled onboarding and single-use invitations.
begin;

-- The former direct membership creation path would bypass invitation acceptance.
drop policy membership_insert on public.organization_members;
revoke insert on public.organization_members from authenticated;
revoke insert (organization_id,user_id,role,status) on public.organization_members from authenticated;

create table sv_private.organization_invitations (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id),
  email text not null check (email = lower(btrim(email)) and char_length(email) between 3 and 254),
  role text not null check (role in ('admin','operations','auditor','supervisor','monitor','guard','hr')),
  token_hash text not null unique check (char_length(token_hash) = 64),
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  revoked_at timestamptz,
  accepted_at timestamptz,
  accepted_by uuid references auth.users(id),
  check ((accepted_at is null) = (accepted_by is null)),
  check (accepted_at is null or revoked_at is null)
);
create unique index one_pending_invitation on sv_private.organization_invitations(organization_id,email)
  where revoked_at is null and accepted_at is null;
create index invitations_by_organization on sv_private.organization_invitations(organization_id,created_at desc);
create table sv_private.provision_approvals (
  approval_id uuid primary key,
  organization_id uuid not null unique references public.organizations(id),
  owner_user_id uuid not null references auth.users(id),
  organization_name text not null,
  created_at timestamptz not null default now()
);
alter table sv_private.organization_invitations enable row level security;
alter table sv_private.provision_approvals enable row level security;
revoke all on sv_private.organization_invitations,sv_private.provision_approvals from public,anon,authenticated,service_role;

create function sv_private.verified_email()
returns text language sql stable security definer set search_path = '' as $$
  select lower(btrim(u.email)) from auth.users u
  where u.id=auth.uid() and u.email_confirmed_at is not null and u.email is not null
$$;
revoke all on function sv_private.verified_email() from public,anon,authenticated,service_role;

-- Verification is enforced by RLS as well as the application, including legacy memberships.
create or replace function sv_private.my_role(p_org uuid)
returns text language sql stable security definer set search_path = '' as $$
  select m.role from public.organization_members m join auth.users u on u.id=m.user_id
  where m.organization_id=p_org and m.user_id=auth.uid() and m.status='active'
    and u.email_confirmed_at is not null and u.email is not null
$$;

-- This is the only normal server provisioning entry point after F01.02.
-- The approval ID prevents accidental duplicate tenant creation on retry.
revoke execute on function public.bootstrap_organization(text,uuid) from service_role;
create function public.provision_organization(p_approval_id uuid,p_name text,p_owner_user_id uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_previous sv_private.provision_approvals%rowtype; v_org uuid;
begin
  if p_approval_id is null or p_name is null or p_owner_user_id is null
     or char_length(btrim(p_name)) not between 1 and 160 then
    raise exception 'Invalid approval' using errcode='22023';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_approval_id::text,0));
  select * into v_previous from sv_private.provision_approvals where approval_id=p_approval_id;
  if found then
    if v_previous.owner_user_id<>p_owner_user_id or v_previous.organization_name<>btrim(p_name) then
      raise exception 'Approval already used with different data' using errcode='22023';
    end if;
    return v_previous.organization_id;
  end if;
  if not exists(select 1 from auth.users u where u.id=p_owner_user_id
     and u.email_confirmed_at is not null and u.email is not null) then
    raise exception 'Verified owner account required' using errcode='22023';
  end if;
  v_org := public.bootstrap_organization(btrim(p_name),p_owner_user_id);
  insert into sv_private.provision_approvals(approval_id,organization_id,owner_user_id,organization_name)
    values(p_approval_id,v_org,p_owner_user_id,btrim(p_name));
  return v_org;
end $$;
revoke all on function public.provision_organization(uuid,text,uuid) from public,anon,authenticated,service_role;
grant execute on function public.provision_organization(uuid,text,uuid) to service_role;

create function public.create_organization_invitation(p_org uuid,p_email text,p_role text)
returns table(invitation_id uuid,code text,expires_at timestamptz)
language plpgsql security definer set search_path = '' as $$
declare v_email text:=lower(btrim(p_email)); v_code text; v_id uuid; v_expiry timestamptz;
begin
  if not sv_private.has_role(p_org,array['owner']) or sv_private.verified_email() is null then
    raise exception 'Forbidden' using errcode='42501';
  end if;
  if v_email is null or char_length(v_email) not between 3 and 254
     or v_email !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$'
     or p_role is null or p_role not in ('admin','operations','auditor','supervisor','monitor','guard','hr') then
    raise exception 'Invalid invitation' using errcode='22023';
  end if;
  -- Serialize replacement of pending invitations inside this organization.
  perform 1 from public.organizations o where o.id=p_org for update;
  if exists(select 1 from public.organization_members m join auth.users u on u.id=m.user_id
      where m.organization_id=p_org and lower(btrim(u.email))=v_email) then
    raise exception 'Account already belongs to organization' using errcode='22023';
  end if;
  update sv_private.organization_invitations i set revoked_at=now()
    where i.organization_id=p_org and i.email=v_email and i.revoked_at is null and i.accepted_at is null;
  v_code := replace(gen_random_uuid()::text,'-','') || replace(gen_random_uuid()::text,'-','');
  v_expiry := now()+interval '72 hours';
  insert into sv_private.organization_invitations(organization_id,email,role,token_hash,created_by,expires_at)
    values(p_org,v_email,p_role,encode(sha256(convert_to(v_code,'UTF8')),'hex'),auth.uid(),v_expiry)
    returning id into v_id;
  return query select v_id,v_code,v_expiry;
end $$;
revoke all on function public.create_organization_invitation(uuid,text,text) from public,anon,authenticated,service_role;
grant execute on function public.create_organization_invitation(uuid,text,text) to authenticated;

create function public.accept_organization_invitation(p_code text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_email text:=sv_private.verified_email(); v_invite sv_private.organization_invitations%rowtype;
begin
  if v_email is null or p_code is null or p_code !~ '^[a-f0-9]{64}$' then
    raise exception 'Invitation unavailable' using errcode='22023';
  end if;
  select * into v_invite from sv_private.organization_invitations i
    where i.token_hash=encode(sha256(convert_to(p_code,'UTF8')),'hex') for update;
  if not found or v_invite.email<>v_email or v_invite.expires_at<=now()
    or v_invite.revoked_at is not null or v_invite.accepted_at is not null
    or not exists(select 1 from public.organization_members m where m.organization_id=v_invite.organization_id
       and m.user_id=v_invite.created_by and m.role='owner' and m.status='active') then
    raise exception 'Invitation unavailable' using errcode='22023';
  end if;
  -- Never overwrite an existing membership (including a suspended one).
  insert into public.organization_members(organization_id,user_id,role)
    values(v_invite.organization_id,auth.uid(),v_invite.role)
    on conflict(organization_id,user_id) do nothing;
  if not found then raise exception 'Invitation unavailable' using errcode='22023'; end if;
  update sv_private.organization_invitations set accepted_at=now(),accepted_by=auth.uid() where id=v_invite.id;
  return v_invite.organization_id;
end $$;
revoke all on function public.accept_organization_invitation(text) from public,anon,authenticated,service_role;
grant execute on function public.accept_organization_invitation(text) to authenticated;

create function public.list_organization_invitations(p_org uuid)
returns table(invitation_id uuid,email text,role text,status text,expires_at timestamptz,created_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not sv_private.has_role(p_org,array['owner']) or sv_private.verified_email() is null then
    raise exception 'Forbidden' using errcode='42501';
  end if;
  return query select i.id,i.email,i.role,
    case when i.accepted_at is not null then 'accepted' when i.revoked_at is not null then 'revoked'
      when i.expires_at<=now() then 'expired' else 'pending' end,
    i.expires_at,i.created_at
    from sv_private.organization_invitations i where i.organization_id=p_org
    order by i.created_at desc,i.id limit 100;
end $$;
revoke all on function public.list_organization_invitations(uuid) from public,anon,authenticated,service_role;
grant execute on function public.list_organization_invitations(uuid) to authenticated;

create function public.revoke_organization_invitation(p_org uuid,p_invitation_id uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if not sv_private.has_role(p_org,array['owner']) or sv_private.verified_email() is null then
    raise exception 'Forbidden' using errcode='42501';
  end if;
  update sv_private.organization_invitations i set revoked_at=now()
    where i.organization_id=p_org and i.id=p_invitation_id and i.revoked_at is null and i.accepted_at is null;
  return found;
end $$;
revoke all on function public.revoke_organization_invitation(uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.revoke_organization_invitation(uuid,uuid) to authenticated;
commit;
