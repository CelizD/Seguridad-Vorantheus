-- F14.05: structural workflow invariants, including stale snapshots.
begin;
lock table sv_private.communication_channels,sv_private.communication_messages,sv_private.communication_read_receipts in share row exclusive mode;
-- Fail closed on inconsistent existing history; no deletion or automatic repair.
do $$
begin
 if exists(select 1 from sv_private.communication_messages m join sv_private.communication_channels c on (c.organization_id,c.site_id,c.id)=(m.organization_id,m.site_id,m.channel_id)
 where m.sent_at<c.created_at or (c.archived_at is not null and m.sent_at>c.archived_at) or not sv_private.communication_can_post(m.sender_role,c.channel_kind))
 or exists(select 1 from sv_private.communication_read_receipts r
 join sv_private.communication_messages m on (m.organization_id,m.site_id,m.channel_id,m.id)=(r.organization_id,r.site_id,r.channel_id,r.message_id)
 join sv_private.communication_channels c on (c.organization_id,c.site_id,c.id)=(r.organization_id,r.site_id,r.channel_id)
 where r.reader_user_id=m.sender_user_id or r.acknowledged_at<m.sent_at or (c.archived_at is not null and r.acknowledged_at>c.archived_at))
 then raise exception 'Existing communication history inconsistent; review manually' using errcode='23514';end if;
end $$;
-- Internal version is not a count. It ensures that REPEATABLE READ archive
-- transactions cannot use a snapshot older than a committed message/receipt.
alter table sv_private.communication_channels add column workflow_version bigint not null default 0 check(workflow_version>=0);
create index communication_receipts_channel_time on sv_private.communication_read_receipts(organization_id,site_id,channel_id,acknowledged_at desc);

create or replace function sv_private.guard_communication_channel() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='DELETE' then raise exception 'Immutable channel' using errcode='55000';end if;
 if (new.id,new.organization_id,new.site_id,new.channel_code,new.channel_kind,new.created_at,new.created_by,new.request_id)
 is distinct from (old.id,old.organization_id,old.site_id,old.channel_code,old.channel_kind,old.created_at,old.created_by,old.request_id)
 or old.archived_at is not null then raise exception 'Immutable channel' using errcode='55000';end if;
 if new.workflow_version=old.workflow_version+1 and new.archived_at is null and new.archived_by is null then return new;end if;
 if new.workflow_version is distinct from old.workflow_version or new.archived_at is null or new.archived_by is null
 or exists(select 1 from sv_private.communication_messages m where m.organization_id=old.organization_id and m.site_id=old.site_id and m.channel_id=old.id and m.sent_at>new.archived_at)
 or exists(select 1 from sv_private.communication_read_receipts r where r.organization_id=old.organization_id and r.site_id=old.site_id and r.channel_id=old.id and r.acknowledged_at>new.archived_at)
 then raise exception 'Invalid channel archive' using errcode='55000';end if;
 return new;
end $$;
-- Writers take the channel lock up front, avoiding shared-to-exclusive upgrades.
-- The site reader preserves lock order and revalidates the actor's current scope.
create or replace function sv_private.lock_communication_reader(p_org uuid,p_site uuid,p_channel uuid) returns text
language plpgsql set search_path='' as $$
declare v_role text;
begin
 v_role:=sv_private.lock_communication_site_reader(p_org,p_site);
 perform 1 from sv_private.communication_channels c where c.organization_id=p_org and c.site_id=p_site and c.id=p_channel and c.archived_at is null for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 return v_role;
end $$;
create function sv_private.check_communication_message() returns trigger language plpgsql set search_path='' as $$
declare c sv_private.communication_channels%rowtype;
begin
 select * into c from sv_private.communication_channels x where x.organization_id=new.organization_id and x.site_id=new.site_id and x.id=new.channel_id for update;
 if not found then return new;end if; -- scoped FK rejects missing/mismatched channel
 if c.archived_at is not null or new.sent_at<c.created_at or not sv_private.communication_can_post(new.sender_role,c.channel_kind)
 then raise exception 'Invalid channel message' using errcode='55000';end if;
 update sv_private.communication_channels set workflow_version=workflow_version+1 where id=c.id;
 return new;
end $$;
create trigger communication_message_integrity before insert on sv_private.communication_messages for each row execute function sv_private.check_communication_message();
create or replace function sv_private.check_communication_receipt() returns trigger language plpgsql set search_path='' as $$
declare c sv_private.communication_channels%rowtype;m sv_private.communication_messages%rowtype;
begin
 select * into c from sv_private.communication_channels x where x.organization_id=new.organization_id and x.site_id=new.site_id and x.id=new.channel_id for update;
 if not found then return new;end if;
 select * into m from sv_private.communication_messages x where x.organization_id=new.organization_id and x.site_id=new.site_id and x.channel_id=new.channel_id and x.id=new.message_id;
 if not found then return new;end if; -- scoped FK rejects invalid receipt
 if c.archived_at is not null or new.reader_user_id=m.sender_user_id or new.acknowledged_at<m.sent_at
 then raise exception 'Invalid read receipt' using errcode='55000';end if;
 update sv_private.communication_channels set workflow_version=workflow_version+1 where id=c.id;
 return new;
end $$;
revoke all on function sv_private.check_communication_message(),sv_private.check_communication_receipt(),sv_private.guard_communication_channel(),sv_private.lock_communication_reader(uuid,uuid,uuid) from public,anon,authenticated,service_role;
commit;
