-- F05.01: shift pairing and operational handover, not a signed final report.
begin;
create table sv_private.shift_handovers (
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,post_id uuid not null,
 outgoing_shift_id uuid not null,outgoing_user_id uuid not null,incoming_shift_id uuid not null,incoming_user_id uuid not null,
 prepared_request uuid not null,prepared_at timestamptz not null default clock_timestamp(),
 logbook_count bigint not null check(logbook_count>=0),open_visitor_count bigint not null check(open_visitor_count>=0),open_incident_count bigint not null check(open_incident_count>=0),
 receipt_request uuid,received_at timestamptz,
 unique(organization_id,outgoing_shift_id),unique(organization_id,incoming_shift_id),
 unique(organization_id,outgoing_user_id,prepared_request),unique(organization_id,incoming_user_id,receipt_request),
 foreign key(organization_id,site_id,post_id) references public.posts(organization_id,site_id,id),
 foreign key(organization_id,outgoing_shift_id,outgoing_user_id) references sv_private.work_shifts(organization_id,id,user_id),
 foreign key(organization_id,incoming_shift_id,incoming_user_id) references sv_private.work_shifts(organization_id,id,user_id),
 check(outgoing_shift_id<>incoming_shift_id and outgoing_user_id<>incoming_user_id),
 check((receipt_request is null and received_at is null) or (receipt_request is not null and received_at is not null and received_at>=prepared_at))
);
create index handovers_site_time on sv_private.shift_handovers(organization_id,site_id,prepared_at desc,id);
alter table sv_private.shift_handovers enable row level security;
revoke all on sv_private.shift_handovers from public,anon,authenticated,service_role;

create function public.list_handover_candidates(p_org uuid,p_outgoing uuid)
returns table(shift_id uuid,display_name text,starts_at timestamptz,ends_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;v_now timestamptz:=clock_timestamp();
begin
 if not sv_private.patrol_is_operator(p_org) then raise exception 'Forbidden' using errcode='42501';end if;
 select * into s from sv_private.work_shifts x where x.organization_id=p_org and x.id=p_outgoing and x.user_id=auth.uid();
 if not found or not sv_private.patrol_has_assignment(s) then raise exception 'Forbidden shift' using errcode='42501';end if;
 if not sv_private.patrol_shift_open(s,v_now) or v_now<s.ends_at-interval '2 hours'
 or exists(select 1 from sv_private.shift_handovers h where h.organization_id=p_org and h.outgoing_shift_id=s.id) then return;end if;
 return query select n.id,p.display_name,n.starts_at,n.ends_at from sv_private.work_shifts n
 join sv_private.personnel_profiles p on p.organization_id=n.organization_id and p.user_id=n.user_id
 where n.organization_id=p_org and n.site_id=s.site_id and n.post_id=s.post_id and n.user_id<>s.user_id
 and n.starts_at>s.starts_at and n.starts_at between s.ends_at-interval '2 hours' and s.ends_at+interval '2 hours'
 and n.cancelled_at is null and n.ends_at>v_now and sv_private.personnel_active(p_org,n.user_id) and sv_private.patrol_has_assignment(n)
 and not exists(select 1 from sv_private.shift_handovers h where h.organization_id=p_org and h.incoming_shift_id=n.id)
 order by n.starts_at,n.id limit 50;
end $$;

create function public.prepare_shift_handover(p_org uuid,p_outgoing uuid,p_incoming uuid,p_request uuid)
returns uuid language plpgsql security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;n sv_private.work_shifts%rowtype;h sv_private.shift_handovers%rowtype;v_now timestamptz;
begin
 if p_outgoing is null or p_incoming is null or p_outgoing=p_incoming or p_request is null then raise exception 'Invalid pairing' using errcode='22023';end if;
 s:=sv_private.visitor_lock_shift(p_org,p_outgoing);
 select * into h from sv_private.shift_handovers x where x.organization_id=p_org and x.outgoing_user_id=auth.uid() and x.prepared_request=p_request;
 if found then
  if h.outgoing_shift_id<>p_outgoing or h.incoming_shift_id<>p_incoming then raise exception 'Request conflict' using errcode='22023';end if;
  return h.id;
 end if;
 v_now:=clock_timestamp();
 if not sv_private.patrol_shift_open(s,v_now) or v_now<s.ends_at-interval '2 hours' then raise exception 'Outgoing shift unavailable' using errcode='55000';end if;
 -- Joins use exact tenant and post. Chronological order prevents reverse pairing.
 select * into n from sv_private.work_shifts x where x.organization_id=p_org and x.id=p_incoming and x.site_id=s.site_id and x.post_id=s.post_id
 and x.user_id<>s.user_id and x.starts_at>s.starts_at and x.starts_at between s.ends_at-interval '2 hours' and s.ends_at+interval '2 hours'
 and x.cancelled_at is null and x.ends_at>v_now for share;
 if not found or not sv_private.personnel_active(p_org,n.user_id) or not sv_private.patrol_has_assignment(n) then raise exception 'Invalid incoming shift' using errcode='22023';end if;
 if exists(select 1 from sv_private.shift_handovers x where x.organization_id=p_org and (x.outgoing_shift_id=s.id or x.incoming_shift_id=n.id)) then raise exception 'Shift already paired' using errcode='55000';end if;
 insert into sv_private.shift_handovers(organization_id,site_id,post_id,outgoing_shift_id,outgoing_user_id,incoming_shift_id,incoming_user_id,prepared_request,logbook_count,open_visitor_count,open_incident_count)
 values(p_org,s.site_id,s.post_id,s.id,s.user_id,n.id,n.user_id,p_request,
 (select count(*) from sv_private.logbook_entries e where e.organization_id=p_org and e.shift_id=s.id),
 (select count(*) from sv_private.visitor_visits v where v.organization_id=p_org and v.site_id=s.site_id and v.post_id=s.post_id and v.exited_at is null),
 (select count(*) from sv_private.incidents i where i.organization_id=p_org and i.site_id=s.site_id and i.post_id=s.post_id and i.status<>'resolved'))
 returning * into h;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details) values(p_org,'tenant',auth.uid(),'insert','shift_handovers',h.id::text,jsonb_build_object('site_id',s.site_id,'post_id',s.post_id,'outgoing_shift_id',s.id,'incoming_shift_id',n.id,'event','prepared'));
 return h.id;
end $$;

create function public.acknowledge_shift_handover(p_org uuid,p_incoming uuid,p_handover uuid,p_request uuid)
returns timestamptz language plpgsql security definer set search_path='' as $$
declare n sv_private.work_shifts%rowtype;h sv_private.shift_handovers%rowtype;v_time timestamptz;
begin
 if p_incoming is null or p_handover is null or p_request is null then raise exception 'Invalid receipt' using errcode='22023';end if;
 n:=sv_private.visitor_lock_shift(p_org,p_incoming);
 select * into h from sv_private.shift_handovers x where x.organization_id=p_org and x.id=p_handover and x.incoming_shift_id=n.id and x.incoming_user_id=auth.uid() and x.site_id=n.site_id and x.post_id=n.post_id for update;
 if not found then raise exception 'Forbidden handover' using errcode='42501';end if;
 if h.received_at is not null then
  if h.receipt_request=p_request then return h.received_at;end if;
  raise exception 'Handover already acknowledged' using errcode='55000';
 end if;
 if not sv_private.patrol_shift_open(n,clock_timestamp()) then raise exception 'Incoming shift unavailable' using errcode='55000';end if;
 if exists(select 1 from sv_private.shift_handovers x where x.organization_id=p_org and x.incoming_user_id=auth.uid() and x.receipt_request=p_request) then raise exception 'Request conflict' using errcode='22023';end if;
 v_time:=clock_timestamp();
 update sv_private.shift_handovers set receipt_request=p_request,received_at=v_time where id=h.id and organization_id=p_org;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details) values(p_org,'tenant',auth.uid(),'update','shift_handovers',h.id::text,jsonb_build_object('site_id',n.site_id,'post_id',n.post_id,'incoming_shift_id',n.id,'event','acknowledged'));
 return v_time;
end $$;

create function public.list_shift_handovers(p_org uuid,p_site uuid,p_own boolean,p_offset integer)
returns table(handover_id uuid,site_name text,post_name text,outgoing_shift_id uuid,incoming_shift_id uuid,outgoing_name text,incoming_name text,prepared_at timestamptz,received_at timestamptz,logbook_count bigint,open_visitor_count bigint,open_incident_count bigint)
language plpgsql stable security definer set search_path='' as $$
begin
 if p_own is null or p_offset is null or p_offset<0 or p_offset>100000 then raise exception 'Invalid filters' using errcode='22023';end if;
 if p_own then
  if p_site is not null or not sv_private.patrol_is_operator(p_org) then raise exception 'Forbidden' using errcode='42501';end if;
 elsif p_site is null or not sv_private.instruction_can_supervise(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 return query select h.id,s.name,p.name,h.outgoing_shift_id,h.incoming_shift_id,o.display_name,n.display_name,h.prepared_at,h.received_at,h.logbook_count,h.open_visitor_count,h.open_incident_count
 from sv_private.shift_handovers h join public.sites s on s.organization_id=h.organization_id and s.id=h.site_id
 join public.posts p on p.organization_id=h.organization_id and p.site_id=h.site_id and p.id=h.post_id
 join sv_private.personnel_profiles o on o.organization_id=h.organization_id and o.user_id=h.outgoing_user_id
 join sv_private.personnel_profiles n on n.organization_id=h.organization_id and n.user_id=h.incoming_user_id
 where h.organization_id=p_org and ((p_own and auth.uid() in (h.outgoing_user_id,h.incoming_user_id)) or (not p_own and h.site_id=p_site))
 order by h.prepared_at desc,h.id offset p_offset limit 21;
end $$;
revoke all on function public.list_handover_candidates(uuid,uuid),public.prepare_shift_handover(uuid,uuid,uuid,uuid),public.acknowledge_shift_handover(uuid,uuid,uuid,uuid),public.list_shift_handovers(uuid,uuid,boolean,integer) from public,anon,authenticated,service_role;
grant execute on function public.list_handover_candidates(uuid,uuid),public.prepare_shift_handover(uuid,uuid,uuid,uuid),public.acknowledge_shift_handover(uuid,uuid,uuid,uuid),public.list_shift_handovers(uuid,uuid,boolean,integer) to authenticated;
commit;
