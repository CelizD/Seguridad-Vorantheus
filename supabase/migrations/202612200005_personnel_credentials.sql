-- F02.02: tenant-scoped personnel, private photos and revocable identification cards.
begin;
create table sv_private.personnel_profiles (
  organization_id uuid not null,
  user_id uuid not null,
  employee_number text not null check (employee_number ~ '^[A-Z0-9-]{1,32}$'),
  display_name text not null check (char_length(btrim(display_name)) between 1 and 120),
  photo_path text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (organization_id,user_id),
  unique (organization_id,employee_number),
  foreign key (organization_id,user_id) references public.organization_members(organization_id,user_id)
);
alter table public.posts add constraint posts_tenant_site_id_unique unique (organization_id,site_id,id);
create table sv_private.personnel_posts (
  organization_id uuid not null, user_id uuid not null, site_id uuid not null, post_id uuid not null,
  primary key (organization_id,user_id,post_id),
  foreign key (organization_id,user_id) references sv_private.personnel_profiles(organization_id,user_id),
  foreign key (organization_id,site_id,post_id) references public.posts(organization_id,site_id,id),
  foreign key (organization_id,site_id,user_id) references public.site_assignments(organization_id,site_id,user_id) on delete cascade
);
create table sv_private.personnel_credentials (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null, user_id uuid not null,
  code uuid not null unique default gen_random_uuid(),
  issued_at timestamptz not null default now(),
  expires_at timestamptz not null,
  revoked_at timestamptz,
  issued_by uuid not null,
  foreign key (organization_id,user_id) references sv_private.personnel_profiles(organization_id,user_id),
  check (expires_at>issued_at)
);
create unique index personnel_one_unrevoked_card on sv_private.personnel_credentials(organization_id,user_id) where revoked_at is null;
alter table sv_private.personnel_profiles enable row level security;
alter table sv_private.personnel_posts enable row level security;
alter table sv_private.personnel_credentials enable row level security;
revoke all on sv_private.personnel_profiles,sv_private.personnel_posts,sv_private.personnel_credentials from public,anon,authenticated,service_role;

create function sv_private.personnel_admin(p_org uuid) returns boolean
language sql stable security definer set search_path='' as $$
  select sv_private.has_role(p_org,array['owner','admin'])
$$;
create function sv_private.personnel_active(p_org uuid,p_user uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.organization_members m join auth.users u on u.id=m.user_id
 join public.organizations o on o.id=m.organization_id where m.organization_id=p_org and m.user_id=p_user
 and m.role in ('guard','supervisor','monitor') and m.status='active' and o.status='active'
 and u.email_confirmed_at is not null and u.email is not null)
$$;
create function sv_private.personnel_shared_site(p_org uuid,p_user uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select sv_private.has_role(p_org,array['supervisor']) and exists(
 select 1 from public.site_assignments a join public.site_assignments b using(organization_id,site_id)
 where a.organization_id=p_org and a.user_id=auth.uid() and b.user_id=p_user)
$$;

create function public.list_personnel(p_org uuid)
returns table(user_id uuid,email text,role text,status text,employee_number text,display_name text,has_photo boolean,credential_status text,expires_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
begin
 if not sv_private.personnel_admin(p_org) then raise exception 'Forbidden' using errcode='42501'; end if;
 return query select m.user_id,u.email::text,m.role,m.status,p.employee_number,p.display_name,p.photo_path is not null,
 case when not sv_private.personnel_active(p_org,m.user_id) then 'inactive'
 when c.id is null then 'none' when c.revoked_at is not null then 'revoked'
 when c.expires_at<=now() then 'expired' else 'valid' end,c.expires_at
 from public.organization_members m join auth.users u on u.id=m.user_id
 left join sv_private.personnel_profiles p on p.organization_id=m.organization_id and p.user_id=m.user_id
 left join lateral (select x.* from sv_private.personnel_credentials x where x.organization_id=m.organization_id and x.user_id=m.user_id order by (x.revoked_at is null) desc,x.issued_at desc,x.id desc limit 1) c on true
 where m.organization_id=p_org and m.role in ('guard','supervisor','monitor') order by u.email;
end $$;

create function public.upsert_personnel_profile(p_org uuid,p_user uuid,p_number text,p_name text) returns void
language plpgsql security definer set search_path='' as $$
begin
 if not sv_private.personnel_admin(p_org) then raise exception 'Forbidden' using errcode='42501'; end if;
 perform 1 from public.organization_members m where m.organization_id=p_org and m.user_id=p_user and m.role in ('guard','supervisor','monitor') for update;
 if not found then raise exception 'Invalid personnel' using errcode='22023'; end if;
 if p_number is null or upper(btrim(p_number)) !~ '^[A-Z0-9-]{1,32}$' or p_name is null or char_length(btrim(p_name)) not between 1 and 120 then raise exception 'Invalid profile' using errcode='22023'; end if;
 insert into sv_private.personnel_profiles(organization_id,user_id,employee_number,display_name)
 values(p_org,p_user,upper(btrim(p_number)),btrim(p_name))
 on conflict(organization_id,user_id) do update set employee_number=excluded.employee_number,display_name=excluded.display_name,updated_at=now();
end $$;

create function public.list_personnel_posts(p_org uuid)
returns table(user_id uuid,site_id uuid,post_id uuid)
language plpgsql stable security definer set search_path='' as $$
begin
 if not sv_private.personnel_admin(p_org) then raise exception 'Forbidden' using errcode='42501'; end if;
 return query select p.user_id,p.site_id,p.post_id from sv_private.personnel_posts p where p.organization_id=p_org;
end $$;
create function public.set_personnel_post(p_org uuid,p_user uuid,p_post uuid,p_enabled boolean) returns void
language plpgsql security definer set search_path='' as $$
declare v_site uuid;
begin
 if not sv_private.personnel_admin(p_org) then raise exception 'Forbidden' using errcode='42501'; end if;
 if p_enabled is null then raise exception 'Invalid assignment' using errcode='22023'; end if;
 if not p_enabled then
 delete from sv_private.personnel_posts where organization_id=p_org and user_id=p_user and post_id=p_post; return;
 end if;
 perform 1 from public.organization_members where organization_id=p_org and user_id=p_user for update;
 if not sv_private.personnel_active(p_org,p_user) then raise exception 'Inactive personnel' using errcode='22023'; end if;
 select site_id into v_site from public.posts where organization_id=p_org and id=p_post;
 if v_site is null or not exists(select 1 from public.site_assignments where organization_id=p_org and user_id=p_user and site_id=v_site) then raise exception 'Site assignment required' using errcode='22023'; end if;
 insert into sv_private.personnel_posts(organization_id,user_id,site_id,post_id) values(p_org,p_user,v_site,p_post) on conflict do nothing;
end $$;

create function public.issue_personnel_credential(p_org uuid,p_user uuid,p_days integer default 365) returns void
language plpgsql security definer set search_path='' as $$
begin
 if not sv_private.personnel_admin(p_org) then raise exception 'Forbidden' using errcode='42501'; end if;
 -- Serialize issuing with membership changes and other card mutations.
 perform 1 from public.organization_members where organization_id=p_org and user_id=p_user for update;
 if p_days is null or p_days not between 1 and 365 or not sv_private.personnel_active(p_org,p_user) or not exists(select 1 from sv_private.personnel_profiles where organization_id=p_org and user_id=p_user) then raise exception 'Invalid or inactive personnel' using errcode='22023'; end if;
 update sv_private.personnel_credentials set revoked_at=now() where organization_id=p_org and user_id=p_user and revoked_at is null;
 insert into sv_private.personnel_credentials(organization_id,user_id,expires_at,issued_by) values(p_org,p_user,now()+make_interval(days=>p_days),auth.uid());
end $$;
create function public.revoke_personnel_credential(p_org uuid,p_user uuid) returns void
language plpgsql security definer set search_path='' as $$
begin
 if not sv_private.personnel_admin(p_org) then raise exception 'Forbidden' using errcode='42501'; end if;
 perform 1 from public.organization_members where organization_id=p_org and user_id=p_user for update;
 update sv_private.personnel_credentials set revoked_at=now() where organization_id=p_org and user_id=p_user and revoked_at is null;
end $$;
create function sv_private.invalidate_personnel_credential() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if new.status<>'active' or new.role is distinct from old.role then
 update sv_private.personnel_credentials set revoked_at=now() where organization_id=new.organization_id and user_id=new.user_id and revoked_at is null;
 end if;
 if new.role not in ('guard','supervisor','monitor') then
 delete from sv_private.personnel_posts where organization_id=new.organization_id and user_id=new.user_id;
 end if;
 return new;
end $$;
create trigger personnel_member_changed after update of role,status on public.organization_members
for each row execute function sv_private.invalidate_personnel_credential();

create function public.get_personnel_card(p_org uuid,p_user uuid)
returns table(display_name text,employee_number text,role text,credential_status text,code uuid,expires_at timestamptz,has_photo boolean)
language plpgsql stable security definer set search_path='' as $$
begin
 if not (sv_private.personnel_admin(p_org) or (auth.uid()=p_user and sv_private.has_role(p_org,array['guard','supervisor','monitor']))) then raise exception 'Forbidden' using errcode='42501'; end if;
 return query select p.display_name,p.employee_number,m.role,
 case when not sv_private.personnel_active(p_org,p_user) then 'inactive'
 when c.id is null then 'none' when c.revoked_at is not null then 'revoked' when c.expires_at<=now() then 'expired' else 'valid' end,
 case when c.revoked_at is null and c.expires_at>now() and sv_private.personnel_active(p_org,p_user) then c.code end,
 c.expires_at,p.photo_path is not null
 from sv_private.personnel_profiles p join public.organization_members m using(organization_id,user_id)
 left join lateral(select x.* from sv_private.personnel_credentials x where x.organization_id=p_org and x.user_id=p_user order by (x.revoked_at is null) desc,x.issued_at desc,x.id desc limit 1) c on true
 where p.organization_id=p_org and p.user_id=p_user and m.role in ('guard','supervisor','monitor');
end $$;
create function public.verify_personnel_credential(p_org uuid,p_code uuid)
returns table(credential_status text,display_name text,employee_number text,role text,expires_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
begin
 if not sv_private.has_role(p_org,array['owner','admin','supervisor']) then raise exception 'Forbidden' using errcode='42501'; end if;
 return query select s.state,case when s.state='valid' then p.display_name end,case when s.state='valid' then p.employee_number end,
 case when s.state='valid' then m.role end,case when s.state='valid' then c.expires_at end
 from sv_private.personnel_credentials c join sv_private.personnel_profiles p using(organization_id,user_id)
 join public.organization_members m using(organization_id,user_id)
 cross join lateral(select case when c.revoked_at is not null then 'revoked' when c.expires_at<=now() then 'expired'
 when not sv_private.personnel_active(p_org,c.user_id) then 'inactive' else 'valid' end as state) s
 where c.organization_id=p_org and c.code=p_code and (sv_private.personnel_admin(p_org) or sv_private.personnel_shared_site(p_org,c.user_id));
end $$;

-- Private, immutable photo objects. Only validated UUID paths may be attached.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('personnel-photos','personnel-photos',false,524288,array['image/jpeg']);
create function sv_private.personnel_photo_path(p_org uuid,p_user uuid,p_path text) returns boolean
language sql immutable set search_path='' as $$
 select coalesce(p_path ~ ('^'||p_org::text||'/'||p_user::text||'/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.jpg$'),false)
$$;
create function sv_private.personnel_photo_access(p_path text,p_mode text) returns boolean
language plpgsql stable security definer set search_path='' as $$
declare v_org uuid; v_user uuid; v_link text;
begin
 if p_path is null or p_path !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.jpg$' then return false; end if;
 v_org:=split_part(p_path,'/',1)::uuid; v_user:=split_part(p_path,'/',2)::uuid;
 select photo_path into v_link from sv_private.personnel_profiles where organization_id=v_org and user_id=v_user;
 if not found then return false; end if;
 if sv_private.personnel_admin(v_org) then return case p_mode when 'read' then true when 'insert' then true when 'delete' then v_link is distinct from p_path else false end; end if;
 return p_mode='read' and v_user=auth.uid() and v_link=p_path and sv_private.has_role(v_org,array['guard','supervisor','monitor']);
end $$;
create policy personnel_photo_read on storage.objects for select to authenticated using(bucket_id='personnel-photos' and sv_private.personnel_photo_access(name,'read'));
create policy personnel_photo_insert on storage.objects for insert to authenticated with check(bucket_id='personnel-photos' and sv_private.personnel_photo_access(name,'insert'));
create policy personnel_photo_delete on storage.objects for delete to authenticated using(bucket_id='personnel-photos' and sv_private.personnel_photo_access(name,'delete'));
create function public.get_personnel_photo(p_org uuid,p_user uuid) returns text
language plpgsql stable security definer set search_path='' as $$
begin
 if not (sv_private.personnel_admin(p_org) or (auth.uid()=p_user and sv_private.has_role(p_org,array['guard','supervisor','monitor']))) then raise exception 'Forbidden' using errcode='42501'; end if;
 return (select photo_path from sv_private.personnel_profiles where organization_id=p_org and user_id=p_user);
end $$;
create function public.set_personnel_photo(p_org uuid,p_user uuid,p_expected text,p_path text) returns boolean
language plpgsql security definer set search_path='' as $$
begin
 if not sv_private.personnel_admin(p_org) then raise exception 'Forbidden' using errcode='42501'; end if;
 if p_path is not null and (not sv_private.personnel_photo_path(p_org,p_user,p_path) or not exists(select 1 from storage.objects where bucket_id='personnel-photos' and name=p_path)) then raise exception 'Invalid photo' using errcode='22023'; end if;
 update sv_private.personnel_profiles set photo_path=p_path,updated_at=now() where organization_id=p_org and user_id=p_user and photo_path is not distinct from p_expected;
 return found;
end $$;

create function sv_private.audit_personnel_change() returns trigger
language plpgsql security definer set search_path='' as $$
declare r jsonb; v_id text; v_details jsonb;
begin
 if tg_op='UPDATE' and old is not distinct from new then return new; end if;
 if tg_op='DELETE' then r:=to_jsonb(old); else r:=to_jsonb(new); end if;
 v_id:=coalesce(r->>'id',r->>'user_id');
 v_details:=jsonb_build_object('user_id',r->>'user_id');
 if tg_table_name='personnel_posts' then v_details:=v_details||jsonb_build_object('post_id',r->>'post_id','site_id',r->>'site_id'); end if;
 if tg_table_name='personnel_credentials' then v_details:=v_details||jsonb_build_object('revoked',r->>'revoked_at' is not null,'expires_at',r->>'expires_at'); end if;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values((r->>'organization_id')::uuid,'tenant',auth.uid(),lower(tg_op),tg_table_name,v_id,v_details);
 if tg_op='DELETE' then return old; end if; return new;
end $$;
create trigger personnel_profile_audit after insert or update or delete on sv_private.personnel_profiles for each row execute function sv_private.audit_personnel_change();
create trigger personnel_post_audit after insert or update or delete on sv_private.personnel_posts for each row execute function sv_private.audit_personnel_change();
create trigger personnel_credential_audit after insert or update or delete on sv_private.personnel_credentials for each row execute function sv_private.audit_personnel_change();

revoke all on function sv_private.personnel_admin(uuid),sv_private.personnel_active(uuid,uuid),sv_private.personnel_shared_site(uuid,uuid),sv_private.invalidate_personnel_credential(),sv_private.personnel_photo_path(uuid,uuid,text),sv_private.personnel_photo_access(text,text),sv_private.audit_personnel_change() from public,anon,authenticated,service_role;
grant execute on function sv_private.personnel_photo_access(text,text) to authenticated;
revoke all on function public.list_personnel(uuid),public.upsert_personnel_profile(uuid,uuid,text,text),public.list_personnel_posts(uuid),public.set_personnel_post(uuid,uuid,uuid,boolean),public.issue_personnel_credential(uuid,uuid,integer),public.revoke_personnel_credential(uuid,uuid),public.get_personnel_card(uuid,uuid),public.verify_personnel_credential(uuid,uuid),public.get_personnel_photo(uuid,uuid),public.set_personnel_photo(uuid,uuid,text,text) from public,anon,authenticated,service_role;
grant execute on function public.list_personnel(uuid),public.upsert_personnel_profile(uuid,uuid,text,text),public.list_personnel_posts(uuid),public.set_personnel_post(uuid,uuid,uuid,boolean),public.issue_personnel_credential(uuid,uuid,integer),public.revoke_personnel_credential(uuid,uuid),public.get_personnel_card(uuid,uuid),public.verify_personnel_credential(uuid,uuid),public.get_personnel_photo(uuid,uuid),public.set_personnel_photo(uuid,uuid,text,text) to authenticated;
commit;
