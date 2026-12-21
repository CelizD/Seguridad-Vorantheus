-- F07.01: constant, opt-in minimum staffing target per post; current snapshot only.
begin;
create table sv_private.coverage_targets (
 organization_id uuid not null, site_id uuid not null, post_id uuid not null,
 required_count integer not null check(required_count between 1 and 1000),
 updated_at timestamptz not null default clock_timestamp(),
 primary key(organization_id,site_id,post_id),
 foreign key(organization_id,site_id,post_id) references public.posts(organization_id,site_id,id)
);
alter table sv_private.coverage_targets enable row level security;
revoke all on sv_private.coverage_targets from public,anon,authenticated,service_role;

create function public.set_coverage_target(p_org uuid,p_site uuid,p_post uuid,p_required integer) returns void
language plpgsql security definer set search_path='' as $$
declare v_previous integer;
begin
 perform 1 from public.organization_members m where m.organization_id=p_org and m.user_id=auth.uid() for share;
 if not sv_private.has_role(p_org,array['owner','admin']) then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='monitoring' and m.enabled for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.posts p where p.organization_id=p_org and p.site_id=p_site and p.id=p_post for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if p_required is not null and p_required not between 1 and 1000 then raise exception 'Invalid required staffing' using errcode='22023';end if;
 select t.required_count into v_previous from sv_private.coverage_targets t where t.organization_id=p_org and t.site_id=p_site and t.post_id=p_post;
 if v_previous is not distinct from p_required then return;end if;
 if p_required is null then
  delete from sv_private.coverage_targets where organization_id=p_org and site_id=p_site and post_id=p_post;
 else
  insert into sv_private.coverage_targets(organization_id,site_id,post_id,required_count) values(p_org,p_site,p_post,p_required)
  on conflict(organization_id,site_id,post_id) do update set required_count=excluded.required_count,updated_at=clock_timestamp();
 end if;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),case when p_required is null then 'remove' else 'set' end,'coverage_target',p_post::text,
 jsonb_build_object('site_id',p_site,'previous_required',v_previous,'required',p_required));
end $$;
create function public.coverage_overview(p_org uuid,p_site uuid,p_offset integer)
returns table(post_id uuid,post_name text,as_of timestamptz,required_count integer,scheduled_now bigint,confirmed_now bigint,planned_gap bigint,confirmed_gap bigint)
language sql stable security definer set search_path='' as $$
 select m.post_id,m.post_name,m.as_of,t.required_count,m.scheduled_now,m.confirmed_on_shift,
 case when t.required_count is not null then greatest(t.required_count-m.scheduled_now,0) end,
 case when t.required_count is not null then greatest(t.required_count-m.confirmed_on_shift,0) end
 from public.monitoring_overview(p_org,p_site,p_offset) m
 left join sv_private.coverage_targets t on t.organization_id=p_org and t.site_id=p_site and t.post_id=m.post_id
 order by m.post_name,m.post_id
$$;
revoke all on function public.set_coverage_target(uuid,uuid,uuid,integer),public.coverage_overview(uuid,uuid,integer) from public,anon,authenticated,service_role;
grant execute on function public.set_coverage_target(uuid,uuid,uuid,integer),public.coverage_overview(uuid,uuid,integer) to authenticated;
commit;
