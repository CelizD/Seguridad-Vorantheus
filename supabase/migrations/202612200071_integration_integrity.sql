-- F16.05: preserve chronological history and serialize archival against child insertions.
begin;
lock table sv_private.integration_drafts,sv_private.integration_site_mappings,sv_private.integration_asset_mappings,sv_private.integration_reconciliations in share row exclusive mode;
do $$
begin
 if exists(select 1 from sv_private.integration_site_mappings p join sv_private.integration_drafts d on (d.organization_id,d.site_id,d.id)=(p.organization_id,p.site_id,p.draft_id)
 where p.created_at<d.created_at or (d.archived_at is not null and p.created_at>d.archived_at))
 or exists(select 1 from sv_private.integration_asset_mappings a join sv_private.integration_site_mappings p on (p.organization_id,p.site_id,p.draft_id,p.id)=(a.organization_id,a.site_id,a.draft_id,a.site_mapping_id)
 join sv_private.integration_drafts d on (d.organization_id,d.site_id,d.id)=(a.organization_id,a.site_id,a.draft_id)
 where a.created_at<p.created_at or (d.archived_at is not null and a.created_at>d.archived_at))
 or exists(select 1 from sv_private.integration_reconciliations r join sv_private.integration_site_mappings p on (p.organization_id,p.site_id,p.draft_id,p.id)=(r.organization_id,r.site_id,r.draft_id,r.site_mapping_id)
 join sv_private.integration_drafts d on (d.organization_id,d.site_id,d.id)=(r.organization_id,r.site_id,r.draft_id)
 where r.evaluated_at<p.created_at or (d.archived_at is not null and r.evaluated_at>d.archived_at))
 then raise exception 'Integration integrity preflight failed; inspect history without destructive repair' using errcode='55000';end if;
end $$;
alter table sv_private.integration_drafts add column last_activity_at timestamptz;
alter table sv_private.integration_drafts disable trigger integration_draft_immutable;
update sv_private.integration_drafts d set last_activity_at=h.latest
from (select organization_id,site_id,draft_id,max(t) latest from (
 select organization_id,site_id,draft_id,created_at t from sv_private.integration_site_mappings union all
 select organization_id,site_id,draft_id,created_at from sv_private.integration_asset_mappings union all
 select organization_id,site_id,draft_id,evaluated_at from sv_private.integration_reconciliations
 ) events group by organization_id,site_id,draft_id) h
where (d.organization_id,d.site_id,d.id)=(h.organization_id,h.site_id,h.draft_id);
alter table sv_private.integration_drafts enable trigger integration_draft_immutable;
alter table sv_private.integration_drafts add constraint integration_draft_chronology check(last_activity_at is null or
 (isfinite(last_activity_at) and last_activity_at>=created_at and (archived_at is null or archived_at>=last_activity_at)));
create or replace function sv_private.guard_integration_draft() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='DELETE' then raise exception 'Immutable integration draft' using errcode='55000';end if;
 if tg_op='INSERT' then
  if new.last_activity_at is not null or new.archived_at is not null then raise exception 'Invalid initial state' using errcode='55000';end if;
  return new;
 end if;
 if (new.id,new.organization_id,new.site_id,new.integration_code,new.provider,new.purpose,new.mode,new.connection_state,new.created_at,new.created_by,new.request_id)
 is distinct from (old.id,old.organization_id,old.site_id,old.integration_code,old.provider,old.purpose,old.mode,old.connection_state,old.created_at,old.created_by,old.request_id)
 or old.archived_at is not null then raise exception 'Immutable integration draft' using errcode='55000';end if;
 if new.archived_at is null and new.archived_by is null and new.last_activity_at is not null
 and (old.last_activity_at is null or new.last_activity_at>=old.last_activity_at) and pg_trigger_depth()>1 then return new;end if;
 if new.archived_at is null or new.archived_by is null or new.last_activity_at is distinct from old.last_activity_at
 or (old.last_activity_at is not null and new.archived_at<old.last_activity_at) then raise exception 'Invalid archive or watermark' using errcode='55000';end if;
 return new;
end $$;
drop trigger integration_draft_immutable on sv_private.integration_drafts;
create trigger integration_draft_immutable before insert or update or delete on sv_private.integration_drafts for each row execute function sv_private.guard_integration_draft();

create function sv_private.check_integration_activity() returns trigger language plpgsql set search_path='' as $$
declare d sv_private.integration_drafts%rowtype;t timestamptz;plant_time timestamptz;
begin
 if tg_table_name='integration_reconciliations' then t:=new.evaluated_at;else t:=new.created_at;end if;
 select * into d from sv_private.integration_drafts x where (x.organization_id,x.site_id,x.id)=(new.organization_id,new.site_id,new.draft_id) for no key update;
 if not found or d.archived_at is not null or t<d.created_at then raise exception 'Invalid integration chronology' using errcode='55000';end if;
 if tg_table_name<>'integration_site_mappings' then
  select x.created_at into plant_time from sv_private.integration_site_mappings x where (x.organization_id,x.site_id,x.draft_id,x.id)=(new.organization_id,new.site_id,new.draft_id,new.site_mapping_id);
  if not found or t<plant_time then raise exception 'Invalid plant chronology' using errcode='55000';end if;
 end if;
 -- AFTER INSERT only: conflicts/replays do not advance the watermark; actual inserts always create a new draft row version.
 update sv_private.integration_drafts set last_activity_at=greatest(d.last_activity_at,t) where id=d.id;
 return new;
end $$;
create trigger integration_plant_integrity after insert on sv_private.integration_site_mappings for each row execute function sv_private.check_integration_activity();
create trigger integration_asset_integrity after insert on sv_private.integration_asset_mappings for each row execute function sv_private.check_integration_activity();
create trigger integration_reconciliation_integrity after insert on sv_private.integration_reconciliations for each row execute function sv_private.check_integration_activity();
revoke all on function sv_private.check_integration_activity() from public,anon,authenticated,service_role;
create or replace function public.archive_integration_draft(p_org uuid,p_site uuid,p_draft uuid) returns void
language plpgsql security definer set search_path='' as $$
declare r sv_private.integration_drafts%rowtype;
begin
 perform sv_private.lock_integration_owner(p_org,p_site);
 select * into r from sv_private.integration_drafts x where x.organization_id=p_org and x.site_id=p_site and x.id=p_draft for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if r.archived_at is not null then return;end if;
 update sv_private.integration_drafts set archived_at=greatest(clock_timestamp(),r.created_at,r.last_activity_at),archived_by=auth.uid() where id=r.id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'archive','integration_draft',r.id::text,jsonb_build_object('site_id',p_site,'provider','qss','mode','sandbox','connection_state','not_connected'));
end $$;
commit;
