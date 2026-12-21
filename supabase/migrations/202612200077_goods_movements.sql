-- F18.02: append-only observations, independent entry/exit; no inventory or access decision.
begin;
create table sv_private.goods_movements(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,post_id uuid not null,
 item_id uuid not null,shift_id uuid not null,actor_user_id uuid not null,request_id uuid not null,
 direction text not null check(direction in ('entry','exit')),
 quantity integer not null check(quantity between 1 and 100000),
 document_kind text not null check(document_kind in ('none','delivery_note','dispatch_note','internal_pass')),
 document_ref text,
 recorded_at timestamptz not null default clock_timestamp() check(isfinite(recorded_at)),
 unique(organization_id,actor_user_id,request_id),unique(organization_id,site_id,id),
 foreign key(organization_id,site_id,item_id) references sv_private.goods_catalog(organization_id,site_id,id),
 foreign key(organization_id,site_id,post_id) references public.posts(organization_id,site_id,id),
 foreign key(organization_id,site_id,post_id,shift_id,actor_user_id) references sv_private.work_shifts(organization_id,site_id,post_id,id,user_id),
 check((document_kind='none' and document_ref is null) or (document_kind<>'none' and document_ref is not null and document_ref ~ '^[A-Z0-9][A-Z0-9-]{0,31}$'))
);
create index goods_movement_shift_recent on sv_private.goods_movements(organization_id,shift_id,recorded_at desc,id);
create index goods_movement_site_recent on sv_private.goods_movements(organization_id,site_id,recorded_at desc,id);
alter table sv_private.goods_movements enable row level security;
revoke all on sv_private.goods_movements from public,anon,authenticated,service_role;
create function sv_private.guard_goods_movement() returns trigger language plpgsql set search_path='' as $$
begin
 raise exception 'Immutable goods movement' using errcode='55000';
end $$;
create trigger goods_movement_immutable before update or delete on sv_private.goods_movements for each row execute function sv_private.guard_goods_movement();
create function sv_private.lock_goods_operator_shift(p_org uuid,p_shift uuid) returns sv_private.work_shifts
language plpgsql set search_path='' as $$
declare s sv_private.work_shifts%rowtype;
begin
 s:=sv_private.visitor_lock_shift(p_org,p_shift);
 perform 1 from public.organizations where id=p_org and status='active' for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organization_modules where organization_id=p_org and module_key='asset_goods' and enabled for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.sites where organization_id=p_org and id=s.site_id for share;
 if not found or sv_private.patrol_is_operator(p_org) is not true then raise exception 'Forbidden' using errcode='42501';end if;
 return s;
end $$;
create function public.record_goods_movement(p_org uuid,p_shift uuid,p_request uuid,p_code text,p_direction text,p_quantity integer,p_document_kind text,p_document_ref text,p_confirm boolean) returns uuid
language plpgsql security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;c sv_private.goods_catalog%rowtype;m sv_private.goods_movements%rowtype;
 v_code text:=upper(btrim(p_code));v_ref text:=upper(btrim(p_document_ref));t timestamptz;
begin
 if p_shift is null or p_request is null or p_confirm is distinct from true
 or p_code is null or char_length(p_code)>64 or btrim(p_code)!~'^[A-Za-z0-9][A-Za-z0-9-]{0,31}$'
 or p_direction is null or p_direction not in ('entry','exit') or p_quantity is null or p_quantity not between 1 and 100000
 or p_document_kind is null or p_document_kind not in ('none','delivery_note','dispatch_note','internal_pass')
 or (p_document_kind='none' and p_document_ref is not null)
 or (p_document_kind<>'none' and (p_document_ref is null or char_length(p_document_ref)>64 or btrim(p_document_ref)!~'^[A-Za-z0-9][A-Za-z0-9-]{0,31}$'))
 then raise exception 'Invalid movement' using errcode='22023';end if;
 s:=sv_private.lock_goods_operator_shift(p_org,p_shift);
 select * into c from sv_private.goods_catalog x where x.organization_id=p_org and x.site_id=s.site_id and x.item_code=v_code for share;
 if not found then raise exception 'Item unavailable' using errcode='55000';end if;
 select * into m from sv_private.goods_movements x where x.organization_id=p_org and x.actor_user_id=auth.uid() and x.request_id=p_request;
 if found then
  if (m.shift_id,m.item_id,m.direction,m.quantity,m.document_kind,m.document_ref) is distinct from (s.id,c.id,p_direction,p_quantity,p_document_kind,v_ref) then raise exception 'Request conflict' using errcode='23505';end if;
  return m.id;
 end if;
 t:=clock_timestamp();
 if sv_private.patrol_shift_open(s,t) is not true or c.retired_at is not null then raise exception 'Movement unavailable' using errcode='55000';end if;
 insert into sv_private.goods_movements(organization_id,site_id,post_id,item_id,shift_id,actor_user_id,request_id,direction,quantity,document_kind,document_ref,recorded_at)
 values(p_org,s.site_id,s.post_id,c.id,s.id,auth.uid(),p_request,p_direction,p_quantity,p_document_kind,v_ref,t)
 on conflict(organization_id,actor_user_id,request_id) do nothing returning * into m;
 if not found then
  select * into m from sv_private.goods_movements x where x.organization_id=p_org and x.actor_user_id=auth.uid() and x.request_id=p_request;
  if not found or (m.shift_id,m.item_id,m.direction,m.quantity,m.document_kind,m.document_ref) is distinct from (s.id,c.id,p_direction,p_quantity,p_document_kind,v_ref) then raise exception 'Request conflict' using errcode='23505';end if;
  return m.id;
 end if;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'record','goods_movement',m.id::text,jsonb_build_object('site_id',s.site_id,'post_id',s.post_id,'shift_id',s.id,'item_id',c.id,'direction',p_direction,'document_kind',p_document_kind));
 return m.id;
end $$;
create function public.list_shift_goods_movements(p_org uuid,p_shift uuid)
returns table(movement_id uuid,item_code text,item_label text,item_kind text,unit text,direction text,quantity integer,document_kind text,document_ref text,recorded_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;
begin
 if sv_private.patrol_is_operator(p_org) is not true
 or not exists(select 1 from public.organizations where id=p_org and status='active')
 or not exists(select 1 from public.organization_modules where organization_id=p_org and module_key='asset_goods' and enabled) then raise exception 'Forbidden' using errcode='42501';end if;
 select * into s from sv_private.work_shifts x where x.organization_id=p_org and x.id=p_shift and x.user_id=auth.uid();
 if not found or sv_private.patrol_has_assignment(s) is not true or sv_private.patrol_shift_open(s,clock_timestamp()) is not true then raise exception 'Forbidden shift' using errcode='42501';end if;
 return query select m.id,c.item_code,c.item_label,c.item_kind,c.unit,m.direction,m.quantity,m.document_kind,m.document_ref,m.recorded_at
 from sv_private.goods_movements m join sv_private.goods_catalog c on (c.organization_id,c.site_id,c.id)=(m.organization_id,m.site_id,m.item_id)
 where m.organization_id=p_org and m.site_id=s.site_id and m.post_id=s.post_id and m.shift_id=s.id and m.actor_user_id=auth.uid()
 order by m.recorded_at desc,m.id limit 20;
end $$;
revoke all on function sv_private.guard_goods_movement(),sv_private.lock_goods_operator_shift(uuid,uuid),public.record_goods_movement(uuid,uuid,uuid,text,text,integer,text,text,boolean),public.list_shift_goods_movements(uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.record_goods_movement(uuid,uuid,uuid,text,text,integer,text,text,boolean),public.list_shift_goods_movements(uuid,uuid) to authenticated;
commit;
