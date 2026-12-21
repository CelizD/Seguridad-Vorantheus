-- F11.03: explicit physical arrival confirmation; one transactional visit per preregistration.
begin;
alter table sv_private.visitor_invitations add constraint visitor_invitation_scope_key unique(organization_id,site_id,post_id,preregistration_id,id);
alter table sv_private.visitor_visits add column preregistration_id uuid, add column invitation_id uuid,
 add constraint visitor_arrival_pair check((preregistration_id is null)=(invitation_id is null)),
 add constraint visitor_arrival_unique unique(preregistration_id),
 add constraint visitor_arrival_scope foreign key(organization_id,site_id,post_id,preregistration_id,invitation_id)
 references sv_private.visitor_invitations(organization_id,site_id,post_id,preregistration_id,id);
alter table sv_private.visitor_visits add constraint visitor_arrival_receipt_key unique(preregistration_id,id);
alter table sv_private.visitor_preregistrations add column arrival_visit_id uuid,
 add constraint preregistration_arrival_receipt foreign key(id,arrival_visit_id) references sv_private.visitor_visits(preregistration_id,id),
 add constraint preregistration_arrival_not_cancelled check(arrival_visit_id is null or cancelled_at is null);
create or replace function sv_private.guard_preregistration() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='DELETE' then raise exception 'Immutable preregistration' using errcode='55000';end if;
 if (new.id,new.organization_id,new.site_id,new.post_id,new.visitor_name,new.purpose,new.starts_at,new.ends_at,new.time_zone,new.created_by,new.request_id,new.created_at)
 is distinct from (old.id,old.organization_id,old.site_id,old.post_id,old.visitor_name,old.purpose,old.starts_at,old.ends_at,old.time_zone,old.created_by,old.request_id,old.created_at)
 then raise exception 'Immutable preregistration' using errcode='55000';end if;
 if old.arrival_visit_id is null and new.arrival_visit_id is not null and old.cancelled_at is null and new.cancelled_at is null and new.cancelled_by is null then return new;end if;
 if old.arrival_visit_id is distinct from new.arrival_visit_id or old.arrival_visit_id is not null or old.cancelled_at is not null or new.cancelled_at is null or new.cancelled_by is null then raise exception 'Immutable preregistration' using errcode='55000';end if;
 return new;
end $$;

create function sv_private.guard_arrival_link() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='DELETE' then
  if old.preregistration_id is not null then raise exception 'Immutable arrival' using errcode='55000';end if;
  return old;
 end if;
 if (old.preregistration_id,old.invitation_id) is distinct from (new.preregistration_id,new.invitation_id)
 or (old.preregistration_id is not null and (old.organization_id,old.site_id,old.post_id,old.visitor_name,old.purpose,old.entry_shift_id,old.entry_user_id,old.entry_request,old.entered_at,old.id) is distinct from (new.organization_id,new.site_id,new.post_id,new.visitor_name,new.purpose,new.entry_shift_id,new.entry_user_id,new.entry_request,new.entered_at,new.id)) then
  raise exception 'Immutable arrival' using errcode='55000';
 end if;
 return new;
end $$;
create trigger visitor_arrival_immutable before update or delete on sv_private.visitor_visits for each row execute function sv_private.guard_arrival_link();

create function public.confirm_visitor_arrival(p_org uuid,p_shift uuid,p_reference uuid,p_request uuid,p_confirm boolean) returns uuid
language plpgsql security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;r sv_private.visitor_preregistrations%rowtype;i sv_private.visitor_invitations%rowtype;v sv_private.visitor_visits%rowtype;t timestamptz;
begin
 if p_reference is null or p_request is null or p_shift is null or p_confirm is distinct from true then raise exception 'Invalid arrival' using errcode='22023';end if;
 s:=sv_private.visitor_lock_shift(p_org,p_shift);
 perform 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='preregistration' and m.enabled for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 -- Parent row serializes confirmation, revocation, reissue and cancellation.
 select x.* into r from sv_private.visitor_preregistrations x join sv_private.visitor_invitations j on j.preregistration_id=x.id
 where j.reference_hash=sha256(convert_to(p_reference::text,'UTF8')) and j.organization_id=p_org and j.site_id=s.site_id and j.post_id=s.post_id for update of x;
 if not found then return null;end if;
 select * into i from sv_private.visitor_invitations j where j.preregistration_id=r.id and j.reference_hash=sha256(convert_to(p_reference::text,'UTF8')) for update;
 select * into v from sv_private.visitor_visits x where x.organization_id=p_org and x.entry_user_id=auth.uid() and x.entry_request=p_request;
 if found then
  if v.invitation_id is distinct from i.id or v.entry_shift_id<>s.id then raise exception 'Request conflict' using errcode='22023';end if;
  return v.id;
 end if;
 t:=clock_timestamp();
 if not sv_private.patrol_shift_open(s,t) then raise exception 'Shift closed' using errcode='55000';end if;
 if i.revoked_at is not null or r.cancelled_at is not null or t<r.starts_at or t>=r.ends_at
 or exists(select 1 from sv_private.visitor_visits x where x.preregistration_id=r.id) then return null;end if;
 insert into sv_private.visitor_visits(organization_id,site_id,post_id,visitor_name,purpose,entry_shift_id,entry_user_id,entry_request,entered_at,preregistration_id,invitation_id)
 values(p_org,s.site_id,s.post_id,r.visitor_name,r.purpose,s.id,auth.uid(),p_request,t,r.id,i.id)
 on conflict(organization_id,entry_user_id,entry_request) do nothing returning * into v;
 if not found then
  select * into v from sv_private.visitor_visits x where x.organization_id=p_org and x.entry_user_id=auth.uid() and x.entry_request=p_request;
  if not found or v.invitation_id is distinct from i.id or v.entry_shift_id<>s.id then raise exception 'Request conflict' using errcode='22023';end if;
  return v.id;
 end if;
 update sv_private.visitor_preregistrations set arrival_visit_id=v.id where id=r.id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'insert','visitor_visits',v.id::text,jsonb_build_object('site_id',s.site_id,'post_id',s.post_id,'shift_id',s.id,'event','preregistered_entry','preregistration_id',r.id,'invitation_id',i.id));
 return v.id;
end $$;

create or replace function public.register_visitor_entry(p_org uuid,p_shift uuid,p_request uuid,p_name text,p_purpose text)
returns uuid language plpgsql security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;v sv_private.visitor_visits%rowtype;
 v_name text:=btrim(p_name,E' \t\n\r');
begin
 if p_shift is null or p_request is null or v_name is null or char_length(v_name) not between 1 and 120 or p_purpose is null
 or p_purpose not in ('meeting','delivery','service','other') then raise exception 'Invalid visitor' using errcode='22023';end if;
 s:=sv_private.visitor_lock_shift(p_org,p_shift);
 select * into v from sv_private.visitor_visits x where x.organization_id=p_org and x.entry_user_id=auth.uid() and x.entry_request=p_request;
 if found then
  if v.preregistration_id is not null or v.entry_shift_id<>p_shift or v.visitor_name<>v_name or v.purpose<>p_purpose then raise exception 'Request conflict' using errcode='22023';end if;
  return v.id;
 end if;
 if not sv_private.patrol_shift_open(s,clock_timestamp()) then raise exception 'Shift closed' using errcode='55000';end if;
 insert into sv_private.visitor_visits(organization_id,site_id,post_id,visitor_name,purpose,entry_shift_id,entry_user_id,entry_request)
 values(p_org,s.site_id,s.post_id,v_name,p_purpose,s.id,auth.uid(),p_request) returning * into v;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'insert','visitor_visits',v.id::text,jsonb_build_object('site_id',s.site_id,'post_id',s.post_id,'shift_id',s.id,'event','entry'));
 return v.id;
end $$;
create or replace function public.cancel_visitor_preregistration(p_org uuid,p_site uuid,p_preregistration uuid) returns void
language plpgsql security definer set search_path='' as $$
declare r sv_private.visitor_preregistrations%rowtype;
begin
 perform sv_private.lock_preregistration_manager(p_org,p_site);
 select * into r from sv_private.visitor_preregistrations x where x.organization_id=p_org and x.site_id=p_site and x.id=p_preregistration for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if r.cancelled_at is not null then return;end if;
 if exists(select 1 from sv_private.visitor_visits v where v.preregistration_id=r.id) then raise exception 'Arrival already registered' using errcode='55000';end if;
 if r.ends_at<=clock_timestamp() then raise exception 'Window expired' using errcode='55000';end if;
 update sv_private.visitor_preregistrations x set cancelled_at=clock_timestamp(),cancelled_by=auth.uid() where x.id=r.id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'cancel','visitor_preregistration',r.id::text,jsonb_build_object('site_id',p_site,'post_id',r.post_id));
end $$;
create or replace function public.issue_visitor_invitation(p_org uuid,p_site uuid,p_preregistration uuid,p_request uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare r sv_private.visitor_preregistrations%rowtype;i sv_private.visitor_invitations%rowtype;secret uuid;n integer;
begin
 perform sv_private.lock_preregistration_manager(p_org,p_site);
 if p_request is null then raise exception 'Invalid request' using errcode='22023';end if;
 select * into r from sv_private.visitor_preregistrations x where x.organization_id=p_org and x.site_id=p_site and x.id=p_preregistration for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 select * into i from sv_private.visitor_invitations x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
 if found then
  if i.preregistration_id<>r.id then raise exception 'Request conflict' using errcode='23505';end if;
  return jsonb_build_object('invitation_id',i.id,'reference',null,'issued_at',i.issued_at);
 end if;
 if exists(select 1 from sv_private.visitor_visits v where v.preregistration_id=r.id) or r.cancelled_at is not null or r.ends_at<=clock_timestamp() then raise exception 'Preregistration unavailable' using errcode='55000';end if;
 select coalesce(max(x.ordinal),0)+1 into n from sv_private.visitor_invitations x where x.preregistration_id=r.id;
 if exists(select 1 from sv_private.visitor_invitations x where x.preregistration_id=r.id and x.revoked_at is null) or n>10 then raise exception 'Invitation already active or limit' using errcode='55000';end if;
 secret:=gen_random_uuid();
 insert into sv_private.visitor_invitations(organization_id,site_id,post_id,preregistration_id,ordinal,reference_hash,created_by,request_id)
 values(p_org,p_site,r.post_id,r.id,n,sha256(convert_to(secret::text,'UTF8')),auth.uid(),p_request)
 on conflict(organization_id,created_by,request_id) do nothing returning * into i;
 if found then
  insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
  values(p_org,'tenant',auth.uid(),'issue','visitor_invitation',i.id::text,jsonb_build_object('site_id',p_site,'preregistration_id',r.id));
  return jsonb_build_object('invitation_id',i.id,'reference',secret,'issued_at',i.issued_at);
 end if;
 select * into i from sv_private.visitor_invitations x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
 if not found or i.preregistration_id<>r.id then raise exception 'Request conflict' using errcode='23505';end if;
 return jsonb_build_object('invitation_id',i.id,'reference',null,'issued_at',i.issued_at);
end $$;
create or replace function public.revoke_visitor_invitation(p_org uuid,p_site uuid,p_preregistration uuid,p_invitation uuid) returns void
language plpgsql security definer set search_path='' as $$
declare i sv_private.visitor_invitations%rowtype;
begin
 perform sv_private.lock_preregistration_manager(p_org,p_site);
 perform 1 from sv_private.visitor_preregistrations r where r.organization_id=p_org and r.site_id=p_site and r.id=p_preregistration for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 select * into i from sv_private.visitor_invitations x where x.organization_id=p_org and x.site_id=p_site and x.preregistration_id=p_preregistration and x.id=p_invitation for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if i.revoked_at is not null then return;end if;
 if exists(select 1 from sv_private.visitor_visits v where v.preregistration_id=p_preregistration) then raise exception 'Arrival already registered' using errcode='55000';end if;
 update sv_private.visitor_invitations x set revoked_at=clock_timestamp(),revoked_by=auth.uid() where x.id=i.id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'revoke','visitor_invitation',i.id::text,jsonb_build_object('site_id',p_site,'preregistration_id',p_preregistration));
end $$;
create or replace function public.resolve_visitor_invitation(p_org uuid,p_shift uuid,p_reference uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;r jsonb;
begin
 s:=sv_private.preregistration_operator_shift(p_org,p_shift);
 if p_reference is null then raise exception 'Invalid reference' using errcode='22023';end if;
 select jsonb_build_object('preregistration_id',p.id,'invitation_id',i.id,'visitor_name',p.visitor_name,'purpose',p.purpose,'starts_at',p.starts_at,'ends_at',p.ends_at,'time_zone',p.time_zone)
 into r from sv_private.visitor_invitations i join sv_private.visitor_preregistrations p on p.id=i.preregistration_id
 where i.reference_hash=sha256(convert_to(p_reference::text,'UTF8')) and i.organization_id=p_org and i.site_id=s.site_id and i.post_id=s.post_id
 and not exists(select 1 from sv_private.visitor_visits v where v.preregistration_id=p.id) and i.revoked_at is null and p.cancelled_at is null and statement_timestamp()>=p.starts_at and statement_timestamp()<p.ends_at;
 return r;
end $$;
create or replace function public.list_shift_visitor_invitations(p_org uuid,p_shift uuid,p_offset integer)
returns table(preregistration_id uuid,visitor_name text,purpose text,starts_at timestamptz,ends_at timestamptz,time_zone text,state text)
language plpgsql stable security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;
begin
 s:=sv_private.preregistration_operator_shift(p_org,p_shift);
 if p_offset is null or p_offset<0 or p_offset>100000 then raise exception 'Invalid page' using errcode='22023';end if;
 return query select r.id,r.visitor_name,r.purpose,r.starts_at,r.ends_at,r.time_zone,case when r.starts_at<=statement_timestamp() then 'active' else 'planned' end
 from sv_private.visitor_preregistrations r where r.organization_id=p_org and r.site_id=s.site_id and r.post_id=s.post_id and r.cancelled_at is null
 and not exists(select 1 from sv_private.visitor_visits v where v.preregistration_id=r.id) and r.ends_at>statement_timestamp() and r.starts_at<s.ends_at and r.ends_at>s.starts_at
 and exists(select 1 from sv_private.visitor_invitations i where i.preregistration_id=r.id and i.revoked_at is null)
 order by r.starts_at,r.id offset p_offset limit 21;
end $$;
create or replace function public.list_visitor_preregistrations(p_org uuid,p_site uuid,p_state text,p_after uuid)
returns table(preregistration_id uuid,visitor_name text,purpose text,post_name text,starts_at timestamptz,ends_at timestamptz,time_zone text,state text,created_at timestamptz,cancelled_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
declare cursor_at timestamptz;
begin
 if not sv_private.preregistration_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_state is null or p_state not in ('all','planned','active','expired','cancelled','arrived') then raise exception 'Invalid filter' using errcode='22023';end if;
 if p_after is not null then
  select x.starts_at into cursor_at from sv_private.visitor_preregistrations x where x.organization_id=p_org and x.site_id=p_site and x.id=p_after;
  if not found then raise exception 'Invalid cursor' using errcode='22023';end if;
 end if;
 return query select x.id,x.visitor_name,x.purpose,p.name,x.starts_at,x.ends_at,x.time_zone,s.state,x.created_at,x.cancelled_at
 from sv_private.visitor_preregistrations x join public.posts p on p.organization_id=x.organization_id and p.site_id=x.site_id and p.id=x.post_id
 cross join lateral(select case when exists(select 1 from sv_private.visitor_visits v where v.preregistration_id=x.id) then 'arrived' when x.cancelled_at is not null then 'cancelled' when statement_timestamp()>=x.ends_at then 'expired' when statement_timestamp()>=x.starts_at then 'active' else 'planned' end as state) s
 where x.organization_id=p_org and x.site_id=p_site and (p_state='all' or s.state=p_state)
 and (p_after is null or (x.starts_at,x.id)>(cursor_at,p_after)) order by x.starts_at,x.id limit 100;
end $$;
create or replace function public.get_visitor_invitation_history(p_org uuid,p_site uuid,p_preregistration uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare r sv_private.visitor_preregistrations%rowtype;s text;p jsonb;
begin
 if not sv_private.preregistration_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 select * into r from sv_private.visitor_preregistrations x where x.organization_id=p_org and x.site_id=p_site and x.id=p_preregistration;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 s:=case when exists(select 1 from sv_private.visitor_visits v where v.preregistration_id=r.id) then 'arrived' when r.cancelled_at is not null then 'cancelled' when statement_timestamp()>=r.ends_at then 'expired' when statement_timestamp()>=r.starts_at then 'active' else 'planned' end;
 select coalesce(jsonb_agg(jsonb_build_object('invitation_id',i.id,'ordinal',i.ordinal,'issued_at',i.issued_at,'revoked_at',i.revoked_at,'state',case when i.revoked_at is not null then 'revoked' when s in ('expired','cancelled','arrived') then s else 'issued' end) order by i.issued_at,i.id),'[]'::jsonb)
 into p from sv_private.visitor_invitations i where i.organization_id=p_org and i.site_id=p_site and i.preregistration_id=r.id;
 return jsonb_build_object('preregistration_id',r.id,'visitor_name',r.visitor_name,'purpose',r.purpose,'starts_at',r.starts_at,'ends_at',r.ends_at,'time_zone',r.time_zone,'state',s,'invitations',p);
end $$;
revoke all on function sv_private.guard_arrival_link(),public.confirm_visitor_arrival(uuid,uuid,uuid,uuid,boolean) from public,anon,authenticated,service_role;
grant execute on function public.confirm_visitor_arrival(uuid,uuid,uuid,uuid,boolean) to authenticated;
commit;
