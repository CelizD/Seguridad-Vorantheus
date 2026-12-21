-- F13.02: human acknowledgement and closure of training records only.
begin;
alter table sv_private.panic_drills add constraint panic_drill_tenant_key unique(organization_id,id);
create table sv_private.panic_drill_events(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,drill_id uuid not null,
 actor_user_id uuid not null,request_id uuid not null,
 kind text not null check(kind in ('acknowledged','closed')),
 outcome text,ack_event_id uuid,
 required_ack_kind text generated always as (case when kind='closed' then 'acknowledged'::text else null end) stored,
 recorded_at timestamptz not null default clock_timestamp() check(isfinite(recorded_at)),
 unique(organization_id,actor_user_id,request_id),unique(organization_id,drill_id,kind),unique(organization_id,drill_id,kind,id),
 foreign key(organization_id,drill_id) references sv_private.panic_drills(organization_id,id),
 foreign key(organization_id,actor_user_id) references public.organization_members(organization_id,user_id),
 foreign key(organization_id,drill_id,required_ack_kind,ack_event_id) references sv_private.panic_drill_events(organization_id,drill_id,kind,id),
 check((kind='acknowledged' and outcome is null and ack_event_id is null) or (kind='closed' and outcome is not null and outcome in ('completed','needs_review') and ack_event_id is not null))
);
alter table sv_private.panic_drill_events enable row level security;
revoke all on sv_private.panic_drill_events from public,anon,authenticated,service_role;
create trigger panic_drill_event_immutable before update or delete on sv_private.panic_drill_events for each row execute function sv_private.guard_panic_drill();

create function sv_private.panic_drill_queue_access(p_org uuid,p_site uuid) returns boolean
language sql stable set search_path='' as $$
 select sv_private.has_role(p_org,array['owner','admin','supervisor','monitor']) and sv_private.can_read_site(p_org,p_site)
 and exists(select 1 from public.organizations where id=p_org and status='active')
 and exists(select 1 from public.sites where organization_id=p_org and id=p_site)
 and exists(select 1 from public.organization_modules where organization_id=p_org and module_key='panic_drills' and enabled)
$$;
create function public.list_panic_drill_queue(p_org uuid,p_site uuid,p_status text,p_offset integer)
returns table(drill_id uuid,post_id uuid,status text,recorded_at timestamptz,acknowledged_at timestamptz,closed_at timestamptz,outcome text,can_manage boolean)
language plpgsql stable security definer set search_path='' as $$
begin
 if not sv_private.panic_drill_queue_access(p_org,p_site) then raise exception 'Forbidden drill queue' using errcode='42501';end if;
 if p_offset is null or p_offset not between 0 and 100000 or p_status is null or p_status not in ('all','pending','acknowledged','closed') then raise exception 'Invalid filter' using errcode='22023';end if;
 return query select d.id,d.post_id,case when c.id is not null then 'closed' when a.id is not null then 'acknowledged' else 'pending' end,
 d.recorded_at,a.recorded_at,c.recorded_at,c.outcome,d.actor_user_id<>auth.uid() and c.id is null
 from sv_private.panic_drills d
 left join sv_private.panic_drill_events a on a.organization_id=d.organization_id and a.drill_id=d.id and a.kind='acknowledged'
 left join sv_private.panic_drill_events c on c.organization_id=d.organization_id and c.drill_id=d.id and c.kind='closed'
 where d.organization_id=p_org and d.site_id=p_site
 and (p_status='all' or (p_status='pending' and a.id is null) or (p_status='acknowledged' and a.id is not null and c.id is null) or (p_status='closed' and c.id is not null))
 order by d.recorded_at desc,d.id offset p_offset limit 51;
end $$;

create function public.transition_panic_drill(p_org uuid,p_site uuid,p_drill uuid,p_request uuid,p_expected text,p_next text,p_outcome text,p_mode text,p_confirm boolean)
returns jsonb language plpgsql security definer set search_path='' as $$
declare d sv_private.panic_drills%rowtype;e sv_private.panic_drill_events%rowtype;a sv_private.panic_drill_events%rowtype;actor_role text;current_state text;t timestamptz;
begin
 if p_site is null or p_drill is null or p_request is null or p_mode is distinct from 'simulation' or p_confirm is distinct from true
 or p_expected is null or p_next is null or not ((p_expected='pending' and p_next='acknowledged' and p_outcome is null) or (p_expected='acknowledged' and p_next='closed' and p_outcome is not null and p_outcome in ('completed','needs_review')))
 then raise exception 'Invalid simulation transition' using errcode='22023';end if;
 -- Actor row serializes idempotency keys and protects against concurrent role revocation.
 select m.role into actor_role from public.organization_members m where m.organization_id=p_org and m.user_id=auth.uid() and m.status='active' and m.role in ('owner','admin','supervisor','monitor') for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organizations where id=p_org and status='active' for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organization_modules where organization_id=p_org and module_key='panic_drills' and enabled for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if actor_role in ('supervisor','monitor') then
  perform 1 from public.site_assignments x where x.organization_id=p_org and x.site_id=p_site and x.user_id=auth.uid() for key share;
  if not found then raise exception 'Forbidden' using errcode='42501';end if;
 end if;
 -- Source row is immutable but lockable; serialize competing handlers for one drill.
 select * into d from sv_private.panic_drills x where x.organization_id=p_org and x.site_id=p_site and x.id=p_drill for update;
 if not found or d.actor_user_id=auth.uid() or not sv_private.panic_drill_queue_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 select * into e from sv_private.panic_drill_events x where x.organization_id=p_org and x.actor_user_id=auth.uid() and x.request_id=p_request;
 if found then
  if e.drill_id<>d.id or e.kind<>p_next or e.outcome is distinct from p_outcome then raise exception 'Request conflict' using errcode='22023';end if;
 else
  select * into a from sv_private.panic_drill_events x where x.organization_id=p_org and x.drill_id=d.id and x.kind='acknowledged';
  current_state:=case when exists(select 1 from sv_private.panic_drill_events x where x.organization_id=p_org and x.drill_id=d.id and x.kind='closed') then 'closed' when a.id is not null then 'acknowledged' else 'pending' end;
  if current_state<>p_expected then raise exception 'Drill state changed' using errcode='55000';end if;
  t:=clock_timestamp();
  if t<d.recorded_at or (a.id is not null and t<a.recorded_at) then raise exception 'Invalid server clock' using errcode='55000';end if;
  insert into sv_private.panic_drill_events(organization_id,drill_id,actor_user_id,request_id,kind,outcome,ack_event_id,recorded_at)
  values(p_org,d.id,auth.uid(),p_request,p_next,p_outcome,case when p_next='closed' then a.id else null end,t) returning * into e;
  insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
  values(p_org,'tenant',auth.uid(),p_next,'panic_drill',d.id::text,jsonb_build_object('event_id',e.id,'site_id',d.site_id,'post_id',d.post_id,'mode','simulation','outcome',p_outcome));
 end if;
 return jsonb_build_object('event_id',e.id,'drill_id',d.id,'transition',e.kind,'outcome',e.outcome,'recorded_at',e.recorded_at,'mode','simulation','dispatch','not_supported');
end $$;
revoke all on function sv_private.panic_drill_queue_access(uuid,uuid),public.list_panic_drill_queue(uuid,uuid,text,integer),public.transition_panic_drill(uuid,uuid,uuid,uuid,text,text,text,text,boolean) from public,anon,authenticated,service_role;
grant execute on function public.list_panic_drill_queue(uuid,uuid,text,integer),public.transition_panic_drill(uuid,uuid,uuid,uuid,text,text,text,text,boolean) to authenticated;
commit;
