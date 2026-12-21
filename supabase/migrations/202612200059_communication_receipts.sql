-- F14.03: explicit self-acknowledgment, no delivery or inferred human reading.
begin;
create table sv_private.communication_read_receipts(
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null,site_id uuid not null,channel_id uuid not null,message_id uuid not null,
 reader_user_id uuid not null,reader_role text not null check(reader_role in ('owner','admin','supervisor','monitor','guard')),
 acknowledged_at timestamptz not null default clock_timestamp() check(isfinite(acknowledged_at)),
 unique(organization_id,site_id,channel_id,message_id,reader_user_id),
 foreign key(organization_id,site_id,channel_id,message_id) references sv_private.communication_messages(organization_id,site_id,channel_id,id)
);
alter table sv_private.communication_read_receipts enable row level security;
revoke all on sv_private.communication_read_receipts from public,anon,authenticated,service_role;
create function sv_private.guard_communication_receipt() returns trigger language plpgsql set search_path='' as $$
begin
 raise exception 'Immutable read receipt' using errcode='55000';
end $$;
create trigger communication_receipt_immutable before update or delete on sv_private.communication_read_receipts for each row execute function sv_private.guard_communication_receipt();
create function sv_private.check_communication_receipt() returns trigger language plpgsql set search_path='' as $$
declare m sv_private.communication_messages%rowtype;
begin
 select * into m from sv_private.communication_messages x where x.organization_id=new.organization_id and x.site_id=new.site_id and x.channel_id=new.channel_id and x.id=new.message_id;
 if not found then return new;end if; -- let composite FK reject invalid scope
 if new.reader_user_id=m.sender_user_id or new.acknowledged_at<m.sent_at then raise exception 'Invalid read receipt' using errcode='55000';end if;
 return new;
end $$;
create trigger communication_receipt_integrity before insert on sv_private.communication_read_receipts for each row execute function sv_private.check_communication_receipt();

create function sv_private.lock_communication_reader(p_org uuid,p_site uuid,p_channel uuid) returns text
language plpgsql set search_path='' as $$
declare v_role text;v_kind text;
begin
 select m.role into v_role from public.organization_members m where m.organization_id=p_org and m.user_id=auth.uid() and m.status='active' and m.role in ('owner','admin','supervisor','monitor','guard') for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organizations where id=p_org and status='active' for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organization_modules where organization_id=p_org and module_key='communication' and enabled for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.sites where organization_id=p_org and id=p_site for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if v_role not in ('owner','admin') then
  perform 1 from public.site_assignments where organization_id=p_org and site_id=p_site and user_id=auth.uid() for share;
  if not found then raise exception 'Forbidden' using errcode='42501';end if;
 end if;
 select c.channel_kind into v_kind from sv_private.communication_channels c where c.organization_id=p_org and c.site_id=p_site and c.id=p_channel and c.archived_at is null for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 return v_role;
end $$;
create or replace function sv_private.lock_communication_sender(p_org uuid,p_site uuid,p_channel uuid) returns text
language plpgsql set search_path='' as $$
declare v_role text;v_kind text;
begin
 v_role:=sv_private.lock_communication_reader(p_org,p_site,p_channel);
 select c.channel_kind into v_kind from sv_private.communication_channels c where c.organization_id=p_org and c.site_id=p_site and c.id=p_channel;
 if not found or not sv_private.communication_can_post(v_role,v_kind) then raise exception 'Forbidden' using errcode='42501';end if;
 return v_role;
end $$;
create function public.acknowledge_communication_read(p_org uuid,p_site uuid,p_channel uuid,p_message uuid,p_confirm boolean) returns jsonb
language plpgsql security definer set search_path='' as $$
declare v_role text;m sv_private.communication_messages%rowtype;r sv_private.communication_read_receipts%rowtype;
begin
 v_role:=sv_private.lock_communication_reader(p_org,p_site,p_channel);
 if p_confirm is distinct from true then raise exception 'Explicit acknowledgment required' using errcode='22023';end if;
 select * into m from sv_private.communication_messages x where x.organization_id=p_org and x.site_id=p_site and x.channel_id=p_channel and x.id=p_message;
 if not found or m.sender_user_id=auth.uid() then raise exception 'Forbidden' using errcode='42501';end if;
 select * into r from sv_private.communication_read_receipts x where x.organization_id=p_org and x.site_id=p_site and x.channel_id=p_channel and x.message_id=p_message and x.reader_user_id=auth.uid();
 if not found then
  insert into sv_private.communication_read_receipts(organization_id,site_id,channel_id,message_id,reader_user_id,reader_role)
  values(p_org,p_site,p_channel,p_message,auth.uid(),v_role)
  on conflict(organization_id,site_id,channel_id,message_id,reader_user_id) do nothing returning * into r;
  if found then
   insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
   values(p_org,'tenant',auth.uid(),'acknowledge_read','communication_read_receipt',r.id::text,jsonb_build_object('site_id',p_site,'channel_id',p_channel,'message_id',p_message,'reader_role',v_role));
  else
   select * into r from sv_private.communication_read_receipts x where x.organization_id=p_org and x.site_id=p_site and x.channel_id=p_channel and x.message_id=p_message and x.reader_user_id=auth.uid();
   if not found then raise exception 'Retry acknowledgment' using errcode='40001';end if;
  end if;
 end if;
 return jsonb_build_object('message_id',p_message,'acknowledged_at',r.acknowledged_at);
end $$;

-- Backwards-compatible thread RPC; this projection adds personal acknowledgment
-- and counts only for the sender or the tenant's managers. No receipt roster.
create function public.read_communication_inbox_thread(p_org uuid,p_site uuid,p_channel uuid,p_before uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare base jsonb;items jsonb;manager boolean;
begin
 base:=public.read_communication_thread(p_org,p_site,p_channel,p_before);
 manager:=sv_private.has_role(p_org,array['owner','admin']);
 select coalesce(jsonb_agg(j.item||jsonb_build_object(
 'acknowledged_at',(select r.acknowledged_at from sv_private.communication_read_receipts r where r.organization_id=p_org and r.site_id=p_site and r.channel_id=p_channel and r.message_id=(j.item->>'message_id')::uuid and r.reader_user_id=auth.uid()),
 'acknowledgment_count',case when manager or (j.item->>'mine')::boolean then (select count(*) from sv_private.communication_read_receipts r where r.organization_id=p_org and r.site_id=p_site and r.channel_id=p_channel and r.message_id=(j.item->>'message_id')::uuid) else null end
 ) order by j.ord),'[]'::jsonb) into items
 from jsonb_array_elements(base->'messages') with ordinality j(item,ord);
 return jsonb_set(base,'{messages}',items);
end $$;
-- Per-channel outstanding acknowledgment count, capped at 101 (100+).
-- Counts are relative to the current authenticated user, never a recipient roster.
create function public.list_communication_inbox(p_org uuid,p_site uuid,p_after text)
returns table(channel_id uuid,channel_code text,channel_kind text,created_at timestamptz,archived_at timestamptz,pending_count integer)
language plpgsql stable security definer set search_path='' as $$
begin
 return query select c.channel_id,c.channel_code,c.channel_kind,c.created_at,c.archived_at,
 case when c.archived_at is null then (select count(*)::integer from (
 select 1 from sv_private.communication_messages m where m.organization_id=p_org and m.site_id=p_site and m.channel_id=c.channel_id and m.sender_user_id<>auth.uid()
 and not exists(select 1 from sv_private.communication_read_receipts r where r.organization_id=p_org and r.site_id=p_site and r.channel_id=c.channel_id and r.message_id=m.id and r.reader_user_id=auth.uid())
 limit 101) pending) else null end
 from public.list_communication_channels(p_org,p_site,p_after) c order by c.channel_code;
end $$;
revoke all on function sv_private.guard_communication_receipt(),sv_private.check_communication_receipt(),sv_private.lock_communication_reader(uuid,uuid,uuid),sv_private.lock_communication_sender(uuid,uuid,uuid),public.acknowledge_communication_read(uuid,uuid,uuid,uuid,boolean),public.read_communication_inbox_thread(uuid,uuid,uuid,uuid),public.list_communication_inbox(uuid,uuid,text) from public,anon,authenticated,service_role;
grant execute on function public.acknowledge_communication_read(uuid,uuid,uuid,uuid,boolean),public.read_communication_inbox_thread(uuid,uuid,uuid,uuid),public.list_communication_inbox(uuid,uuid,text) to authenticated;
commit;
