-- F11.02: revocable opaque references and shift-scoped consultation, no admission.
begin;
create table sv_private.visitor_invitations(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,post_id uuid not null,preregistration_id uuid not null,
 ordinal integer not null check(ordinal between 1 and 10),reference_hash bytea not null unique check(octet_length(reference_hash)=32),created_by uuid not null,request_id uuid not null,
 issued_at timestamptz not null default clock_timestamp(),revoked_at timestamptz,revoked_by uuid,
 foreign key(organization_id,site_id,post_id,preregistration_id) references sv_private.visitor_preregistrations(organization_id,site_id,post_id,id),
 unique(organization_id,created_by,request_id),unique(preregistration_id,ordinal),check((revoked_at is null)=(revoked_by is null))
);
create unique index visitor_one_live_invitation on sv_private.visitor_invitations(preregistration_id) where revoked_at is null;
create index visitor_invitations_history on sv_private.visitor_invitations(organization_id,preregistration_id,issued_at,id);
alter table sv_private.visitor_invitations enable row level security;
revoke all on sv_private.visitor_invitations from public,anon,authenticated,service_role;
create function sv_private.guard_visitor_invitation() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='DELETE' then raise exception 'Immutable invitation' using errcode='55000';end if;
 if (new.id,new.organization_id,new.site_id,new.post_id,new.preregistration_id,new.ordinal,new.reference_hash,new.created_by,new.request_id,new.issued_at)
 is distinct from (old.id,old.organization_id,old.site_id,old.post_id,old.preregistration_id,old.ordinal,old.reference_hash,old.created_by,old.request_id,old.issued_at)
 or old.revoked_at is not null or new.revoked_at is null or new.revoked_by is null then raise exception 'Immutable invitation' using errcode='55000';end if;
 return new;
end $$;
create trigger visitor_invitation_immutable before update or delete on sv_private.visitor_invitations for each row execute function sv_private.guard_visitor_invitation();
create function public.issue_visitor_invitation(p_org uuid,p_site uuid,p_preregistration uuid,p_request uuid) returns jsonb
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
 if r.cancelled_at is not null or r.ends_at<=clock_timestamp() then raise exception 'Preregistration unavailable' using errcode='55000';end if;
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
create function public.revoke_visitor_invitation(p_org uuid,p_site uuid,p_preregistration uuid,p_invitation uuid) returns void
language plpgsql security definer set search_path='' as $$
declare i sv_private.visitor_invitations%rowtype;
begin
 perform sv_private.lock_preregistration_manager(p_org,p_site);
 perform 1 from sv_private.visitor_preregistrations r where r.organization_id=p_org and r.site_id=p_site and r.id=p_preregistration for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 select * into i from sv_private.visitor_invitations x where x.organization_id=p_org and x.site_id=p_site and x.preregistration_id=p_preregistration and x.id=p_invitation for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if i.revoked_at is not null then return;end if;
 update sv_private.visitor_invitations x set revoked_at=clock_timestamp(),revoked_by=auth.uid() where x.id=i.id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'revoke','visitor_invitation',i.id::text,jsonb_build_object('site_id',p_site,'preregistration_id',p_preregistration));
end $$;
create function public.get_visitor_invitation_history(p_org uuid,p_site uuid,p_preregistration uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare r sv_private.visitor_preregistrations%rowtype;s text;p jsonb;
begin
 if not sv_private.preregistration_access(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 select * into r from sv_private.visitor_preregistrations x where x.organization_id=p_org and x.site_id=p_site and x.id=p_preregistration;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 s:=case when r.cancelled_at is not null then 'cancelled' when statement_timestamp()>=r.ends_at then 'expired' when statement_timestamp()>=r.starts_at then 'active' else 'planned' end;
 select coalesce(jsonb_agg(jsonb_build_object('invitation_id',i.id,'ordinal',i.ordinal,'issued_at',i.issued_at,'revoked_at',i.revoked_at,'state',case when i.revoked_at is not null then 'revoked' when s in ('expired','cancelled') then s else 'issued' end) order by i.issued_at,i.id),'[]'::jsonb)
 into p from sv_private.visitor_invitations i where i.organization_id=p_org and i.site_id=p_site and i.preregistration_id=r.id;
 return jsonb_build_object('preregistration_id',r.id,'visitor_name',r.visitor_name,'purpose',r.purpose,'starts_at',r.starts_at,'ends_at',r.ends_at,'time_zone',r.time_zone,'state',s,'invitations',p);
end $$;
create function sv_private.preregistration_operator_shift(p_org uuid,p_shift uuid) returns sv_private.work_shifts
language plpgsql stable set search_path='' as $$
declare s sv_private.work_shifts%rowtype;
begin
 if not sv_private.patrol_is_operator(p_org) or not exists(select 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='preregistration' and m.enabled) then raise exception 'Forbidden' using errcode='42501';end if;
 select * into s from sv_private.work_shifts x where x.organization_id=p_org and x.id=p_shift and x.user_id=auth.uid();
 if not found or not sv_private.patrol_has_assignment(s) or not sv_private.patrol_shift_open(s,statement_timestamp()) then raise exception 'Forbidden shift' using errcode='42501';end if;
 return s;
end $$;
create function public.list_shift_visitor_invitations(p_org uuid,p_shift uuid,p_offset integer)
returns table(preregistration_id uuid,visitor_name text,purpose text,starts_at timestamptz,ends_at timestamptz,time_zone text,state text)
language plpgsql stable security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;
begin
 s:=sv_private.preregistration_operator_shift(p_org,p_shift);
 if p_offset is null or p_offset<0 or p_offset>100000 then raise exception 'Invalid page' using errcode='22023';end if;
 return query select r.id,r.visitor_name,r.purpose,r.starts_at,r.ends_at,r.time_zone,case when r.starts_at<=statement_timestamp() then 'active' else 'planned' end
 from sv_private.visitor_preregistrations r where r.organization_id=p_org and r.site_id=s.site_id and r.post_id=s.post_id and r.cancelled_at is null
 and r.ends_at>statement_timestamp() and r.starts_at<s.ends_at and r.ends_at>s.starts_at
 and exists(select 1 from sv_private.visitor_invitations i where i.preregistration_id=r.id and i.revoked_at is null)
 order by r.starts_at,r.id offset p_offset limit 21;
end $$;
create function public.resolve_visitor_invitation(p_org uuid,p_shift uuid,p_reference uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;r jsonb;
begin
 s:=sv_private.preregistration_operator_shift(p_org,p_shift);
 if p_reference is null then raise exception 'Invalid reference' using errcode='22023';end if;
 select jsonb_build_object('preregistration_id',p.id,'invitation_id',i.id,'visitor_name',p.visitor_name,'purpose',p.purpose,'starts_at',p.starts_at,'ends_at',p.ends_at,'time_zone',p.time_zone)
 into r from sv_private.visitor_invitations i join sv_private.visitor_preregistrations p on p.id=i.preregistration_id
 where i.reference_hash=sha256(convert_to(p_reference::text,'UTF8')) and i.organization_id=p_org and i.site_id=s.site_id and i.post_id=s.post_id
 and i.revoked_at is null and p.cancelled_at is null and statement_timestamp()>=p.starts_at and statement_timestamp()<p.ends_at;
 return r;
end $$;
revoke all on function sv_private.guard_visitor_invitation(),sv_private.preregistration_operator_shift(uuid,uuid),
 public.issue_visitor_invitation(uuid,uuid,uuid,uuid),public.revoke_visitor_invitation(uuid,uuid,uuid,uuid),public.get_visitor_invitation_history(uuid,uuid,uuid),
 public.list_shift_visitor_invitations(uuid,uuid,integer),public.resolve_visitor_invitation(uuid,uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.issue_visitor_invitation(uuid,uuid,uuid,uuid),public.revoke_visitor_invitation(uuid,uuid,uuid,uuid),public.get_visitor_invitation_history(uuid,uuid,uuid),
 public.list_shift_visitor_invitations(uuid,uuid,integer),public.resolve_visitor_invitation(uuid,uuid,uuid) to authenticated;
commit;
