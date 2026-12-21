-- F19.02: immutable observations of receipt; one parcel per record, no delivery decision.
begin;
create table sv_private.parcel_receipts(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,post_id uuid not null,
 receiving_point_id uuid not null,shift_id uuid not null,actor_user_id uuid not null,request_id uuid not null,
 parcel_kind text not null check(parcel_kind in ('envelope','box','bag','other')),
 observed_condition text not null check(observed_condition in ('intact','damaged','unknown')),
 destination_code text not null check(destination_code ~ '^[A-Z0-9][A-Z0-9-]{0,31}$'),
 document_kind text not null check(document_kind in ('none','carrier_label','delivery_note')),
 document_ref text,
 recorded_at timestamptz not null default clock_timestamp() check(isfinite(recorded_at)),
 unique(organization_id,actor_user_id,request_id),unique(organization_id,site_id,id),
 foreign key(organization_id,site_id,post_id,receiving_point_id) references sv_private.parcel_receiving_points(organization_id,site_id,post_id,id),
 foreign key(organization_id,site_id,post_id,shift_id,actor_user_id) references sv_private.work_shifts(organization_id,site_id,post_id,id,user_id),
 check((document_kind='none' and document_ref is null) or (document_kind<>'none' and document_ref is not null and document_ref ~ '^[A-Z0-9][A-Z0-9-]{0,31}$'))
);
create index parcel_receipt_shift_recent on sv_private.parcel_receipts(organization_id,shift_id,recorded_at desc,id);
create index parcel_receipt_site_recent on sv_private.parcel_receipts(organization_id,site_id,recorded_at desc,id);
alter table sv_private.parcel_receipts enable row level security;
revoke all on sv_private.parcel_receipts from public,anon,authenticated,service_role;
create function sv_private.guard_parcel_receipt() returns trigger language plpgsql set search_path='' as $$
begin
 raise exception 'Immutable parcel receipt' using errcode='55000';
end $$;
create trigger parcel_receipt_immutable before update or delete on sv_private.parcel_receipts for each row execute function sv_private.guard_parcel_receipt();
create function sv_private.lock_parcel_operator_shift(p_org uuid,p_shift uuid) returns sv_private.work_shifts
language plpgsql set search_path='' as $$
declare s sv_private.work_shifts%rowtype;
begin
 s:=sv_private.visitor_lock_shift(p_org,p_shift);
 perform 1 from public.organizations where id=p_org and status='active' for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organization_modules where organization_id=p_org and module_key='parcels' and enabled for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.sites where organization_id=p_org and id=s.site_id for share;
 if not found or sv_private.patrol_is_operator(p_org) is not true then raise exception 'Forbidden' using errcode='42501';end if;
 return s;
end $$;
create function sv_private.read_parcel_operator_shift(p_org uuid,p_shift uuid) returns sv_private.work_shifts
language plpgsql stable set search_path='' as $$
declare s sv_private.work_shifts%rowtype;
begin
 if sv_private.patrol_is_operator(p_org) is not true or not exists(select 1 from public.organizations where id=p_org and status='active')
 or not exists(select 1 from public.organization_modules where organization_id=p_org and module_key='parcels' and enabled) then raise exception 'Forbidden' using errcode='42501';end if;
 select * into s from sv_private.work_shifts x where x.organization_id=p_org and x.id=p_shift and x.user_id=auth.uid();
 if not found or sv_private.patrol_has_assignment(s) is not true or sv_private.patrol_shift_open(s,statement_timestamp()) is not true then raise exception 'Forbidden shift' using errcode='42501';end if;
 return s;
end $$;
create function public.can_receive_parcels(p_org uuid,p_shift uuid) returns boolean
language plpgsql stable security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;
begin
 s:=sv_private.read_parcel_operator_shift(p_org,p_shift);
 return exists(select 1 from sv_private.parcel_receiving_points p where p.organization_id=p_org and p.site_id=s.site_id and p.post_id=s.post_id and p.retired_at is null);
end $$;
create function public.record_parcel_receipt(p_org uuid,p_shift uuid,p_request uuid,p_kind text,p_condition text,p_destination text,p_document_kind text,p_document_ref text,p_confirm boolean) returns uuid
language plpgsql security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;r sv_private.parcel_receipts%rowtype;p sv_private.parcel_receiving_points%rowtype;
 v_destination text:=upper(btrim(p_destination));v_ref text:=upper(btrim(p_document_ref));t timestamptz;
begin
 if p_shift is null or p_request is null or p_confirm is distinct from true
 or p_kind is null or p_kind not in ('envelope','box','bag','other')
 or p_condition is null or p_condition not in ('intact','damaged','unknown')
 or p_destination is null or char_length(p_destination)>64 or btrim(p_destination)!~'^[A-Za-z0-9][A-Za-z0-9-]{0,31}$'
 or p_document_kind is null or p_document_kind not in ('none','carrier_label','delivery_note')
 or (p_document_kind='none' and p_document_ref is not null)
 or (p_document_kind<>'none' and (p_document_ref is null or char_length(p_document_ref)>64 or btrim(p_document_ref)!~'^[A-Za-z0-9][A-Za-z0-9-]{0,31}$'))
 then raise exception 'Invalid receipt' using errcode='22023';end if;
 s:=sv_private.lock_parcel_operator_shift(p_org,p_shift);
 if sv_private.patrol_shift_open(s,clock_timestamp()) is not true then raise exception 'Receipt unavailable' using errcode='55000';end if;
 select * into r from sv_private.parcel_receipts x where x.organization_id=p_org and x.actor_user_id=auth.uid() and x.request_id=p_request;
 if found then
  if (r.shift_id,r.parcel_kind,r.observed_condition,r.destination_code,r.document_kind,r.document_ref) is distinct from (s.id,p_kind,p_condition,v_destination,p_document_kind,v_ref) then raise exception 'Request conflict' using errcode='23505';end if;
  return r.id;
 end if;
 select * into p from sv_private.parcel_receiving_points x where x.organization_id=p_org and x.site_id=s.site_id and x.post_id=s.post_id and x.retired_at is null for share;
 t:=clock_timestamp();
 if p.id is null or sv_private.patrol_shift_open(s,t) is not true then raise exception 'Receipt unavailable' using errcode='55000';end if;
 insert into sv_private.parcel_receipts(organization_id,site_id,post_id,receiving_point_id,shift_id,actor_user_id,request_id,parcel_kind,observed_condition,destination_code,document_kind,document_ref,recorded_at)
 values(p_org,s.site_id,s.post_id,p.id,s.id,auth.uid(),p_request,p_kind,p_condition,v_destination,p_document_kind,v_ref,t)
 on conflict(organization_id,actor_user_id,request_id) do nothing returning * into r;
 if not found then
  select * into r from sv_private.parcel_receipts x where x.organization_id=p_org and x.actor_user_id=auth.uid() and x.request_id=p_request;
  if not found or (r.shift_id,r.parcel_kind,r.observed_condition,r.destination_code,r.document_kind,r.document_ref) is distinct from (s.id,p_kind,p_condition,v_destination,p_document_kind,v_ref) then raise exception 'Request conflict' using errcode='23505';end if;
  return r.id;
 end if;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'record','parcel_receipt',r.id::text,jsonb_build_object('site_id',s.site_id,'post_id',s.post_id,'shift_id',s.id,'receiving_point_id',p.id,'parcel_kind',p_kind,'document_kind',p_document_kind));
 return r.id;
end $$;
create function public.list_shift_parcel_receipts(p_org uuid,p_shift uuid)
returns table(receipt_id uuid,parcel_kind text,observed_condition text,destination_code text,document_kind text,document_ref text,recorded_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;
begin
 s:=sv_private.read_parcel_operator_shift(p_org,p_shift);
 return query select r.id,r.parcel_kind,r.observed_condition,r.destination_code,r.document_kind,r.document_ref,r.recorded_at
 from sv_private.parcel_receipts r
 where r.organization_id=p_org and r.site_id=s.site_id and r.post_id=s.post_id and r.shift_id=s.id and r.actor_user_id=auth.uid()
 order by r.recorded_at desc,r.id limit 20;
end $$;
revoke all on function sv_private.guard_parcel_receipt(),sv_private.lock_parcel_operator_shift(uuid,uuid),sv_private.read_parcel_operator_shift(uuid,uuid),public.can_receive_parcels(uuid,uuid),public.record_parcel_receipt(uuid,uuid,uuid,text,text,text,text,text,boolean),public.list_shift_parcel_receipts(uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.can_receive_parcels(uuid,uuid),public.record_parcel_receipt(uuid,uuid,uuid,text,text,text,text,text,boolean),public.list_shift_parcel_receipts(uuid,uuid) to authenticated;
commit;
