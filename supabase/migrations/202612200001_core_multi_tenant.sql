-- F01.01: organizations, fixed roles, site scope, optional module preferences.
begin;

create schema if not exists sv_private;
revoke all on schema sv_private from public, anon, authenticated;
grant usage on schema sv_private to authenticated;

create table public.organizations (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(btrim(name)) between 1 and 160),
  created_at timestamptz not null default now()
);
create table public.organization_members (
  organization_id uuid not null references public.organizations(id),
  user_id uuid not null references auth.users(id),
  role text not null check (role in ('owner','admin','operations','auditor','supervisor','monitor','guard','hr')),
  status text not null default 'active' check (status in ('active','suspended')),
  created_at timestamptz not null default now(),
  primary key (organization_id, user_id),
  check (role <> 'owner' or status = 'active')
);
create unique index organization_one_owner on public.organization_members(organization_id) where role = 'owner';
create index organization_members_by_user on public.organization_members(user_id, organization_id);
create table public.clients (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id),
  name text not null check (char_length(btrim(name)) between 1 and 160),
  created_at timestamptz not null default now(),
  unique (organization_id,id)
);
create table public.sites (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  client_id uuid not null,
  name text not null check (char_length(btrim(name)) between 1 and 160),
  created_at timestamptz not null default now(),
  unique (organization_id,id),
  foreign key (organization_id,client_id) references public.clients(organization_id,id)
);
create index sites_by_client on public.sites(organization_id, client_id);
create table public.posts (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null,
  site_id uuid not null,
  name text not null check (char_length(btrim(name)) between 1 and 160),
  created_at timestamptz not null default now(),
  foreign key (organization_id,site_id) references public.sites(organization_id,id)
);
create index posts_by_site on public.posts(organization_id,site_id);
create table public.site_assignments (
  organization_id uuid not null,
  site_id uuid not null,
  user_id uuid not null,
  primary key (organization_id, site_id, user_id),
  foreign key (organization_id,site_id) references public.sites(organization_id,id),
  foreign key (organization_id,user_id) references public.organization_members(organization_id,user_id)
);
create index site_assignments_by_user on public.site_assignments(organization_id,user_id);
create table public.organization_modules (
  organization_id uuid not null references public.organizations(id),
  module_key text not null check (module_key in ('visitors','monitoring','client_portal')),
  enabled boolean not null default true,
  primary key (organization_id,module_key)
);

-- These helpers read memberships as the migration owner, without RLS recursion.
-- All data is qualified; only the requesting user is ever considered.
create function sv_private.my_role(p_org uuid)
returns text language sql stable security definer set search_path = '' as $$
  select m.role from public.organization_members m
  where m.organization_id = p_org and m.user_id = auth.uid() and m.status = 'active'
$$;
create function sv_private.has_role(p_org uuid, p_roles text[])
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce(sv_private.my_role(p_org) = any(p_roles), false)
$$;
create function sv_private.can_read_site(p_org uuid, p_site uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select sv_private.has_role(p_org, array['owner','admin','operations','auditor'])
  or (sv_private.has_role(p_org,array['supervisor','monitor','guard']) and exists (
    select 1 from public.site_assignments a
    where a.organization_id = p_org and a.site_id = p_site and a.user_id = auth.uid()
  ))
$$;
create function sv_private.can_read_client(p_org uuid, p_client uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select sv_private.has_role(p_org, array['owner','admin','operations','auditor'])
  or exists (
    select 1 from public.sites s
    where s.organization_id = p_org and s.client_id = p_client
    and sv_private.can_read_site(p_org,s.id)
  )
$$;
revoke all on all functions in schema sv_private from public, anon, authenticated;
grant execute on function sv_private.my_role(uuid), sv_private.has_role(uuid,text[]),
  sv_private.can_read_site(uuid,uuid), sv_private.can_read_client(uuid,uuid) to authenticated;

alter table public.organizations enable row level security;
alter table public.organization_members enable row level security;
alter table public.clients enable row level security;
alter table public.sites enable row level security;
alter table public.posts enable row level security;
alter table public.site_assignments enable row level security;
alter table public.organization_modules enable row level security;

-- Explicit grants: do not rely on Supabase defaults.
revoke all on public.organizations, public.organization_members, public.clients, public.sites,
  public.posts, public.site_assignments, public.organization_modules from public, anon, authenticated;
grant select on public.organizations, public.organization_members, public.clients, public.sites,
  public.posts, public.site_assignments, public.organization_modules to authenticated;
grant update (name) on public.organizations to authenticated;
grant insert (organization_id,user_id,role,status), update (role,status)
  on public.organization_members to authenticated;
grant insert (organization_id,name), update (name) on public.clients to authenticated;
grant insert (organization_id,client_id,name), update (name) on public.sites to authenticated;
grant insert (organization_id,site_id,name), update (name) on public.posts to authenticated;
grant insert, delete on public.site_assignments to authenticated;
grant update (enabled) on public.organization_modules to authenticated;
grant all on public.organizations, public.organization_members, public.clients, public.sites,
  public.posts, public.site_assignments, public.organization_modules to service_role;

create policy organization_read on public.organizations for select to authenticated
  using (sv_private.my_role(id) is not null);
create policy organization_update on public.organizations for update to authenticated
  using (sv_private.has_role(id,array['owner']))
  with check (sv_private.has_role(id,array['owner']));

create policy membership_read on public.organization_members for select to authenticated
  using (sv_private.my_role(organization_id) is not null and (
    user_id = auth.uid() or sv_private.has_role(organization_id,array['owner','admin'])
  ));
create policy membership_insert on public.organization_members for insert to authenticated
  with check (sv_private.has_role(organization_id,array['owner']) and role <> 'owner');
create policy membership_update on public.organization_members for update to authenticated
  using (sv_private.has_role(organization_id,array['owner']) and role <> 'owner')
  with check (sv_private.has_role(organization_id,array['owner']) and role <> 'owner');

create policy client_read on public.clients for select to authenticated
  using (sv_private.can_read_client(organization_id,id));
create policy client_insert on public.clients for insert to authenticated
  with check (sv_private.has_role(organization_id,array['owner','admin']));
create policy client_update on public.clients for update to authenticated
  using (sv_private.has_role(organization_id,array['owner','admin']))
  with check (sv_private.has_role(organization_id,array['owner','admin']));

create policy site_read on public.sites for select to authenticated
  using (sv_private.can_read_site(organization_id,id));
create policy site_insert on public.sites for insert to authenticated
  with check (sv_private.has_role(organization_id,array['owner','admin']));
create policy site_update on public.sites for update to authenticated
  using (sv_private.has_role(organization_id,array['owner','admin']))
  with check (sv_private.has_role(organization_id,array['owner','admin']));

create policy post_read on public.posts for select to authenticated
  using (sv_private.can_read_site(organization_id,site_id));
create policy post_insert on public.posts for insert to authenticated
  with check (sv_private.has_role(organization_id,array['owner','admin']));
create policy post_update on public.posts for update to authenticated
  using (sv_private.has_role(organization_id,array['owner','admin']))
  with check (sv_private.has_role(organization_id,array['owner','admin']));

create policy assignment_read on public.site_assignments for select to authenticated
  using (sv_private.my_role(organization_id) is not null and (
    user_id = auth.uid() or sv_private.has_role(organization_id,array['owner','admin'])
  ));
create policy assignment_insert on public.site_assignments for insert to authenticated
  with check (sv_private.has_role(organization_id,array['owner','admin']));
create policy assignment_delete on public.site_assignments for delete to authenticated
  using (sv_private.has_role(organization_id,array['owner','admin']));

create policy module_read on public.organization_modules for select to authenticated
  using (sv_private.my_role(organization_id) is not null);
create policy module_update on public.organization_modules for update to authenticated
  using (sv_private.has_role(organization_id,array['owner']))
  with check (sv_private.has_role(organization_id,array['owner']));

-- Only trusted server code can create a tenant, with its owner and preferences in one transaction.
create function public.bootstrap_organization(p_name text, p_owner_user_id uuid)
returns uuid language plpgsql security invoker set search_path = '' as $$
declare v_org uuid;
begin
  insert into public.organizations(name) values (btrim(p_name)) returning id into v_org;
  insert into public.organization_members(organization_id,user_id,role)
    values (v_org,p_owner_user_id,'owner');
  insert into public.organization_modules(organization_id,module_key)
    select v_org, key from unnest(array['visitors','monitoring','client_portal']) as m(key);
  return v_org;
end;
$$;
revoke all on function public.bootstrap_organization(text,uuid) from public, anon, authenticated;
grant execute on function public.bootstrap_organization(text,uuid) to service_role;
commit;
