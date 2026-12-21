-- F04.02: append-only operational logbook, authenticated shift and site scope.
begin;
create table sv_private.logbook_entries (
 id uuid not null, organization_id uuid not null, shift_id uuid not null,
 site_id uuid not null, post_id uuid not null, user_id uuid not null,
 author_name text not null,
 category text not null check(category in ('routine','observation','handover_note')),
 body text not null check(char_length(btrim(body,E' \t\r\n')) between 1 and 2000),
 recorded_at timestamptz not null default clock_timestamp(),
 primary key(organization_id,user_id,id),
 foreign key(organization_id,shift_id,user_id) references sv_private.work_shifts(organization_id,id,user_id),
 foreign key(organization_id,site_id,post_id) references public.posts(organization_id,site_id,id)
);
create index logbook_site_time on sv_private.logbook_entries(organization_id,site_id,recorded_at desc,id);
create index logbook_actor_time on sv_private.logbook_entries(organization_id,user_id,recorded_at desc,id);
alter table sv_private.logbook_entries enable row level security;
revoke all on sv_private.logbook_entries from public,anon,authenticated,service_role;

create function public.list_logbook_shift_options(p_org uuid)
returns table(shift_id uuid,site_name text,post_name text,ends_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
begin
 if not sv_private.patrol_is_operator(p_org) then raise exception 'Forbidden' using errcode='42501';end if;
 return query select s.id,t.name,p.name,s.ends_at
 from sv_private.work_shifts s
 join public.sites t on t.organization_id=s.organization_id and t.id=s.site_id
 join public.posts p on p.organization_id=s.organization_id and p.site_id=s.site_id and p.id=s.post_id
 where s.organization_id=p_org and s.user_id=auth.uid()
 and sv_private.patrol_shift_open(s,clock_timestamp()) and sv_private.patrol_has_assignment(s)
 order by s.ends_at,s.id;
end $$;

create function public.append_logbook_entry(p_org uuid,p_shift uuid,p_request uuid,p_category text,p_body text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;e sv_private.logbook_entries%rowtype;
 v_author text;v_body text:=btrim(p_body,E' \t\n\r');
begin
 if p_shift is null or p_request is null or p_category is null or p_category not in ('routine','observation','handover_note')
 or v_body is null or char_length(v_body) not between 1 and 2000 then raise exception 'Invalid logbook entry' using errcode='22023';end if;
 perform sv_private.patrol_lock_actor(p_org);
 select * into s from sv_private.work_shifts x where x.organization_id=p_org and x.id=p_shift and x.user_id=auth.uid() for update;
 if not found then raise exception 'Forbidden shift' using errcode='42501';end if;
 perform sv_private.patrol_require_assignment(s);
 select x.display_name into v_author from sv_private.personnel_profiles x where x.organization_id=p_org and x.user_id=auth.uid() for share;
 if not sv_private.patrol_is_operator(p_org) then raise exception 'Forbidden operator' using errcode='42501';end if;
 select * into e from sv_private.logbook_entries x where x.organization_id=p_org and x.user_id=auth.uid() and x.id=p_request;
 if found then
  if e.organization_id<>p_org or e.shift_id<>p_shift or e.user_id<>auth.uid() or e.category<>p_category or e.body<>v_body
  then raise exception 'Request unavailable' using errcode='22023';end if;
 else
  if not sv_private.patrol_shift_open(s,clock_timestamp()) then raise exception 'Shift closed' using errcode='55000';end if;
  insert into sv_private.logbook_entries(id,organization_id,shift_id,site_id,post_id,user_id,author_name,category,body)
  values(p_request,p_org,s.id,s.site_id,s.post_id,auth.uid(),v_author,p_category,v_body) returning * into e;
  insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
  values(p_org,'tenant',auth.uid(),'insert','logbook_entries',e.id::text,jsonb_build_object('shift_id',s.id,'site_id',s.site_id,'post_id',s.post_id,'category',e.category));
 end if;
 return jsonb_build_object('id',e.id,'organization_id',e.organization_id,'shift_id',e.shift_id,'user_id',e.user_id,'recorded_at',e.recorded_at);
end $$;

create function public.list_logbook_entries(p_org uuid,p_site uuid,p_own boolean,p_offset integer)
returns table(entry_id uuid,shift_id uuid,site_name text,post_name text,author_name text,category text,body text,recorded_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
begin
 if p_own is null or p_offset is null or p_offset<0 or p_offset>100000 then raise exception 'Invalid filters' using errcode='22023';end if;
 if p_own then
  if p_site is not null or not sv_private.patrol_is_operator(p_org) then raise exception 'Forbidden' using errcode='42501';end if;
 elsif p_site is null or not sv_private.instruction_can_supervise(p_org,p_site) then
  raise exception 'Forbidden' using errcode='42501';
 end if;
 return query select e.id,e.shift_id,t.name,p.name,e.author_name,e.category,e.body,e.recorded_at
 from sv_private.logbook_entries e
 join public.sites t on t.organization_id=e.organization_id and t.id=e.site_id
 join public.posts p on p.organization_id=e.organization_id and p.site_id=e.site_id and p.id=e.post_id
 where e.organization_id=p_org and ((p_own and e.user_id=auth.uid()) or (not p_own and e.site_id=p_site))
 order by e.recorded_at desc,e.id offset p_offset limit 21;
end $$;

revoke all on function public.list_logbook_shift_options(uuid),public.append_logbook_entry(uuid,uuid,uuid,text,text),public.list_logbook_entries(uuid,uuid,boolean,integer) from public,anon,authenticated,service_role;
grant execute on function public.list_logbook_shift_options(uuid),public.append_logbook_entry(uuid,uuid,uuid,text,text),public.list_logbook_entries(uuid,uuid,boolean,integer) to authenticated;
commit;
