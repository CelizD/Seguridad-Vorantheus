-- F19.03: scoped administrative permission and observed release; no automatic identity verification.
begin;
alter table sv_private.parcel_receipts add constraint parcel_receipt_post_scope unique(organization_id,site_id,post_id,id);
create table sv_private.parcel_delivery_authorizations(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,post_id uuid not null,receipt_id uuid not null,
 valid_minutes integer not null check(valid_minutes between 15 and 480),created_at timestamptz not null,expires_at timestamptz not null,
 created_by uuid not null,request_id uuid not null,revoked_at timestamptz,revoked_by uuid,
 delivery_id uuid unique,delivered_at timestamptz,delivered_by uuid,delivery_shift_id uuid,delivery_request_id uuid,
 unique(organization_id,created_by,request_id),unique(organization_id,delivered_by,delivery_request_id),
 foreign key(organization_id,site_id,post_id,receipt_id) references sv_private.parcel_receipts(organization_id,site_id,post_id,id),
 foreign key(organization_id,site_id,post_id,delivery_shift_id,delivered_by) references sv_private.work_shifts(organization_id,site_id,post_id,id,user_id),
 check(isfinite(created_at) and isfinite(expires_at) and expires_at=created_at+make_interval(mins=>valid_minutes)),
 check((revoked_at is null)=(revoked_by is null) and (revoked_at is null or (isfinite(revoked_at) and revoked_at>=created_at))),
 check((delivered_at is null and delivery_id is null and delivered_by is null and delivery_shift_id is null and delivery_request_id is null) or
 (delivered_at is not null and delivery_id is not null and delivered_by is not null and delivery_shift_id is not null and delivery_request_id is not null and isfinite(delivered_at) and delivered_at>=created_at and delivered_at<expires_at)),
 check(revoked_at is null or delivered_at is null)
);
-- A non-revoked authorization occupies the slot permanently once delivered.
create unique index parcel_delivery_current on sv_private.parcel_delivery_authorizations(organization_id,receipt_id) where revoked_at is null;
create index parcel_delivery_site_recent on sv_private.parcel_delivery_authorizations(organization_id,site_id,created_at desc,id);
alter table sv_private.parcel_delivery_authorizations enable row level security;
revoke all on sv_private.parcel_delivery_authorizations from public,anon,authenticated,service_role;
create function sv_private.guard_parcel_delivery_authorization() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='DELETE' then raise exception 'Immutable delivery authorization' using errcode='55000';end if;
 if (new.id,new.organization_id,new.site_id,new.post_id,new.receipt_id,new.valid_minutes,new.created_at,new.expires_at,new.created_by,new.request_id)
 is distinct from (old.id,old.organization_id,old.site_id,old.post_id,old.receipt_id,old.valid_minutes,old.created_at,old.expires_at,old.created_by,old.request_id)
 or old.revoked_at is not null or old.delivered_at is not null or (new.revoked_at is null and new.delivered_at is null) then raise exception 'Immutable delivery authorization' using errcode='55000';end if;
 return new;
end $$;
create trigger parcel_delivery_authorization_immutable before update or delete on sv_private.parcel_delivery_authorizations for each row execute function sv_private.guard_parcel_delivery_authorization();
create function public.create_parcel_delivery_authorization(p_org uuid,p_site uuid,p_receipt uuid,p_request uuid,p_minutes integer) returns uuid
language plpgsql security definer set search_path='' as $$
declare r sv_private.parcel_receipts%rowtype;a sv_private.parcel_delivery_authorizations%rowtype;t timestamptz;
begin
 perform sv_private.lock_parcel_manager(p_org,p_site);
 if p_receipt is null or p_request is null or p_minutes is null or p_minutes not between 15 and 480 then raise exception 'Invalid authorization' using errcode='22023';end if;
 select * into r from sv_private.parcel_receipts x where x.organization_id=p_org and x.site_id=p_site and x.id=p_receipt for update;
 if not found then raise exception 'Forbidden receipt' using errcode='42501';end if;
 select * into a from sv_private.parcel_delivery_authorizations x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
 if not found then
  if exists(select 1 from sv_private.parcel_delivery_authorizations x where x.organization_id=p_org and x.receipt_id=r.id and x.revoked_at is null) then raise exception 'Receipt already authorized or delivered' using errcode='55000';end if;
  t:=clock_timestamp();
  insert into sv_private.parcel_delivery_authorizations(organization_id,site_id,post_id,receipt_id,valid_minutes,created_at,expires_at,created_by,request_id)
  values(p_org,p_site,r.post_id,r.id,p_minutes,t,t+make_interval(mins=>p_minutes),auth.uid(),p_request)
  on conflict(organization_id,created_by,request_id) do nothing returning * into a;
  if found then
   insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
   values(p_org,'tenant',auth.uid(),'authorize','parcel_delivery',a.id::text,jsonb_build_object('site_id',p_site,'post_id',r.post_id,'receipt_id',r.id,'expires_at',a.expires_at));
   return a.id;
  end if;
  select * into a from sv_private.parcel_delivery_authorizations x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
 end if;
 if not found or (a.site_id,a.receipt_id,a.valid_minutes) is distinct from (p_site,p_receipt,p_minutes) then raise exception 'Request conflict' using errcode='23505';end if;
 return a.id;
end $$;
create function public.revoke_parcel_delivery_authorization(p_org uuid,p_site uuid,p_authorization uuid) returns void
language plpgsql security definer set search_path='' as $$
declare a sv_private.parcel_delivery_authorizations%rowtype;
begin
 perform sv_private.lock_parcel_manager(p_org,p_site);
 select * into a from sv_private.parcel_delivery_authorizations x where x.organization_id=p_org and x.site_id=p_site and x.id=p_authorization for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if a.revoked_at is not null then return;end if;
 if a.delivered_at is not null then raise exception 'Already delivered' using errcode='55000';end if;
 update sv_private.parcel_delivery_authorizations set revoked_at=greatest(clock_timestamp(),a.created_at),revoked_by=auth.uid() where id=a.id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'revoke','parcel_delivery',a.id::text,jsonb_build_object('site_id',p_site,'post_id',a.post_id,'receipt_id',a.receipt_id));
end $$;
create function public.list_parcel_custody(p_org uuid,p_site uuid,p_after uuid)
returns table(receipt_id uuid,post_name text,parcel_kind text,observed_condition text,destination_code text,recorded_at timestamptz,state text,authorization_id uuid,expires_at timestamptz,delivery_id uuid,delivered_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
begin
 if sv_private.has_role(p_org,array['owner','admin']) is not true or sv_private.parcel_receiving_point_access(p_org,p_site) is not true then raise exception 'Forbidden' using errcode='42501';end if;
 return query select r.id,p.name,r.parcel_kind,r.observed_condition,r.destination_code,r.recorded_at,
 case when a.delivered_at is not null then 'delivered' when a.id is null then 'received' when statement_timestamp()>=a.expires_at then 'expired' else 'authorized' end,
 a.id,a.expires_at,a.delivery_id,a.delivered_at
 from sv_private.parcel_receipts r join public.posts p on (p.organization_id,p.site_id,p.id)=(r.organization_id,r.site_id,r.post_id)
 left join lateral (select x.id,x.expires_at,x.delivery_id,x.delivered_at from sv_private.parcel_delivery_authorizations x where x.organization_id=r.organization_id and x.receipt_id=r.id and x.revoked_at is null order by x.created_at desc,x.id limit 1) a on true
 where r.organization_id=p_org and r.site_id=p_site and (p_after is null or r.id>p_after) order by r.id limit 51;
end $$;
create function public.validate_parcel_delivery(p_org uuid,p_shift uuid,p_authorization uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;a sv_private.parcel_delivery_authorizations%rowtype;r sv_private.parcel_receipts%rowtype;t timestamptz:=statement_timestamp();
begin
 s:=sv_private.read_parcel_operator_shift(p_org,p_shift);
 select * into a from sv_private.parcel_delivery_authorizations x where x.organization_id=p_org and x.site_id=s.site_id and x.post_id=s.post_id and x.id=p_authorization;
 if not found or a.revoked_at is not null or a.delivered_at is not null or t<a.created_at or t>=a.expires_at then raise exception 'Authorization unavailable' using errcode='55000';end if;
 select * into r from sv_private.parcel_receipts x where x.organization_id=p_org and x.site_id=s.site_id and x.post_id=s.post_id and x.id=a.receipt_id;
 if not found then raise exception 'Authorization unavailable' using errcode='55000';end if;
 return jsonb_build_object('authorization_id',a.id,'receipt_id',r.id,'parcel_kind',r.parcel_kind,'observed_condition',r.observed_condition,'destination_code',r.destination_code,'expires_at',a.expires_at);
end $$;
create function public.record_parcel_delivery(p_org uuid,p_shift uuid,p_request uuid,p_authorization uuid,p_confirm boolean) returns uuid
language plpgsql security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;a sv_private.parcel_delivery_authorizations%rowtype;t timestamptz;d uuid;
begin
 if p_shift is null or p_request is null or p_authorization is null or p_confirm is distinct from true then raise exception 'Invalid delivery' using errcode='22023';end if;
 s:=sv_private.lock_parcel_operator_shift(p_org,p_shift);
 if sv_private.patrol_shift_open(s,clock_timestamp()) is not true then raise exception 'Delivery unavailable' using errcode='55000';end if;
 select * into a from sv_private.parcel_delivery_authorizations x where x.organization_id=p_org and x.delivered_by=auth.uid() and x.delivery_request_id=p_request;
 if found then
  if (a.id,a.delivery_shift_id) is distinct from (p_authorization,s.id) then raise exception 'Request conflict' using errcode='23505';end if;
  return a.delivery_id;
 end if;
 select * into a from sv_private.parcel_delivery_authorizations x where x.organization_id=p_org and x.site_id=s.site_id and x.post_id=s.post_id and x.id=p_authorization;
 if not found then raise exception 'Authorization unavailable' using errcode='55000';end if;
 perform 1 from sv_private.parcel_receipts r where r.organization_id=p_org and r.site_id=s.site_id and r.post_id=s.post_id and r.id=a.receipt_id for update;
 if not found then raise exception 'Authorization unavailable' using errcode='55000';end if;
 select * into a from sv_private.parcel_delivery_authorizations x where x.organization_id=p_org and x.site_id=s.site_id and x.post_id=s.post_id and x.id=p_authorization for update;
 t:=clock_timestamp();
 if not found or a.revoked_at is not null or a.delivered_at is not null or t<a.created_at or t>=a.expires_at or sv_private.patrol_shift_open(s,t) is not true then raise exception 'Delivery unavailable' using errcode='55000';end if;
 d:=gen_random_uuid();
 update sv_private.parcel_delivery_authorizations set delivery_id=d,delivered_at=t,delivered_by=auth.uid(),delivery_shift_id=s.id,delivery_request_id=p_request where id=a.id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'deliver','parcel_delivery',a.id::text,jsonb_build_object('site_id',s.site_id,'post_id',s.post_id,'shift_id',s.id,'receipt_id',a.receipt_id,'delivery_id',d));
 return d;
end $$;
revoke all on function sv_private.guard_parcel_delivery_authorization(),public.create_parcel_delivery_authorization(uuid,uuid,uuid,uuid,integer),public.revoke_parcel_delivery_authorization(uuid,uuid,uuid),public.list_parcel_custody(uuid,uuid,uuid),public.validate_parcel_delivery(uuid,uuid,uuid),public.record_parcel_delivery(uuid,uuid,uuid,uuid,boolean) from public,anon,authenticated,service_role;
grant execute on function public.create_parcel_delivery_authorization(uuid,uuid,uuid,uuid,integer),public.revoke_parcel_delivery_authorization(uuid,uuid,uuid),public.list_parcel_custody(uuid,uuid,uuid),public.validate_parcel_delivery(uuid,uuid,uuid),public.record_parcel_delivery(uuid,uuid,uuid,uuid,boolean) to authenticated;
commit;
