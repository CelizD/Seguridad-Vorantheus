-- F21.03: immutable preliminary review; never calculates pay or creates payable hours.
begin;
create table sv_private.prepayroll_revisions(
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null, period_id uuid not null,
 revision integer not null check(revision>0),
 created_by uuid not null, request_id uuid not null,
 created_at timestamptz not null default clock_timestamp(),
 projection jsonb not null check(jsonb_typeof(projection)='array' and jsonb_array_length(projection)<=1000),
 blocker_count integer not null check(blocker_count>=0 and blocker_count<=jsonb_array_length(projection)),
 foreign key(organization_id,period_id) references sv_private.prepayroll_periods(organization_id,id),
 unique(organization_id,period_id,revision), unique(organization_id,id),
 unique(organization_id,created_by,request_id)
);
create table sv_private.prepayroll_decisions(
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null, revision_id uuid not null,
 step integer not null check(step in (1,2)),
 decision text not null check((step=1 and decision in ('reviewed','rejected')) or (step=2 and decision='authorized_preliminary')),
 actor_id uuid not null, request_id uuid not null,
 created_at timestamptz not null default clock_timestamp(),
 foreign key(organization_id,revision_id) references sv_private.prepayroll_revisions(organization_id,id),
 unique(organization_id,revision_id,step), unique(organization_id,actor_id,request_id)
);
-- A physical change to this row forces stale REPEATABLE READ transactions to abort.
create table sv_private.prepayroll_revision_fences(
 organization_id uuid not null,period_id uuid not null,epoch bigint not null check(epoch>0),
 primary key(organization_id,period_id),
 foreign key(organization_id,period_id) references sv_private.prepayroll_periods(organization_id,id)
);
alter table sv_private.prepayroll_revision_fences enable row level security;
revoke all on sv_private.prepayroll_revision_fences from public,anon,authenticated,service_role;
create function sv_private.bump_prepayroll_revision_fence(p_org uuid,p_period uuid) returns void
language sql set search_path='' as $fn$
 insert into sv_private.prepayroll_revision_fences as f(organization_id,period_id,epoch)
 values(p_org,p_period,1) on conflict(organization_id,period_id) do update set epoch=f.epoch+1
$fn$;
revoke all on function sv_private.bump_prepayroll_revision_fence(uuid,uuid) from public,anon,authenticated,service_role;

alter table sv_private.prepayroll_revisions enable row level security;
alter table sv_private.prepayroll_decisions enable row level security;
revoke all on sv_private.prepayroll_revisions,sv_private.prepayroll_decisions from public,anon,authenticated,service_role;
create function sv_private.prevent_prepayroll_history_edit() returns trigger
language plpgsql set search_path='' as $$
begin raise exception 'Immutable preliminary history' using errcode='55000';end $$;
create trigger prepayroll_revision_immutable before update or delete on sv_private.prepayroll_revisions
for each row execute function sv_private.prevent_prepayroll_history_edit();
create trigger prepayroll_decision_immutable before update or delete on sv_private.prepayroll_decisions
for each row execute function sv_private.prevent_prepayroll_history_edit();

-- STABLE pins every page to the same statement snapshot. Never silently truncate.
create function sv_private.prepayroll_projection(p_org uuid,p_period uuid) returns jsonb
language plpgsql stable set search_path='' as $$
declare v_cursor uuid;v_page jsonb;v_result jsonb:='[]'::jsonb;v_count integer;
begin
 loop
  select coalesce(jsonb_agg(to_jsonb(x) order by x.shift_id),'[]'::jsonb),count(*)::integer
  into v_page,v_count from public.list_prepayroll_consolidation(p_org,p_period,v_cursor) x;
  if jsonb_array_length(v_result)+v_count>1000 then raise exception 'Preliminary limit exceeded' using errcode='54000';end if;
  v_result:=v_result||v_page;
  exit when v_count<51;
  v_cursor:=(v_page->(v_count-1)->>'shift_id')::uuid;
 end loop;
 return v_result;
end $$;
create function sv_private.prepayroll_blockers(p_projection jsonb) returns integer
language sql immutable set search_path='' as $$
 select count(*)::integer from jsonb_array_elements(p_projection) x
 where x->>'state' not in ('confirmed','cancelled','replaced','absence_declared')
 or (x->>'has_pending_review')::boolean or (x->>'has_conflict')::boolean
 or (x->>'has_pending_substitution')::boolean
$$;

create function public.create_prepayroll_revision(p_org uuid,p_period uuid,p_request uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare r sv_private.prepayroll_revisions%rowtype;v_snapshot jsonb;v_version integer;v_blockers integer;
begin
 perform sv_private.lock_prepayroll_manager(p_org);
 perform 1 from sv_private.prepayroll_periods p where p.organization_id=p_org and p.id=p_period and p.retired_at is null for update;
 if not found then raise exception 'Forbidden period' using errcode='42501';end if;
 if p_request is null then raise exception 'Missing request' using errcode='22023';end if;
 select * into r from sv_private.prepayroll_revisions x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
 if found then
  if r.period_id<>p_period then raise exception 'Request conflict' using errcode='23505';end if;
  return r.id;
 end if;
 perform sv_private.bump_prepayroll_revision_fence(p_org,p_period);
 v_snapshot:=sv_private.prepayroll_projection(p_org,p_period);
 v_blockers:=sv_private.prepayroll_blockers(v_snapshot);
 select coalesce(max(x.revision),0)+1 into v_version from sv_private.prepayroll_revisions x where x.organization_id=p_org and x.period_id=p_period;
 insert into sv_private.prepayroll_revisions(organization_id,period_id,revision,created_by,request_id,projection,blocker_count)
 values(p_org,p_period,v_version,auth.uid(),p_request,v_snapshot,v_blockers) returning * into r;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'create','prepayroll_revision',r.id::text,jsonb_build_object('revision',v_version,'rows',jsonb_array_length(v_snapshot),'blockers',v_blockers));
 return r.id;
end $$;

-- Review by another administrator; authorization by a different person than the reviewer.
-- A newer revision supersedes the old version; replays return the original receipt only.
create function public.decide_prepayroll_revision(p_org uuid,p_period uuid,p_revision uuid,p_decision text,p_request uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare r sv_private.prepayroll_revisions%rowtype;d sv_private.prepayroll_decisions%rowtype;
 v_review sv_private.prepayroll_decisions%rowtype;v_period sv_private.prepayroll_periods%rowtype;v_step integer;
begin
 perform sv_private.lock_prepayroll_manager(p_org);
 select * into v_period from sv_private.prepayroll_periods p where p.organization_id=p_org and p.id=p_period and p.retired_at is null for update;
 if not found then raise exception 'Forbidden period' using errcode='42501';end if;
 if p_request is null or p_decision is null or p_decision not in ('reviewed','rejected','authorized_preliminary') then raise exception 'Invalid decision' using errcode='22023';end if;
 select * into r from sv_private.prepayroll_revisions x where x.organization_id=p_org and x.period_id=p_period and x.id=p_revision;
 if not found then raise exception 'Forbidden revision' using errcode='42501';end if;
 select * into d from sv_private.prepayroll_decisions x where x.organization_id=p_org and x.actor_id=auth.uid() and x.request_id=p_request;
 if found then
  if d.revision_id<>p_revision or d.decision<>p_decision then raise exception 'Request conflict' using errcode='23505';end if;
  return d.id;
 end if;
 perform sv_private.bump_prepayroll_revision_fence(p_org,p_period);
 if exists(select 1 from sv_private.prepayroll_revisions x where x.organization_id=p_org and x.period_id=p_period and x.revision>r.revision) then raise exception 'Superseded revision' using errcode='40001';end if;
 v_step:=case when p_decision='authorized_preliminary' then 2 else 1 end;
 if exists(select 1 from sv_private.prepayroll_decisions x where x.organization_id=p_org and x.revision_id=r.id and x.step=v_step) then raise exception 'Decision already recorded' using errcode='55000';end if;
 if v_step=1 then
  if r.created_by=auth.uid() then raise exception 'Independent review required' using errcode='42501';end if;
 else
  select * into v_review from sv_private.prepayroll_decisions x where x.organization_id=p_org and x.revision_id=r.id and x.step=1;
  if not found or v_review.decision<>'reviewed' then raise exception 'Review required' using errcode='55000';end if;
  if v_review.actor_id=auth.uid() then raise exception 'Independent authorization required' using errcode='42501';end if;
  perform 1 from public.organization_members x where x.organization_id=p_org and x.user_id=v_review.actor_id and x.status='active' and x.role in ('owner','admin') for share;
  if not found then raise exception 'Reviewer no longer authorized' using errcode='42501';end if;
 end if;
 if p_decision<>'rejected' then
  if r.blocker_count<>0 or jsonb_array_length(r.projection)=0 then raise exception 'Unresolved or empty projection' using errcode='55000';end if;
  -- Conservative UTC boundary: wait until the exclusive local end has elapsed everywhere.
  if statement_timestamp()<((v_period.ends_before+1)::timestamp at time zone 'UTC') then raise exception 'Period not elapsed' using errcode='55000';end if;
  if sv_private.prepayroll_projection(p_org,p_period) is distinct from r.projection then raise exception 'Projection changed; create new revision' using errcode='40001';end if;
 end if;
 insert into sv_private.prepayroll_decisions(organization_id,revision_id,step,decision,actor_id,request_id)
 values(p_org,r.id,v_step,p_decision,auth.uid(),p_request) returning * into d;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),p_decision,'prepayroll_revision',r.id::text,jsonb_build_object('revision',r.revision,'step',v_step));
 return d.id;
end $$;

-- Current revision only; history and reporting deliberately deferred to F21.04.
create function public.get_prepayroll_revision(p_org uuid,p_period uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare r sv_private.prepayroll_revisions%rowtype;v_state text;
begin
 if sv_private.prepayroll_access(p_org) is not true or not exists(select 1 from sv_private.prepayroll_periods p where p.organization_id=p_org and p.id=p_period and p.retired_at is null) then raise exception 'Forbidden period' using errcode='42501';end if;
 select * into r from sv_private.prepayroll_revisions x where x.organization_id=p_org and x.period_id=p_period order by x.revision desc limit 1;
 if not found then return null;end if;
 select x.decision into v_state from sv_private.prepayroll_decisions x where x.organization_id=p_org and x.revision_id=r.id order by x.step desc limit 1;
 return jsonb_build_object('revision_id',r.id,'revision',r.revision,'state',coalesce(v_state,'draft'),'row_count',jsonb_array_length(r.projection),'blocker_count',r.blocker_count,'created_at',r.created_at,'projection_current',sv_private.prepayroll_projection(p_org,p_period)=r.projection);
end $$;
create function public.list_prepayroll_revision_rows(p_org uuid,p_period uuid,p_revision uuid,p_after uuid default null) returns setof jsonb
language plpgsql stable security definer set search_path='' as $$
declare r sv_private.prepayroll_revisions%rowtype;
begin
 if sv_private.prepayroll_access(p_org) is not true or not exists(select 1 from sv_private.prepayroll_periods p where p.organization_id=p_org and p.id=p_period and p.retired_at is null) then raise exception 'Forbidden period' using errcode='42501';end if;
 select * into r from sv_private.prepayroll_revisions x where x.organization_id=p_org and x.period_id=p_period order by x.revision desc limit 1;
 if not found or r.id is distinct from p_revision then raise exception 'Forbidden revision' using errcode='42501';end if;
 return query select x.value from jsonb_array_elements(r.projection) x(value)
 where p_after is null or (x.value->>'shift_id')::uuid>p_after order by (x.value->>'shift_id')::uuid limit 51;
end $$;
revoke all on function sv_private.prevent_prepayroll_history_edit(),sv_private.prepayroll_projection(uuid,uuid),sv_private.prepayroll_blockers(jsonb),
 public.create_prepayroll_revision(uuid,uuid,uuid),public.decide_prepayroll_revision(uuid,uuid,uuid,text,uuid),
 public.get_prepayroll_revision(uuid,uuid),public.list_prepayroll_revision_rows(uuid,uuid,uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.create_prepayroll_revision(uuid,uuid,uuid),public.decide_prepayroll_revision(uuid,uuid,uuid,text,uuid),
 public.get_prepayroll_revision(uuid,uuid),public.list_prepayroll_revision_rows(uuid,uuid,uuid,uuid) to authenticated;
commit;
