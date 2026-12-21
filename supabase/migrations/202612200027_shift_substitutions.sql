-- F07.03: proposed substitutions, explicit decision and historical shift preservation.
begin;
create table sv_private.shift_substitutions (
 id uuid primary key default gen_random_uuid(),
 organization_id uuid not null,site_id uuid not null,post_id uuid not null,
 original_shift_id uuid not null,original_user_id uuid not null,replacement_user_id uuid not null,
 reason text not null check(reason in ('absence','availability','operational')),
 status text not null default 'pending' check(status in ('pending','approved','rejected')),
 requested_by uuid not null,requested_at timestamptz not null default clock_timestamp(),
 decided_by uuid,decided_at timestamptz,replacement_shift_id uuid,
 foreign key(organization_id,site_id,post_id) references public.posts(organization_id,site_id,id),
 foreign key(organization_id,original_shift_id,original_user_id) references sv_private.work_shifts(organization_id,id,user_id),
 foreign key(organization_id,replacement_user_id) references sv_private.personnel_profiles(organization_id,user_id),
 foreign key(organization_id,replacement_shift_id,replacement_user_id) references sv_private.work_shifts(organization_id,id,user_id),
 check(original_user_id<>replacement_user_id),
 check((status='pending' and decided_by is null and decided_at is null and replacement_shift_id is null)
 or (status='rejected' and decided_by is not null and decided_at is not null and replacement_shift_id is null)
 or (status='approved' and decided_by is not null and decided_at is not null and replacement_shift_id is not null))
);
create unique index substitution_one_pending on sv_private.shift_substitutions(organization_id,original_shift_id) where status='pending';
create index substitution_site_recent on sv_private.shift_substitutions(organization_id,site_id,requested_at desc,id);
alter table sv_private.shift_substitutions enable row level security;
revoke all on sv_private.shift_substitutions from public,anon,authenticated,service_role;

create function sv_private.substitution_access(p_org uuid,p_site uuid) returns boolean
language sql stable set search_path='' as $$
 select sv_private.has_role(p_org,array['owner','admin','supervisor']) and sv_private.can_read_site(p_org,p_site)
 and exists(select 1 from public.sites x where x.organization_id=p_org and x.id=p_site)
 and exists(select 1 from public.organization_modules x where x.organization_id=p_org and x.module_key='monitoring' and x.enabled)
$$;
create function sv_private.substitution_open(s sv_private.work_shifts) returns boolean
language sql volatile set search_path='' as $$
 select s.cancelled_at is null and s.starts_at>clock_timestamp()
 and not exists(select 1 from sv_private.attendance_events x where x.organization_id=s.organization_id and x.shift_id=s.id)
 and not exists(select 1 from sv_private.attendance_operations x where x.organization_id=s.organization_id and x.shift_id=s.id)
 and not exists(select 1 from sv_private.shift_handovers x where x.organization_id=s.organization_id and (x.outgoing_shift_id=s.id or x.incoming_shift_id=s.id))
$$;
create function sv_private.substitution_eligible(s sv_private.work_shifts,p_user uuid) returns boolean
language sql stable set search_path='' as $$
 select p_user<>s.user_id and sv_private.personnel_active(s.organization_id,p_user)
 and exists(select 1 from public.organization_members m where m.organization_id=s.organization_id and m.user_id=p_user and m.role in ('guard','supervisor') and m.status='active')
 and exists(select 1 from sv_private.personnel_profiles p where p.organization_id=s.organization_id and p.user_id=p_user)
 and exists(select 1 from sv_private.personnel_posts a where a.organization_id=s.organization_id and a.site_id=s.site_id and a.post_id=s.post_id and a.user_id=p_user)
 and not exists(select 1 from sv_private.work_shifts x where x.organization_id=s.organization_id and x.user_id=p_user and x.cancelled_at is null and x.starts_at<s.ends_at and x.ends_at>s.starts_at)
$$;
create function public.list_substitution_shifts(p_org uuid,p_site uuid)
returns table(shift_id uuid,display_name text,post_name text,starts_at timestamptz,ends_at timestamptz,time_zone text,pending boolean)
language plpgsql security definer set search_path='' as $$
begin
 if not sv_private.substitution_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 return query select s.id,p.display_name,t.name,s.starts_at,s.ends_at,s.time_zone,
 exists(select 1 from sv_private.shift_substitutions r where r.organization_id=p_org and r.original_shift_id=s.id and r.status='pending')
 from sv_private.work_shifts s join sv_private.personnel_profiles p on p.organization_id=s.organization_id and p.user_id=s.user_id
 join public.posts t on t.organization_id=s.organization_id and t.site_id=s.site_id and t.id=s.post_id
 where s.organization_id=p_org and s.site_id=p_site and s.starts_at>clock_timestamp() and s.cancelled_at is null and sv_private.substitution_open(s)
 order by s.starts_at,s.id limit 100;
end $$;
create function public.substitution_candidates(p_org uuid,p_shift uuid)
returns table(user_id uuid,display_name text,employee_number text)
language plpgsql security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;
begin
 select * into s from sv_private.work_shifts x where x.organization_id=p_org and x.id=p_shift;
 if not found or not sv_private.substitution_access(p_org,s.site_id) then raise exception 'Forbidden' using errcode='42501';end if;
 if not sv_private.substitution_open(s) then return;end if;
 return query select p.user_id,p.display_name,p.employee_number from sv_private.personnel_profiles p
 where p.organization_id=p_org and sv_private.substitution_eligible(s,p.user_id) order by p.display_name,p.user_id limit 100;
end $$;
create function public.request_shift_substitution(p_org uuid,p_shift uuid,p_replacement uuid,p_reason text) returns uuid
language plpgsql security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;r sv_private.shift_substitutions%rowtype;v_id uuid;
begin
 select * into s from sv_private.work_shifts x where x.organization_id=p_org and x.id=p_shift;
 if not found or not sv_private.substitution_access(p_org,s.site_id) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_replacement is null or p_reason is null or p_reason not in ('absence','availability','operational') then raise exception 'Invalid request' using errcode='22023';end if;
 if not sv_private.substitution_open(s) or not sv_private.substitution_eligible(s,p_replacement) then raise exception 'Unavailable shift or replacement' using errcode='55000';end if;
 insert into sv_private.shift_substitutions(organization_id,site_id,post_id,original_shift_id,original_user_id,replacement_user_id,reason,requested_by)
 values(p_org,s.site_id,s.post_id,s.id,s.user_id,p_replacement,p_reason,auth.uid())
 on conflict(organization_id,original_shift_id) where status='pending' do nothing returning id into v_id;
 if v_id is null then
 select * into r from sv_private.shift_substitutions x where x.organization_id=p_org and x.original_shift_id=s.id and x.status='pending';
 if found and r.replacement_user_id=p_replacement and r.reason=p_reason then return r.id;end if;
 raise exception 'Existing pending request' using errcode='55000';
 end if;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'request','shift_substitution',v_id::text,jsonb_build_object('site_id',s.site_id,'original_shift_id',s.id,'reason',p_reason));
 return v_id;
end $$;
create function public.decide_shift_substitution(p_org uuid,p_request uuid,p_approve boolean) returns uuid
language plpgsql security definer set search_path='' as $$
declare r sv_private.shift_substitutions%rowtype;s sv_private.work_shifts%rowtype;v_user uuid;v_new uuid;v_status text;
begin
 perform 1 from public.organization_members m where m.organization_id=p_org and m.user_id=auth.uid() for share;
 if not sv_private.personnel_admin(p_org) then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='monitoring' and m.enabled for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 select * into r from sv_private.shift_substitutions x where x.organization_id=p_org and x.id=p_request for update;
 if not found or not sv_private.substitution_access(p_org,r.site_id) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_approve is null then raise exception 'Invalid decision' using errcode='22023';end if;
 v_status:=case when p_approve then 'approved' else 'rejected' end;
 if r.status=v_status then return r.replacement_shift_id;end if;
 if r.status<>'pending' then raise exception 'Already decided' using errcode='55000';end if;
 if p_approve then
  -- Same per-member write protocol as scheduling and attendance, deterministic order.
  for v_user in select u from unnest(array[r.original_user_id,r.replacement_user_id]) u order by u loop
   update public.organization_members m set status=m.status where m.organization_id=p_org and m.user_id=v_user;
  end loop;
  select * into s from sv_private.work_shifts x where x.organization_id=p_org and x.id=r.original_shift_id for update;
  perform 1 from sv_private.personnel_posts a where a.organization_id=p_org and a.site_id=r.site_id and a.post_id=r.post_id and a.user_id=r.replacement_user_id for key share;
  if not found or not sv_private.substitution_open(s) or not sv_private.substitution_eligible(s,r.replacement_user_id) then raise exception 'Unavailable shift or replacement' using errcode='55000';end if;
  update sv_private.work_shifts set cancelled_at=clock_timestamp(),cancelled_by=auth.uid() where organization_id=p_org and id=s.id;
  insert into sv_private.work_shifts(organization_id,site_id,post_id,user_id,starts_at,ends_at,time_zone,grace_minutes,site_latitude,site_longitude,radius_m,created_by)
  values(p_org,s.site_id,s.post_id,r.replacement_user_id,s.starts_at,s.ends_at,s.time_zone,s.grace_minutes,s.site_latitude,s.site_longitude,s.radius_m,auth.uid()) returning id into v_new;
 end if;
 update sv_private.shift_substitutions set status=v_status,decided_by=auth.uid(),decided_at=clock_timestamp(),replacement_shift_id=v_new where id=r.id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),v_status,'shift_substitution',r.id::text,jsonb_build_object('site_id',r.site_id,'original_shift_id',r.original_shift_id,'replacement_shift_id',v_new));
 return v_new;
end $$;
create function public.list_shift_substitutions(p_org uuid,p_site uuid)
returns table(request_id uuid,original_name text,replacement_name text,post_name text,starts_at timestamptz,ends_at timestamptz,time_zone text,reason text,status text,requested_at timestamptz,replacement_shift_id uuid)
language plpgsql stable security definer set search_path='' as $$
begin
 if not sv_private.substitution_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 return query select r.id,a.display_name,b.display_name,t.name,s.starts_at,s.ends_at,s.time_zone,r.reason,r.status,r.requested_at,r.replacement_shift_id
 from sv_private.shift_substitutions r join sv_private.work_shifts s on s.organization_id=r.organization_id and s.id=r.original_shift_id
 join sv_private.personnel_profiles a on a.organization_id=r.organization_id and a.user_id=r.original_user_id
 join sv_private.personnel_profiles b on b.organization_id=r.organization_id and b.user_id=r.replacement_user_id
 join public.posts t on t.organization_id=r.organization_id and t.site_id=r.site_id and t.id=r.post_id
 where r.organization_id=p_org and r.site_id=p_site order by (r.status='pending') desc,r.requested_at desc,r.id limit 100;
end $$;
revoke all on function sv_private.substitution_access(uuid,uuid),sv_private.substitution_open(sv_private.work_shifts),sv_private.substitution_eligible(sv_private.work_shifts,uuid) from public,anon,authenticated,service_role;
revoke all on function public.list_substitution_shifts(uuid,uuid),public.substitution_candidates(uuid,uuid),public.request_shift_substitution(uuid,uuid,uuid,text),public.decide_shift_substitution(uuid,uuid,boolean),public.list_shift_substitutions(uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.list_substitution_shifts(uuid,uuid),public.substitution_candidates(uuid,uuid),public.request_shift_substitution(uuid,uuid,uuid,text),public.decide_shift_substitution(uuid,uuid,boolean),public.list_shift_substitutions(uuid,uuid) to authenticated;
commit;
