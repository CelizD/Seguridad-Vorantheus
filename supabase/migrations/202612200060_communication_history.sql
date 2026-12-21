-- F14.04: bounded metadata history, personal scope by default, audited queries.
begin;
create index communication_messages_site_history on sv_private.communication_messages(organization_id,site_id,sent_at desc,id desc);
create function sv_private.lock_communication_site_reader(p_org uuid,p_site uuid) returns text
language plpgsql set search_path='' as $$
declare v_role text;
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
 return v_role;
end $$;
-- No archive bypass for message bodies or other people's individual receipts.
create function public.list_communication_history(p_org uuid,p_site uuid,p_from date,p_until date,p_kind text,p_state text,p_scope text,p_before uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_role text;v_manager boolean;v_from timestamptz;v_until timestamptz;v_cursor timestamptz;v_rows jsonb;v_as_of timestamptz;
begin
 v_role:=sv_private.lock_communication_site_reader(p_org,p_site);
 v_manager:=v_role in ('owner','admin');
 if p_from is null or p_until is null or not isfinite(p_from) or not isfinite(p_until) or p_from<date '2000-01-01' or p_until>date '2101-01-01' or p_until<=p_from or p_until-p_from>31
 or (p_kind is not null and p_kind not in ('operations','handover','announcements'))
 or p_state is null or p_state not in ('all','active','archived') or p_scope is null or p_scope not in ('personal','site') then
  raise exception 'Invalid history filters' using errcode='22023';
 end if;
 if not v_manager and (p_scope<>'personal' or p_state<>'active') then raise exception 'Forbidden history scope' using errcode='42501';end if;
 v_from:=p_from::timestamp at time zone 'UTC';v_until:=p_until::timestamp at time zone 'UTC';
 v_as_of:=clock_timestamp();
 -- Single SELECT snapshot for cursor validation, filter application and page.
 -- NOT MATERIALIZED permits the site/time index and early LIMIT when possible.
 with scoped as not materialized (
  select m.id,m.channel_id,c.channel_code,c.channel_kind,c.archived_at is not null as archived,m.sent_at,
   m.sender_user_id=auth.uid() as mine,r.acknowledged_at
  from sv_private.communication_messages m
  join sv_private.communication_channels c on c.organization_id=m.organization_id and c.site_id=m.site_id and c.id=m.channel_id
  left join sv_private.communication_read_receipts r on r.organization_id=m.organization_id and r.site_id=m.site_id and r.channel_id=m.channel_id and r.message_id=m.id and r.reader_user_id=auth.uid()
  where m.organization_id=p_org and m.site_id=p_site and m.sent_at>=v_from and m.sent_at<v_until
  and (p_kind is null or c.channel_kind=p_kind)
  and (p_state='all' or (p_state='active' and c.archived_at is null) or (p_state='archived' and c.archived_at is not null))
  and (p_scope='site' or m.sender_user_id=auth.uid() or r.id is not null)
 ), cursor_row as (
  select s.sent_at from scoped s where s.id=p_before
 ), slice as (
  select s.* from scoped s where p_before is null or (s.sent_at,s.id)<((select cr.sent_at from cursor_row cr),p_before)
  order by s.sent_at desc,s.id desc limit 51
 )
 select (select cr.sent_at from cursor_row cr),
 coalesce((select jsonb_agg(jsonb_build_object('message_id',s.id,'channel_id',s.channel_id,'channel_code',s.channel_code,'channel_kind',s.channel_kind,'archived',s.archived,'sent_at',s.sent_at,'mine',s.mine,'acknowledged_at',s.acknowledged_at) order by s.sent_at desc,s.id desc) from slice s),'[]'::jsonb)
 into v_cursor,v_rows;
 if p_before is not null and v_cursor is null then raise exception 'Invalid history cursor' using errcode='22023';end if;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'query','communication_history',p_site::text,jsonb_build_object('site_id',p_site,'from',p_from,'until',p_until,'kind',p_kind,'state',p_state,'scope',p_scope,'returned',least(jsonb_array_length(v_rows),50)));
 return jsonb_build_object('format','vorantheus-communication-history-v1','organization_id',p_org,'site_id',p_site,'scope',p_scope,'state',p_state,'kind',p_kind,'from',p_from,'until',p_until,'as_of',v_as_of,'rows',v_rows);
end $$;
revoke all on function sv_private.lock_communication_site_reader(uuid,uuid),public.list_communication_history(uuid,uuid,date,date,text,text,text,uuid) from public,anon,authenticated,service_role;
grant execute on function public.list_communication_history(uuid,uuid,date,date,text,text,text,uuid) to authenticated;
commit;
