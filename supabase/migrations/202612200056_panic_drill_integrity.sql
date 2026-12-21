-- F13.05: database-level structural invariants in addition to RPC authorization.
begin;
lock table sv_private.panic_drill_events,sv_private.panic_drill_followups in share row exclusive mode;
-- Refuse to install on inconsistent history; never silently repair or erase it.
do $$
begin
 if exists(select 1 from sv_private.panic_drill_events e join sv_private.panic_drills d on d.organization_id=e.organization_id and d.id=e.drill_id
  left join sv_private.panic_drill_events a on a.organization_id=e.organization_id and a.drill_id=e.drill_id and a.kind='acknowledged'
  where e.actor_user_id=d.actor_user_id or e.recorded_at<d.recorded_at or (e.kind='closed' and (a.id is null or e.recorded_at<a.recorded_at)))
 or exists(select 1 from sv_private.panic_drill_followups f join sv_private.panic_drills d on d.organization_id=f.organization_id and d.id=f.drill_id
  join sv_private.panic_drill_events a on a.organization_id=f.organization_id and a.drill_id=f.drill_id and a.id=f.ack_event_id
  left join sv_private.panic_drill_followups r on r.organization_id=f.organization_id and r.drill_id=f.drill_id and r.id=f.request_event_id
  left join sv_private.panic_drill_events c on c.organization_id=f.organization_id and c.drill_id=f.drill_id and c.kind='closed'
  where f.actor_user_id=d.actor_user_id or f.recorded_at<a.recorded_at or (f.stage='reviewed' and (r.id is null or f.actor_user_id=r.actor_user_id or f.recorded_at<r.recorded_at)) or (c.id is not null and f.recorded_at>c.recorded_at))
 or exists(select 1 from sv_private.panic_drill_events c
  join sv_private.panic_drill_followups r on r.organization_id=c.organization_id and r.drill_id=c.drill_id and r.stage='requested'
  left join sv_private.panic_drill_followups v on v.organization_id=r.organization_id and v.drill_id=r.drill_id and v.stage='reviewed'
  where c.kind='closed' and (v.id is null or (v.detail='requires_followup' and c.outcome<>'needs_review')))
 then raise exception 'Existing simulation workflow integrity violation; review manually' using errcode='23514';end if;
end $$;

create function sv_private.guard_panic_drill_event_insert() returns trigger
language plpgsql set search_path='' as $$
declare d sv_private.panic_drills%rowtype;a sv_private.panic_drill_events%rowtype;req sv_private.panic_drill_followups%rowtype;rev sv_private.panic_drill_followups%rowtype;
begin
 select * into d from sv_private.panic_drills x where x.organization_id=new.organization_id and x.id=new.drill_id for update;
 if not found then return new;end if; -- scoped FK rejects absent/mismatched source
 if new.kind='closed' then
  select * into a from sv_private.panic_drill_events x where x.organization_id=new.organization_id and x.drill_id=new.drill_id and x.id=new.ack_event_id and x.kind='acknowledged';
  if not found then return new;end if; -- reciprocal scope enforced by FK
 end if;
 perform sv_private.bump_panic_drill_workflow(new.organization_id,new.drill_id);
 if new.actor_user_id=d.actor_user_id or new.recorded_at<d.recorded_at then raise exception 'Independent chronologically valid simulation event required' using errcode='23514';end if;
 if new.kind='closed' then
  if new.recorded_at<a.recorded_at then raise exception 'Closure predates recognition' using errcode='23514';end if;
  select * into req from sv_private.panic_drill_followups x where x.organization_id=new.organization_id and x.drill_id=new.drill_id and x.stage='requested';
  if found then
   select * into rev from sv_private.panic_drill_followups x where x.organization_id=new.organization_id and x.drill_id=new.drill_id and x.stage='reviewed';
   if not found or new.recorded_at<rev.recorded_at or (rev.detail='requires_followup' and new.outcome is distinct from 'needs_review') then raise exception 'Simulation followup blocks closure' using errcode='23514';end if;
  end if;
 end if;
 return new;
end $$;
create function sv_private.guard_panic_drill_followup_insert() returns trigger
language plpgsql set search_path='' as $$
declare d sv_private.panic_drills%rowtype;a sv_private.panic_drill_events%rowtype;req sv_private.panic_drill_followups%rowtype;
begin
 select * into d from sv_private.panic_drills x where x.organization_id=new.organization_id and x.id=new.drill_id for update;
 if not found then return new;end if;
 select * into a from sv_private.panic_drill_events x where x.organization_id=new.organization_id and x.drill_id=new.drill_id and x.id=new.ack_event_id and x.kind='acknowledged';
 if not found then return new;end if;
 if new.stage='reviewed' then
  select * into req from sv_private.panic_drill_followups x where x.organization_id=new.organization_id and x.drill_id=new.drill_id and x.id=new.request_event_id and x.stage='requested' and x.target=new.target;
  if not found then return new;end if; -- FK rejects invalid receipt
 end if;
 perform sv_private.bump_panic_drill_workflow(new.organization_id,new.drill_id);
 if new.actor_user_id=d.actor_user_id or new.recorded_at<a.recorded_at
 or (new.stage='reviewed' and (new.actor_user_id=req.actor_user_id or new.recorded_at<req.recorded_at))
 or exists(select 1 from sv_private.panic_drill_events x where x.organization_id=new.organization_id and x.drill_id=new.drill_id and x.kind='closed')
 then raise exception 'Invalid independent simulation followup' using errcode='23514';end if;
 return new;
end $$;
create trigger panic_drill_event_insert_integrity before insert on sv_private.panic_drill_events for each row execute function sv_private.guard_panic_drill_event_insert();
create trigger panic_drill_followup_insert_integrity before insert on sv_private.panic_drill_followups for each row execute function sv_private.guard_panic_drill_followup_insert();
revoke all on function sv_private.guard_panic_drill_event_insert(),sv_private.guard_panic_drill_followup_insert() from public,anon,authenticated,service_role;
commit;
