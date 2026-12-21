-- F21.01: administrative sandbox prenomina periods only; no payroll, amounts or payments.
begin;
alter table public.organization_modules drop constraint organization_modules_module_key_check;
alter table public.organization_modules add constraint organization_modules_module_key_check
 check(module_key in ('visitors','monitoring','client_portal','equipment','supervision','forms','preregistration','vehicles','panic_drills','communication','automation','integrations','indicators','asset_goods','parcels','emergencies','prepayroll'));
insert into public.organization_modules(organization_id,module_key,enabled)
 select id,'prepayroll',false from public.organizations on conflict do nothing;
create function sv_private.seed_prepayroll_module() returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into public.organization_modules(organization_id,module_key,enabled) values(new.id,'prepayroll',false) on conflict do nothing;
 return new;
end $$;
create trigger organization_prepayroll_module after insert on public.organizations for each row execute function sv_private.seed_prepayroll_module();

create table sv_private.prepayroll_periods(
 id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id),
 starts_on date not null, ends_before date not null,
 created_at timestamptz not null default clock_timestamp() check(isfinite(created_at)),
 created_by uuid not null, request_id uuid not null,
 retired_at timestamptz, retired_by uuid,
 unique(organization_id,id), unique(organization_id,created_by,request_id),
 check(isfinite(starts_on) and isfinite(ends_before) and starts_on between date '2000-01-01' and date '2101-01-01' and ends_before between date '2000-01-01' and date '2101-01-01' and ends_before-starts_on between 1 and 31),
 check((retired_at is null)=(retired_by is null)),
 check(retired_at is null or (isfinite(retired_at) and retired_at>=created_at))
);
-- A physical unique key per calendar day prevents overlapping drafts even with concurrent snapshots.
create table sv_private.prepayroll_period_days(
 organization_id uuid not null, day_on date not null, period_id uuid not null,
 primary key(organization_id,day_on),
 foreign key(organization_id,period_id) references sv_private.prepayroll_periods(organization_id,id)
);
create index prepayroll_period_day_scope on sv_private.prepayroll_period_days(organization_id,period_id);
create index prepayroll_period_cursor on sv_private.prepayroll_periods(organization_id,id);
alter table sv_private.prepayroll_periods enable row level security;
alter table sv_private.prepayroll_period_days enable row level security;
revoke all on sv_private.prepayroll_periods,sv_private.prepayroll_period_days from public,anon,authenticated,service_role;
create function sv_private.guard_prepayroll_period() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='DELETE' then raise exception 'Immutable period' using errcode='55000';end if;
 if (new.id,new.organization_id,new.starts_on,new.ends_before,new.created_at,new.created_by,new.request_id)
 is distinct from (old.id,old.organization_id,old.starts_on,old.ends_before,old.created_at,old.created_by,old.request_id)
 or old.retired_at is not null or new.retired_at is null or new.retired_by is null then raise exception 'Immutable period' using errcode='55000';end if;
 return new;
end $$;
create trigger prepayroll_period_immutable before update or delete on sv_private.prepayroll_periods for each row execute function sv_private.guard_prepayroll_period();
create function sv_private.prepayroll_access(p_org uuid) returns boolean language sql stable set search_path='' as $$
 select sv_private.has_role(p_org,array['owner','admin'])
 and exists(select 1 from public.organizations o where o.id=p_org and o.status='active')
 and exists(select 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='prepayroll' and m.enabled)
$$;
create function sv_private.lock_prepayroll_manager(p_org uuid) returns void language plpgsql set search_path='' as $$
begin
 perform 1 from public.organization_members m where m.organization_id=p_org and m.user_id=auth.uid() and m.status='active' and m.role in ('owner','admin') for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organizations o where o.id=p_org and o.status='active' for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='prepayroll' and m.enabled for share;
 if not found or sv_private.prepayroll_access(p_org) is not true then raise exception 'Forbidden' using errcode='42501';end if;
end $$;
create function public.create_prepayroll_period(p_org uuid,p_start date,p_end date,p_request uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare r sv_private.prepayroll_periods%rowtype;
begin
 perform sv_private.lock_prepayroll_manager(p_org);
 if p_start is null or p_end is null or p_request is null or not isfinite(p_start) or not isfinite(p_end)
 or p_start not between date '2000-01-01' and date '2101-01-01' or p_end not between date '2000-01-01' and date '2101-01-01' then
  raise exception 'Invalid draft period' using errcode='22023';
 end if;
 if p_end-p_start not between 1 and 31 then raise exception 'Invalid draft duration' using errcode='22023';end if;
 select * into r from sv_private.prepayroll_periods x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
 if not found then
  insert into sv_private.prepayroll_periods(organization_id,starts_on,ends_before,created_by,request_id)
  values(p_org,p_start,p_end,auth.uid(),p_request) on conflict(organization_id,created_by,request_id) do nothing returning * into r;
  if found then
   insert into sv_private.prepayroll_period_days(organization_id,day_on,period_id)
   select p_org,p_start+n,r.id from generate_series(0,p_end-p_start-1) as g(n) order by n;
   insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
   values(p_org,'tenant',auth.uid(),'create','prepayroll_period',r.id::text,jsonb_build_object('starts_on',p_start,'ends_before',p_end));
   return r.id;
  end if;
  select * into r from sv_private.prepayroll_periods x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
 end if;
 if not found or (r.starts_on,r.ends_before) is distinct from (p_start,p_end) then raise exception 'Request conflict' using errcode='23505';end if;
 return r.id;
end $$;
create function public.retire_prepayroll_period(p_org uuid,p_period uuid) returns void
language plpgsql security definer set search_path='' as $$
declare r sv_private.prepayroll_periods%rowtype;
begin
 perform sv_private.lock_prepayroll_manager(p_org);
 select * into r from sv_private.prepayroll_periods x where x.organization_id=p_org and x.id=p_period for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if r.retired_at is not null then return;end if;
 update sv_private.prepayroll_periods set retired_at=greatest(clock_timestamp(),r.created_at),retired_by=auth.uid() where id=r.id;
 delete from sv_private.prepayroll_period_days where organization_id=p_org and period_id=r.id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'retire','prepayroll_period',r.id::text,jsonb_build_object('starts_on',r.starts_on,'ends_before',r.ends_before));
end $$;
create function public.list_prepayroll_periods(p_org uuid,p_after uuid,p_state text)
returns table(period_id uuid,starts_on date,ends_before date,created_at timestamptz,retired_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
begin
 if sv_private.prepayroll_access(p_org) is not true then raise exception 'Forbidden' using errcode='42501';end if;
 if p_state is null or p_state not in ('all','draft','retired') then raise exception 'Invalid filters' using errcode='22023';end if;
 return query select x.id,x.starts_on,x.ends_before,x.created_at,x.retired_at
 from sv_private.prepayroll_periods x where x.organization_id=p_org and (p_after is null or x.id>p_after)
 and (p_state='all' or (p_state='draft' and x.retired_at is null) or (p_state='retired' and x.retired_at is not null))
 order by x.id limit 51;
end $$;
revoke all on function sv_private.seed_prepayroll_module(),sv_private.guard_prepayroll_period(),sv_private.prepayroll_access(uuid),sv_private.lock_prepayroll_manager(uuid),
 public.create_prepayroll_period(uuid,date,date,uuid),public.retire_prepayroll_period(uuid,uuid),public.list_prepayroll_periods(uuid,uuid,text) from public,anon,authenticated,service_role;
grant execute on function public.create_prepayroll_period(uuid,date,date,uuid),public.retire_prepayroll_period(uuid,uuid),public.list_prepayroll_periods(uuid,uuid,text) to authenticated;
commit;
