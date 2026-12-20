-- F02.01: diagnostic connectivity receipt, not attendance or proof of guard activity.
begin;
create table sv_private.guard_connectivity_checks (
  organization_id uuid not null,
  user_id uuid not null,
  client_id uuid not null,
  captured_at timestamptz not null,
  received_at timestamptz not null default clock_timestamp(),
  primary key(organization_id,user_id,client_id),
  foreign key(organization_id,user_id) references public.organization_members(organization_id,user_id)
);
alter table sv_private.guard_connectivity_checks enable row level security;
revoke all on sv_private.guard_connectivity_checks from public,anon,authenticated,service_role;

-- Receipt replay is idempotent in the exact user and company scope.
-- The client timestamp is diagnostic and is never proof of attendance.
create function public.submit_guard_connectivity_check(p_org uuid,p_client_id uuid,p_captured_at timestamptz)
returns table(client_id uuid,organization_id uuid,user_id uuid,received_at timestamptz)
language plpgsql security definer set search_path = '' as $$
declare v_user uuid:=auth.uid(); v_existing sv_private.guard_connectivity_checks%rowtype;
begin
  if v_user is null or not sv_private.has_role(p_org,array['guard','supervisor']) then
    raise exception 'Forbidden' using errcode='42501';
  end if;
  if p_client_id is null or p_captured_at is null or not isfinite(p_captured_at) then
    raise exception 'Invalid diagnostic' using errcode='22023';
  end if;
  select c.* into v_existing from sv_private.guard_connectivity_checks c
    where c.organization_id=p_org and c.user_id=v_user and c.client_id=p_client_id;
  if not found then
    if p_captured_at < now()-interval '30 days' or p_captured_at > now()+interval '5 minutes' then
      raise exception 'Invalid diagnostic timestamp' using errcode='22023';
    end if;
    insert into sv_private.guard_connectivity_checks(organization_id,user_id,client_id,captured_at)
      values(p_org,v_user,p_client_id,p_captured_at) on conflict on constraint guard_connectivity_checks_pkey do nothing;
    select c.* into v_existing from sv_private.guard_connectivity_checks c
      where c.organization_id=p_org and c.user_id=v_user and c.client_id=p_client_id;
  end if;
  if v_existing.captured_at is distinct from p_captured_at then
    raise exception 'Diagnostic ID conflict' using errcode='22023';
  end if;
  return query select v_existing.client_id,v_existing.organization_id,v_existing.user_id,v_existing.received_at;
end $$;
revoke all on function public.submit_guard_connectivity_check(uuid,uuid,timestamptz) from public,anon,authenticated,service_role;
grant execute on function public.submit_guard_connectivity_check(uuid,uuid,timestamptz) to authenticated;
commit;
