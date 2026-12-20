-- F01.03 — Platform staff, company administration and transactional audit.
begin;

alter table public.organizations
  add column status text not null default 'active' check (status in ('active','suspended')),
  add column plan_code text not null default 'pilot' check (plan_code in ('pilot','standard'));

create table sv_private.platform_staff (
  user_id uuid primary key references auth.users(id),
  role text not null check (role in ('superadmin','platform_admin','support')),
  status text not null default 'active' check (status in ('active','suspended')),
  created_at timestamptz not null default now()
);
create table sv_private.audit_events (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid references public.organizations(id),
  scope text not null check (scope in ('platform','tenant')),
  actor_user_id uuid,
  action text not null,
  entity_type text not null,
  entity_id text not null,
  details jsonb not null default '{}'::jsonb,
  occurred_at timestamptz not null default clock_timestamp()
);
create index audit_events_org_recent on sv_private.audit_events(organization_id,occurred_at desc,id);
create index audit_events_scope_recent on sv_private.audit_events(scope,occurred_at desc,id);
alter table sv_private.platform_staff enable row level security;
alter table sv_private.audit_events enable row level security;
revoke all on sv_private.platform_staff,sv_private.audit_events from public,anon,authenticated,service_role;

-- Suspension blocks access at the database boundary, independent of the web UI.
create or replace function sv_private.my_role(p_org uuid)
returns text language sql stable security definer set search_path = '' as $$
  select m.role from public.organization_members m
  join auth.users u on u.id=m.user_id
  join public.organizations o on o.id=m.organization_id
  where m.organization_id=p_org and m.user_id=auth.uid() and m.status='active'
    and u.email_confirmed_at is not null and u.email is not null and o.status='active'
$$;
create function sv_private.staff_role()
returns text language sql stable security definer set search_path = '' as $$
  select s.role from sv_private.platform_staff s join auth.users u on u.id=s.user_id
  where s.user_id=auth.uid() and s.status='active' and u.email_confirmed_at is not null and u.email is not null
$$;
revoke all on function sv_private.staff_role() from public,anon,authenticated,service_role;
create function public.my_staff_role()
returns text language sql stable security definer set search_path = '' as $$ select sv_private.staff_role() $$;
revoke all on function public.my_staff_role() from public,anon,authenticated,service_role;
grant execute on function public.my_staff_role() to authenticated;

-- Audit metadata is explicitly allowlisted; no row snapshots, emails, tokens, or hashes.
-- Failure to record the event rolls back the original mutation.
create function sv_private.record_audit_change()
returns trigger language plpgsql security definer set search_path = '' as $$
declare old_row jsonb; new_row jsonb; r jsonb; v_org uuid; v_scope text:='tenant';
  v_id text; v_details jsonb:='{}'::jsonb;
begin
  if TG_OP<>'INSERT' then old_row:=to_jsonb(OLD); end if;
  if TG_OP<>'DELETE' then new_row:=to_jsonb(NEW); end if;
  if TG_OP='UPDATE' and old_row=new_row then return NEW; end if;
  r:=coalesce(new_row,old_row);
  if TG_TABLE_NAME='organizations' then
    v_org:=(r->>'id')::uuid; v_id:=r->>'id';
    if TG_OP='INSERT' or (old_row->>'status') is distinct from (new_row->>'status')
      or (old_row->>'plan_code') is distinct from (new_row->>'plan_code') then
      v_scope:='platform';
      v_details:=jsonb_build_object('status',r->>'status','plan',r->>'plan_code',
        'previous_status',old_row->>'status','previous_plan',old_row->>'plan_code');
    end if;
  elsif TG_TABLE_NAME='platform_staff' then
    v_scope:='platform'; v_id:=r->>'user_id';
    v_details:=jsonb_build_object('role',r->>'role','status',r->>'status',
      'previous_role',old_row->>'role','previous_status',old_row->>'status');
  else
    v_org:=(r->>'organization_id')::uuid;
    case TG_TABLE_NAME
      when 'organization_members' then
        v_id:=r->>'user_id';
        v_details:=jsonb_build_object('role',r->>'role','status',r->>'status',
          'previous_role',old_row->>'role','previous_status',old_row->>'status');
      when 'organization_modules' then
        v_id:=r->>'module_key';
        v_details:=jsonb_build_object('enabled',r->'enabled','previous_enabled',old_row->'enabled');
      when 'site_assignments' then
        v_id:=r->>'site_id';
        v_details:=jsonb_build_object('user_id',r->>'user_id');
      when 'organization_invitations' then
        v_id:=r->>'id';
        v_details:=jsonb_build_object('role',r->>'role','accepted',r->>'accepted_at' is not null,
          'revoked',r->>'revoked_at' is not null);
      when 'clients','sites','posts' then v_id:=r->>'id';
      else raise exception 'Unknown audited entity';
    end case;
  end if;
  insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
    values(v_org,v_scope,auth.uid(),lower(TG_OP),TG_TABLE_NAME,v_id,jsonb_strip_nulls(v_details));
  if TG_OP='DELETE' then return OLD; end if;
  return NEW;
end $$;
revoke all on function sv_private.record_audit_change() from public,anon,authenticated,service_role;
create trigger audit_organizations after insert or update on public.organizations for each row execute function sv_private.record_audit_change();
create trigger audit_members after insert or update on public.organization_members for each row execute function sv_private.record_audit_change();
create trigger audit_clients after insert or update on public.clients for each row execute function sv_private.record_audit_change();
create trigger audit_sites after insert or update on public.sites for each row execute function sv_private.record_audit_change();
create trigger audit_posts after insert or update on public.posts for each row execute function sv_private.record_audit_change();
create trigger audit_assignments after insert or delete on public.site_assignments for each row execute function sv_private.record_audit_change();
create trigger audit_modules after insert or update on public.organization_modules for each row execute function sv_private.record_audit_change();
create trigger audit_invitations after insert or update on sv_private.organization_invitations for each row execute function sv_private.record_audit_change();
create trigger audit_staff after insert or update on sv_private.platform_staff for each row execute function sv_private.record_audit_change();

-- One-time bootstrap, only in a trusted service shell, not via a web route.
create function public.bootstrap_platform_staff(p_user_id uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
begin
  perform pg_catalog.pg_advisory_xact_lock(876203,1);
  if not exists(select 1 from auth.users u where u.id=p_user_id and u.email is not null and u.email_confirmed_at is not null) then
    raise exception 'Verified staff account required' using errcode='22023';
  end if;
  if exists(select 1 from sv_private.platform_staff) then
    if exists(select 1 from sv_private.platform_staff s where s.user_id=p_user_id and s.role='superadmin' and s.status='active') then
      return p_user_id;
    end if;
    raise exception 'Staff already initialized' using errcode='42501';
  end if;
  insert into sv_private.platform_staff(user_id,role) values(p_user_id,'superadmin');
  return p_user_id;
end $$;
revoke all on function public.bootstrap_platform_staff(uuid) from public,anon,authenticated,service_role;
grant execute on function public.bootstrap_platform_staff(uuid) to service_role;

create function public.staff_list_members()
returns table(user_id uuid,email text,role text,status text)
language plpgsql stable security definer set search_path = '' as $$
begin
  if sv_private.staff_role() is distinct from 'superadmin' then raise exception 'Forbidden' using errcode='42501'; end if;
  return query select s.user_id,u.email::text,s.role,s.status from sv_private.platform_staff s join auth.users u on u.id=s.user_id
    order by s.created_at,s.user_id limit 100;
end $$;
revoke all on function public.staff_list_members() from public,anon,authenticated,service_role;
grant execute on function public.staff_list_members() to authenticated;

-- Elevation and suspension are explicit, serialized, and audited.
create function public.staff_set_member(p_email text,p_role text,p_status text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_user uuid; v_confirmed timestamptz;
begin
  perform pg_catalog.pg_advisory_xact_lock(876203,1);
  if sv_private.staff_role() is distinct from 'superadmin' then raise exception 'Forbidden' using errcode='42501'; end if;
  if p_role is null or p_role not in ('superadmin','platform_admin','support') or p_status is null
      or p_status not in ('active','suspended') then raise exception 'Invalid staff role or status' using errcode='22023'; end if;
  select u.id,u.email_confirmed_at into v_user,v_confirmed from auth.users u where lower(btrim(u.email))=lower(btrim(p_email));
  if not found or exists(select 1 from auth.users u where lower(btrim(u.email))=lower(btrim(p_email)) and u.id<>v_user) or v_user=auth.uid() or (p_status='active' and v_confirmed is null)
      or (p_status='suspended' and not exists(select 1 from sv_private.platform_staff s where s.user_id=v_user)) then
    raise exception 'Staff account unavailable or cannot be changed' using errcode='22023';
  end if;
  insert into sv_private.platform_staff(user_id,role,status) values(v_user,p_role,p_status)
    on conflict(user_id) do update set role=excluded.role,status=excluded.status
    where (platform_staff.role,platform_staff.status) is distinct from (excluded.role,excluded.status);
  return v_user;
end $$;
revoke all on function public.staff_set_member(text,text,text) from public,anon,authenticated,service_role;
grant execute on function public.staff_set_member(text,text,text) to authenticated;

-- Staff can see commercial/administrative metadata only. No tenant membership is created.
create function public.staff_list_organizations()
returns table(organization_id uuid,name text,status text,plan_code text,member_count bigint,created_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  if sv_private.staff_role() is null then raise exception 'Forbidden' using errcode='42501'; end if;
  return query select o.id,o.name,o.status,o.plan_code,
    (select count(*) from public.organization_members m where m.organization_id=o.id and m.status='active'),o.created_at
    from public.organizations o order by o.created_at desc,o.id limit 200;
end $$;
revoke all on function public.staff_list_organizations() from public,anon,authenticated,service_role;
grant execute on function public.staff_list_organizations() to authenticated;

create function public.staff_provision_organization(p_approval_id uuid,p_name text,p_owner_email text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_user uuid;
begin
  if coalesce(sv_private.staff_role(),'') not in ('superadmin','platform_admin') then raise exception 'Forbidden' using errcode='42501'; end if;
  select u.id into v_user from auth.users u where lower(btrim(u.email))=lower(btrim(p_owner_email)) and u.email_confirmed_at is not null;
  if not found or exists(select 1 from auth.users u where lower(btrim(u.email))=lower(btrim(p_owner_email)) and u.id<>v_user) then raise exception 'Verified owner required' using errcode='22023'; end if;
  return public.provision_organization(p_approval_id,p_name,v_user);
end $$;
revoke all on function public.staff_provision_organization(uuid,text,text) from public,anon,authenticated,service_role;
grant execute on function public.staff_provision_organization(uuid,text,text) to authenticated;

create function public.staff_set_organization(p_org uuid,p_status text,p_plan text)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if coalesce(sv_private.staff_role(),'') not in ('superadmin','platform_admin') then raise exception 'Forbidden' using errcode='42501'; end if;
  if p_status is null or p_status not in ('active','suspended') or p_plan is null or p_plan not in ('pilot','standard')
    then raise exception 'Invalid organization status or plan' using errcode='22023'; end if;
  update public.organizations o set status=p_status,plan_code=p_plan where o.id=p_org;
  return found;
end $$;
revoke all on function public.staff_set_organization(uuid,text,text) from public,anon,authenticated,service_role;
grant execute on function public.staff_set_organization(uuid,text,text) to authenticated;

-- Closing the F01.02 direct-update path centralizes role changes under the owner.
drop policy membership_update on public.organization_members;
revoke update on public.organization_members from authenticated;
revoke update (role,status) on public.organization_members from authenticated;
create function public.list_organization_members(p_org uuid)
returns table(user_id uuid,email text,role text,status text,created_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not sv_private.has_role(p_org,array['owner','admin']) then raise exception 'Forbidden' using errcode='42501'; end if;
  return query select m.user_id,u.email::text,m.role,m.status,m.created_at from public.organization_members m
    join auth.users u on u.id=m.user_id where m.organization_id=p_org order by m.created_at,m.user_id limit 500;
end $$;
revoke all on function public.list_organization_members(uuid) from public,anon,authenticated,service_role;
grant execute on function public.list_organization_members(uuid) to authenticated;

create function public.update_organization_member(p_org uuid,p_user uuid,p_role text,p_status text)
returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if not sv_private.has_role(p_org,array['owner']) then raise exception 'Forbidden' using errcode='42501'; end if;
  if p_user is null or p_user=auth.uid() or p_role is null or p_role not in ('admin','operations','auditor','supervisor','monitor','guard','hr')
    or p_status is null or p_status not in ('active','suspended') then raise exception 'Invalid membership change' using errcode='22023'; end if;
  update public.organization_members m set role=p_role,status=p_status
    where m.organization_id=p_org and m.user_id=p_user and m.role<>'owner';
  return found;
end $$;
revoke all on function public.update_organization_member(uuid,uuid,text,text) from public,anon,authenticated,service_role;
grant execute on function public.update_organization_member(uuid,uuid,text,text) to authenticated;

create function sv_private.assignable_member(p_org uuid,p_user uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select sv_private.has_role(p_org,array['owner','admin']) and exists(select 1 from public.organization_members m where m.organization_id=p_org and m.user_id=p_user
    and m.status='active' and m.role in ('supervisor','monitor','guard'))
$$;
revoke all on function sv_private.assignable_member(uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function sv_private.assignable_member(uuid,uuid) to authenticated;
drop policy assignment_insert on public.site_assignments;
create policy assignment_insert on public.site_assignments for insert to authenticated
  with check (sv_private.has_role(organization_id,array['owner','admin']) and sv_private.assignable_member(organization_id,user_id));

-- A suspended company cannot gain members by redeeming an already-issued invitation.
create or replace function public.accept_organization_invitation(p_code text)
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
    or not exists(select 1 from public.organization_members m join public.organizations o on o.id=m.organization_id
       where m.organization_id=v_invite.organization_id and m.user_id=v_invite.created_by and m.role='owner'
       and m.status='active' and o.status='active') then
    raise exception 'Invitation unavailable' using errcode='22023';
  end if;
  insert into public.organization_members(organization_id,user_id,role) values(v_invite.organization_id,auth.uid(),v_invite.role)
    on conflict(organization_id,user_id) do nothing;
  if not found then raise exception 'Invitation unavailable' using errcode='22023'; end if;
  update sv_private.organization_invitations set accepted_at=now(),accepted_by=auth.uid() where id=v_invite.id;
  return v_invite.organization_id;
end $$;

-- Audit readers are scoped: Staff sees platform actions only, tenant owner/admin/auditor sees its own company.
create function public.list_organization_audit(p_org uuid)
returns table(id uuid,organization_id uuid,scope text,actor_user_id uuid,action text,entity_type text,entity_id text,details jsonb,occurred_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not sv_private.has_role(p_org,array['owner','admin','auditor']) then raise exception 'Forbidden' using errcode='42501'; end if;
  return query select a.id,a.organization_id,a.scope,a.actor_user_id,a.action,a.entity_type,a.entity_id,a.details,a.occurred_at
    from sv_private.audit_events a where a.organization_id=p_org order by a.occurred_at desc,a.id desc limit 100;
end $$;
revoke all on function public.list_organization_audit(uuid) from public,anon,authenticated,service_role;
grant execute on function public.list_organization_audit(uuid) to authenticated;

create function public.staff_list_audit()
returns table(id uuid,organization_id uuid,scope text,actor_user_id uuid,action text,entity_type text,entity_id text,details jsonb,occurred_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  if coalesce(sv_private.staff_role(),'') not in ('superadmin','platform_admin') then raise exception 'Forbidden' using errcode='42501'; end if;
  return query select a.id,a.organization_id,a.scope,a.actor_user_id,a.action,a.entity_type,a.entity_id,a.details,a.occurred_at
    from sv_private.audit_events a where a.scope='platform' order by a.occurred_at desc,a.id desc limit 100;
end $$;
revoke all on function public.staff_list_audit() from public,anon,authenticated,service_role;
grant execute on function public.staff_list_audit() to authenticated;

commit;
