-- F21.05: defensive durable decision invariants and bounded freshness status.
begin;
alter table sv_private.prepayroll_revisions add constraint prepayroll_revision_finite_created check(isfinite(created_at));
alter table sv_private.prepayroll_decisions add constraint prepayroll_decision_finite_created check(isfinite(created_at));
alter table sv_private.prepayroll_revisions add constraint prepayroll_revision_blocker_integrity
 check(blocker_count=sv_private.prepayroll_blockers(projection));

-- The public decision RPC remains responsible for locks, source comparison,
-- replay detection and the atomic audit. This trigger is defense in depth:
-- even a mistaken internal INSERT cannot manufacture a structurally invalid decision.
create function sv_private.guard_prepayroll_decision_insert() returns trigger
language plpgsql set search_path='' as $$
declare r sv_private.prepayroll_revisions%rowtype;p sv_private.prepayroll_periods%rowtype;
 v_review sv_private.prepayroll_decisions%rowtype;
begin
 if new.actor_id is distinct from auth.uid() or sv_private.prepayroll_access(new.organization_id) is not true then
  raise exception 'Forbidden decision actor' using errcode='42501';
 end if;
 select * into r from sv_private.prepayroll_revisions x where (x.organization_id,x.id)=(new.organization_id,new.revision_id);
 if not found then raise exception 'Forbidden revision' using errcode='42501';end if;
 select * into p from sv_private.prepayroll_periods x where (x.organization_id,x.id)=(r.organization_id,r.period_id) and x.retired_at is null;
 if not found then raise exception 'Forbidden period' using errcode='42501';end if;
 if exists(select 1 from sv_private.prepayroll_revisions x
  where (x.organization_id,x.period_id)=(r.organization_id,r.period_id) and x.revision>r.revision) then
  raise exception 'Superseded revision' using errcode='40001';
 end if;
 if new.created_at<r.created_at then raise exception 'Invalid decision chronology' using errcode='55000';end if;
 if new.step=1 then
  if r.created_by=new.actor_id then raise exception 'Independent review required' using errcode='42501';end if;
 elsif new.step=2 then
  select * into v_review from sv_private.prepayroll_decisions x
  where (x.organization_id,x.revision_id,x.step)=(r.organization_id,r.id,1);
  if not found or v_review.decision<>'reviewed' or new.created_at<v_review.created_at then
   raise exception 'Valid review required' using errcode='55000';
  end if;
  if v_review.actor_id=new.actor_id then raise exception 'Independent authorization required' using errcode='42501';end if;
  if not exists(select 1 from public.organization_members x where x.organization_id=r.organization_id and x.user_id=v_review.actor_id and x.status='active' and x.role in ('owner','admin')) then
   raise exception 'Reviewer no longer authorized' using errcode='42501';
  end if;
 end if;
 if new.decision<>'rejected' and (r.blocker_count<>0 or jsonb_array_length(r.projection)=0
   or statement_timestamp()<((p.ends_before+1)::timestamp at time zone 'UTC')) then
  raise exception 'Unresolved or open preliminary period' using errcode='55000';
 end if;
 return new;
end $$;
create trigger prepayroll_decision_insert_guard before insert on sv_private.prepayroll_decisions
for each row execute function sv_private.guard_prepayroll_decision_insert();
revoke all on function sv_private.guard_prepayroll_decision_insert() from public,anon,authenticated,service_role;

-- Preserve the existing boolean contract, but do not turn a source growing past
-- the 1000-row guard into an unlabelled read failure or a false indication of freshness.
create or replace function public.get_prepayroll_revision(p_org uuid,p_period uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare r sv_private.prepayroll_revisions%rowtype;v_state text;v_source_status text;
begin
 if sv_private.prepayroll_access(p_org) is not true or not exists(select 1 from sv_private.prepayroll_periods p where p.organization_id=p_org and p.id=p_period and p.retired_at is null) then raise exception 'Forbidden period' using errcode='42501';end if;
 select * into r from sv_private.prepayroll_revisions x where x.organization_id=p_org and x.period_id=p_period order by x.revision desc limit 1;
 if not found then return null;end if;
 select x.decision into v_state from sv_private.prepayroll_decisions x where x.organization_id=p_org and x.revision_id=r.id order by x.step desc limit 1;
 begin
  v_source_status:=case when sv_private.prepayroll_projection(p_org,p_period)=r.projection then 'current' else 'changed' end;
 exception when program_limit_exceeded then
  v_source_status:='limit_exceeded';
 end;
 return jsonb_build_object('revision_id',r.id,'revision',r.revision,'state',coalesce(v_state,'draft'),'row_count',jsonb_array_length(r.projection),'blocker_count',r.blocker_count,'created_at',r.created_at,'projection_current',v_source_status='current','source_status',v_source_status);
end $$;
revoke all on function public.get_prepayroll_revision(uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.get_prepayroll_revision(uuid,uuid) to authenticated;
commit;
