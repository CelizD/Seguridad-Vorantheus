-- F15.05: fail-closed chronology, preservation, and stale-snapshot serialization.
begin;
lock table sv_private.automation_rules,sv_private.automation_simulations,sv_private.automation_reviews in share row exclusive mode;
do $$
begin
 if exists(select 1 from sv_private.automation_simulations x join sv_private.automation_rules r
 on (r.organization_id,r.site_id,r.id)=(x.organization_id,x.site_id,x.rule_id)
 where x.evaluated_at<r.created_at or (r.archived_at is not null and x.evaluated_at>r.archived_at))
 or exists(select 1 from sv_private.automation_reviews v join sv_private.automation_simulations x
 on (v.organization_id,v.site_id,v.rule_id,v.run_id)=(x.organization_id,x.site_id,x.rule_id,x.id) where v.reviewed_at<x.evaluated_at)
 then raise exception 'Automation integrity preflight failed; inspect history without destructive repair' using errcode='55000';end if;
end $$;
alter table sv_private.automation_rules add column last_evaluated_at timestamptz;
-- Preserve all existing receipts; backfill internal watermark only.
alter table sv_private.automation_rules disable trigger automation_rule_immutable;
update sv_private.automation_rules r set last_evaluated_at=q.latest
from (select organization_id,site_id,rule_id,max(evaluated_at) latest from sv_private.automation_simulations group by organization_id,site_id,rule_id) q
where (r.organization_id,r.site_id,r.id)=(q.organization_id,q.site_id,q.rule_id);
alter table sv_private.automation_rules enable trigger automation_rule_immutable;
alter table sv_private.automation_rules add constraint automation_rule_chronology check(last_evaluated_at is null or
 (isfinite(last_evaluated_at) and last_evaluated_at>=created_at and (archived_at is null or archived_at>=last_evaluated_at)));
create or replace function sv_private.guard_automation_rule() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='DELETE' then raise exception 'Immutable rule' using errcode='55000';end if;
 if tg_op='INSERT' then
  if new.last_evaluated_at is not null then raise exception 'Invalid initial watermark' using errcode='55000';end if;
  return new;
 end if;
 if (new.id,new.organization_id,new.site_id,new.rule_code,new.event_kind,new.threshold,new.action_kind,new.mode,new.created_at,new.created_by,new.request_id)
 is distinct from (old.id,old.organization_id,old.site_id,old.rule_code,old.event_kind,old.threshold,old.action_kind,old.mode,old.created_at,old.created_by,old.request_id)
 or old.archived_at is not null then raise exception 'Immutable rule' using errcode='55000';end if;
 if new.archived_at is null and new.archived_by is null and new.last_evaluated_at is not null
 and (old.last_evaluated_at is null or new.last_evaluated_at>=old.last_evaluated_at) and pg_trigger_depth()>1 then
  return new;
 end if;
 if new.archived_at is null or new.archived_by is null or new.last_evaluated_at is distinct from old.last_evaluated_at
 or (old.last_evaluated_at is not null and new.archived_at<old.last_evaluated_at) then raise exception 'Invalid archive or watermark' using errcode='55000';end if;
 return new;
end $$;
drop trigger automation_rule_immutable on sv_private.automation_rules;
create trigger automation_rule_immutable before insert or update or delete on sv_private.automation_rules for each row execute function sv_private.guard_automation_rule();
-- AFTER INSERT only: conflict/no-op inserts must not advance the watermark.
create function sv_private.check_automation_simulation() returns trigger language plpgsql set search_path='' as $$
declare r sv_private.automation_rules%rowtype;
begin
 select * into r from sv_private.automation_rules x where (x.organization_id,x.site_id,x.id)=(new.organization_id,new.site_id,new.rule_id) for no key update;
 if not found or r.archived_at is not null or new.evaluated_at<r.created_at then raise exception 'Invalid simulation chronology' using errcode='55000';end if;
 -- Even equal timestamps write a new row version, forcing stale writers to retry.
 update sv_private.automation_rules set last_evaluated_at=greatest(r.last_evaluated_at,new.evaluated_at) where id=r.id;
 return new;
end $$;
create trigger automation_simulation_integrity after insert on sv_private.automation_simulations for each row execute function sv_private.check_automation_simulation();
create function sv_private.check_automation_review() returns trigger language plpgsql set search_path='' as $$
declare t timestamptz;
begin
 select x.evaluated_at into t from sv_private.automation_simulations x where (x.organization_id,x.site_id,x.rule_id,x.id)=(new.organization_id,new.site_id,new.rule_id,new.run_id);
 if not found then raise exception 'Invalid simulation reference' using errcode='23503';end if;
 if new.reviewed_at<t then raise exception 'Invalid review chronology' using errcode='55000';end if;
 return new;
end $$;
create trigger automation_review_integrity after insert on sv_private.automation_reviews for each row execute function sv_private.check_automation_review();
create or replace function public.archive_automation_rule(p_org uuid,p_site uuid,p_rule uuid) returns void
language plpgsql security definer set search_path='' as $$
declare r sv_private.automation_rules%rowtype;
begin
 perform sv_private.lock_automation_manager(p_org,p_site);
 select * into r from sv_private.automation_rules x where x.organization_id=p_org and x.site_id=p_site and x.id=p_rule for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if r.archived_at is not null then return;end if;
 update sv_private.automation_rules set archived_at=greatest(clock_timestamp(),r.created_at,r.last_evaluated_at),archived_by=auth.uid() where id=r.id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'archive','automation_rule',r.id::text,jsonb_build_object('site_id',p_site,'mode','simulation'));
end $$;

revoke all on function sv_private.check_automation_simulation(),sv_private.check_automation_review() from public,anon,authenticated,service_role;
commit;
