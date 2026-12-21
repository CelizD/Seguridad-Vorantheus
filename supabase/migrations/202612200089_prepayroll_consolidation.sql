-- F21.02: read-only provisional consolidation; no wage, payable time or financial output.
begin;
-- Narrow lookups for review blockers and approved replacement of an original shift.
create index prepayroll_unresolved_operations on sv_private.attendance_operations(organization_id,shift_id,user_id)
 where status in ('pending_review','conflict');
create index prepayroll_approved_substitution on sv_private.shift_substitutions(organization_id,original_shift_id,original_user_id)
 where status='approved';

create function public.list_prepayroll_consolidation(p_org uuid,p_period uuid,p_after uuid default null)
returns table(shift_id uuid,worker_id uuid,site_id uuid,local_start_date date,
 planned_minutes integer,observed_minutes integer,state text,has_declared_absence boolean,
 has_pending_review boolean,has_conflict boolean,has_pending_substitution boolean,spans_period_end boolean)
language plpgsql stable security definer set search_path='' as $$
declare v_period sv_private.prepayroll_periods%rowtype;
begin
 if sv_private.prepayroll_access(p_org) is not true then raise exception 'Forbidden' using errcode='42501';end if;
 select * into v_period from sv_private.prepayroll_periods p
 where p.organization_id=p_org and p.id=p_period and p.retired_at is null;
 if not found then raise exception 'Forbidden period' using errcode='42501';end if;
 -- Assign the whole shift only to its local start date, not every calendar day it overlaps.
 -- UTC margin keeps the existing organization/time index usable for all allowed time zones.
 return query with page as materialized (
  select s.*,(s.starts_at at time zone s.time_zone)::date as local_day
  from sv_private.work_shifts s
  where s.organization_id=p_org and (p_after is null or s.id>p_after)
   and s.starts_at >= ((v_period.starts_on-1)::timestamp at time zone 'UTC')
   and s.starts_at < ((v_period.ends_before+1)::timestamp at time zone 'UTC')
   and (s.starts_at at time zone s.time_zone)::date>=v_period.starts_on
   and (s.starts_at at time zone s.time_zone)::date<v_period.ends_before
  order by s.id limit 51
 ), evidence as (
  select s.*,i.recorded_at as entry_at,o.recorded_at as exit_at,
   exists(select 1 from sv_private.shift_absences a where a.organization_id=s.organization_id and a.shift_id=s.id and a.user_id=s.user_id and a.withdrawn_at is null) as declared,
   exists(select 1 from sv_private.attendance_operations op where op.organization_id=s.organization_id and op.shift_id=s.id and op.user_id=s.user_id and op.status='pending_review') as pending,
   exists(select 1 from sv_private.attendance_operations op where op.organization_id=s.organization_id and op.shift_id=s.id and op.user_id=s.user_id and op.status='conflict') as conflict,
   exists(select 1 from sv_private.shift_substitutions sub where sub.organization_id=s.organization_id and sub.original_shift_id=s.id and sub.original_user_id=s.user_id and sub.status='approved') as replaced,
   exists(select 1 from sv_private.shift_substitutions sub where sub.organization_id=s.organization_id and sub.original_shift_id=s.id and sub.original_user_id=s.user_id and sub.status='pending') as substitution_pending,
   exists(select 1 from sv_private.shift_handovers h where h.organization_id=s.organization_id and (h.outgoing_shift_id=s.id or h.incoming_shift_id=s.id)) as handover_evidence
  from page s
  left join sv_private.attendance_events i on i.organization_id=s.organization_id and i.shift_id=s.id and i.user_id=s.user_id and i.kind='in'
  left join sv_private.attendance_events o on o.organization_id=s.organization_id and o.shift_id=s.id and o.user_id=s.user_id and o.kind='out'
 ), classified as (
  select e.*,
   case
    when (e.cancelled_at is not null or e.declared) and (e.entry_at is not null or e.exit_at is not null or e.pending or e.conflict) then 'inconsistent'
    when e.declared and e.handover_evidence then 'inconsistent'
    when e.replaced and e.cancelled_at is null then 'inconsistent'
    when e.cancelled_at is not null and e.replaced then 'replaced'
    when e.cancelled_at is not null then 'cancelled'
    when e.pending or e.conflict or e.substitution_pending then 'review_required'
    when e.declared then 'absence_declared'
    when e.entry_at is null and e.exit_at is not null then 'missing_entry'
    when (e.entry_at is not null and (not isfinite(e.entry_at) or e.entry_at>statement_timestamp()))
      or (e.exit_at is not null and (not isfinite(e.exit_at) or e.exit_at>statement_timestamp())) then 'inconsistent'
    when e.entry_at is not null and e.exit_at is not null then
      case when e.exit_at<=e.entry_at or e.exit_at-e.entry_at>interval '24 hours' then 'inconsistent' else 'confirmed' end
    when e.entry_at is not null then case when e.ends_at<=statement_timestamp() then 'missing_exit' else 'in_progress' end
    when e.ends_at<=statement_timestamp() then 'missing_both'
    when e.starts_at>statement_timestamp() then 'scheduled'
    else 'awaiting_entry'
   end as state_value
  from evidence e
 )
 select c.id,c.user_id,c.site_id,c.local_day,
  case when c.cancelled_at is null then floor(extract(epoch from c.ends_at-c.starts_at)/60)::integer else null end,
  case when c.state_value='confirmed' then floor(extract(epoch from c.exit_at-c.entry_at)/60)::integer else null end,
  c.state_value,c.declared,c.pending,c.conflict,c.substitution_pending,
  ((c.ends_at-interval '1 microsecond') at time zone c.time_zone)::date>=v_period.ends_before
 from classified c order by c.id;
end $$;
revoke all on function public.list_prepayroll_consolidation(uuid,uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.list_prepayroll_consolidation(uuid,uuid,uuid) to authenticated;
commit;
