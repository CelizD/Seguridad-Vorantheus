-- F14.02: immutable text messages, scoped by tenant/site/channel. No external delivery.
begin;
create table sv_private.communication_messages(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,channel_id uuid not null,
 sender_user_id uuid not null,sender_role text not null check(sender_role in ('owner','admin','supervisor','monitor','guard')),request_id uuid not null,
 body text not null check(char_length(body) between 1 and 1000 and octet_length(body)<=4000
 and btrim(body,E' \n')=body and replace(body,chr(10),'') !~ '[[:cntrl:]]'),
 sent_at timestamptz not null default clock_timestamp() check(isfinite(sent_at)),
 unique(organization_id,sender_user_id,request_id),unique(organization_id,site_id,channel_id,id),
 foreign key(organization_id,site_id,channel_id) references sv_private.communication_channels(organization_id,site_id,id)
);
create index communication_messages_thread on sv_private.communication_messages(organization_id,site_id,channel_id,sent_at desc,id desc);
alter table sv_private.communication_messages enable row level security;
revoke all on sv_private.communication_messages from public,anon,authenticated,service_role;
create function sv_private.guard_communication_message() returns trigger language plpgsql set search_path='' as $$
begin
 raise exception 'Immutable message' using errcode='55000';
end $$;
create trigger communication_message_immutable before update or delete on sv_private.communication_messages for each row execute function sv_private.guard_communication_message();

create function sv_private.communication_can_post(p_role text,p_kind text) returns boolean language sql immutable set search_path='' as $$
 select coalesce(p_role in ('owner','admin','supervisor','monitor','guard') and
 (p_kind in ('operations','handover') or (p_kind='announcements' and p_role in ('owner','admin'))),false)
$$;
-- Lock every revocable scope row and the active channel, so posting and archival
-- have a definite order. The sender role is read from the locked membership.
create function sv_private.lock_communication_sender(p_org uuid,p_site uuid,p_channel uuid) returns text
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
 if not found or not sv_private.communication_can_post(v_role,v_kind) then raise exception 'Forbidden' using errcode='42501';end if;
 return v_role;
end $$;
create function public.post_communication_message(p_org uuid,p_site uuid,p_channel uuid,p_request uuid,p_body text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare r sv_private.communication_messages%rowtype;v_role text;v_body text;
begin
 v_role:=sv_private.lock_communication_sender(p_org,p_site,p_channel);
 if p_request is null or p_body is null or octet_length(p_body)>4000 then raise exception 'Invalid message' using errcode='22023';end if;
 v_body:=btrim(replace(p_body,E'\r\n',E'\n'),E' \n');
 if char_length(v_body) not between 1 and 1000 or replace(v_body,chr(10),'') ~ '[[:cntrl:]]' then raise exception 'Invalid message' using errcode='22023';end if;
 select * into r from sv_private.communication_messages m where m.organization_id=p_org and m.sender_user_id=auth.uid() and m.request_id=p_request;
 if not found then
  insert into sv_private.communication_messages(organization_id,site_id,channel_id,sender_user_id,sender_role,request_id,body)
  values(p_org,p_site,p_channel,auth.uid(),v_role,p_request,v_body)
  on conflict(organization_id,sender_user_id,request_id) do nothing returning * into r;
  if found then
   insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
   values(p_org,'tenant',auth.uid(),'post','communication_message',r.id::text,jsonb_build_object('site_id',p_site,'channel_id',p_channel,'sender_role',v_role));
  else
   select * into r from sv_private.communication_messages m where m.organization_id=p_org and m.sender_user_id=auth.uid() and m.request_id=p_request;
   if not found then raise exception 'Request conflict' using errcode='23505';end if;
  end if;
 end if;
 if (r.site_id,r.channel_id,r.body) is distinct from (p_site,p_channel,v_body) then raise exception 'Request conflict' using errcode='23505';end if;
 return jsonb_build_object('message_id',r.id,'sent_at',r.sent_at,'delivery','stored');
end $$;
-- Cursor is a message ID, looked up only within the authorized active channel.
-- Expose neither sender IDs nor request IDs; mine and role are sufficient here.
create function public.read_communication_thread(p_org uuid,p_site uuid,p_channel uuid,p_before uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare c sv_private.communication_channels%rowtype;b timestamptz;items jsonb;
begin
 if not sv_private.communication_channel_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 select * into c from sv_private.communication_channels x where x.organization_id=p_org and x.site_id=p_site and x.id=p_channel and x.archived_at is null;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if p_before is not null then
  select m.sent_at into b from sv_private.communication_messages m where m.organization_id=p_org and m.site_id=p_site and m.channel_id=p_channel and m.id=p_before;
  if not found then raise exception 'Invalid cursor' using errcode='22023';end if;
 end if;
 select coalesce(jsonb_agg(jsonb_build_object('message_id',x.id,'body',x.body,'sender_role',x.sender_role,'sent_at',x.sent_at,'mine',x.sender_user_id=auth.uid()) order by x.sent_at desc,x.id desc),'[]'::jsonb)
 into items from (select m.id,m.body,m.sender_role,m.sent_at,m.sender_user_id from sv_private.communication_messages m
 where m.organization_id=p_org and m.site_id=p_site and m.channel_id=p_channel and (p_before is null or (m.sent_at,m.id)<(b,p_before))
 order by m.sent_at desc,m.id desc limit 51) x;
 return jsonb_build_object('channel_code',c.channel_code,'channel_kind',c.channel_kind,'can_post',sv_private.communication_can_post(sv_private.my_role(p_org),c.channel_kind),'messages',items);
end $$;
revoke all on function sv_private.guard_communication_message(),sv_private.communication_can_post(text,text),sv_private.lock_communication_sender(uuid,uuid,uuid),public.post_communication_message(uuid,uuid,uuid,uuid,text),public.read_communication_thread(uuid,uuid,uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.post_communication_message(uuid,uuid,uuid,uuid,text),public.read_communication_thread(uuid,uuid,uuid,uuid) to authenticated;
commit;
