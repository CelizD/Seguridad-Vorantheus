-- F18.03: human administrative pass, exact scope, one use, no physical automation.
begin;
create table sv_private.goods_authorizations(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,post_id uuid not null,item_id uuid not null,
 direction text not null check(direction in ('entry','exit')),quantity integer not null check(quantity between 1 and 100000),
 document_kind text not null check(document_kind in ('delivery_note','dispatch_note','internal_pass')),
 document_ref text not null check(document_ref ~ '^[A-Z0-9][A-Z0-9-]{0,31}$'),
 valid_minutes integer not null check(valid_minutes between 15 and 480),created_at timestamptz not null,expires_at timestamptz not null,
 created_by uuid not null,request_id uuid not null,revoked_at timestamptz,revoked_by uuid,consumed_at timestamptz,consumed_movement_id uuid,
 unique(organization_id,created_by,request_id),unique(id,consumed_movement_id),
 unique(organization_id,site_id,post_id,id,item_id,direction,quantity,document_kind,document_ref),
 foreign key(organization_id,site_id,item_id) references sv_private.goods_catalog(organization_id,site_id,id),
 foreign key(organization_id,site_id,post_id) references public.posts(organization_id,site_id,id),
 check(isfinite(created_at) and isfinite(expires_at) and expires_at=created_at+make_interval(mins=>valid_minutes)),
 check((revoked_at is null)=(revoked_by is null) and (revoked_at is null or (isfinite(revoked_at) and revoked_at>=created_at))),
 check((consumed_at is null)=(consumed_movement_id is null) and (consumed_at is null or (isfinite(consumed_at) and consumed_at>=created_at and consumed_at<expires_at))),
 check(revoked_at is null or consumed_at is null)
);
create index goods_authorization_site_recent on sv_private.goods_authorizations(organization_id,site_id,created_at desc,id);
alter table sv_private.goods_authorizations enable row level security;
revoke all on sv_private.goods_authorizations from public,anon,authenticated,service_role;
alter table sv_private.goods_movements add column authorization_id uuid,
 add constraint goods_movement_authorization_document check(authorization_id is null or (document_kind<>'none' and document_ref is not null)),
 add constraint goods_movement_authorization_single unique(authorization_id),
 add constraint goods_movement_authorization_pair unique(authorization_id,id),
 add constraint goods_movement_authorization_scope foreign key(organization_id,site_id,post_id,authorization_id,item_id,direction,quantity,document_kind,document_ref)
 references sv_private.goods_authorizations(organization_id,site_id,post_id,id,item_id,direction,quantity,document_kind,document_ref),
 add constraint goods_movement_authorization_reciprocal foreign key(authorization_id,id) references sv_private.goods_authorizations(id,consumed_movement_id) deferrable initially deferred;
alter table sv_private.goods_authorizations add constraint goods_authorization_movement_reciprocal foreign key(id,consumed_movement_id) references sv_private.goods_movements(authorization_id,id) deferrable initially deferred;
create function sv_private.guard_goods_authorization() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='DELETE' then raise exception 'Immutable authorization' using errcode='55000';end if;
 if (new.id,new.organization_id,new.site_id,new.post_id,new.item_id,new.direction,new.quantity,new.document_kind,new.document_ref,new.valid_minutes,new.created_at,new.expires_at,new.created_by,new.request_id)
 is distinct from (old.id,old.organization_id,old.site_id,old.post_id,old.item_id,old.direction,old.quantity,old.document_kind,old.document_ref,old.valid_minutes,old.created_at,old.expires_at,old.created_by,old.request_id)
 or old.revoked_at is not null or old.consumed_at is not null or (new.revoked_at is null and new.consumed_at is null) then raise exception 'Immutable authorization' using errcode='55000';end if;
 if new.consumed_at is not null and not exists(select 1 from sv_private.goods_movements m where m.authorization_id=new.id and m.id=new.consumed_movement_id and m.recorded_at=new.consumed_at) then raise exception 'Inconsistent authorization receipt' using errcode='55000';end if;
 return new;
end $$;
create trigger goods_authorization_immutable before update or delete on sv_private.goods_authorizations for each row execute function sv_private.guard_goods_authorization();
create function public.create_goods_authorization(p_org uuid,p_site uuid,p_post uuid,p_request uuid,p_code text,p_direction text,p_quantity integer,p_document_kind text,p_document_ref text,p_minutes integer) returns uuid
language plpgsql security definer set search_path='' as $$
declare a sv_private.goods_authorizations%rowtype;c sv_private.goods_catalog%rowtype;t timestamptz;v_code text:=upper(btrim(p_code));v_ref text:=upper(btrim(p_document_ref));
begin
 perform sv_private.lock_goods_catalog_manager(p_org,p_site);
 if p_post is null or p_request is null or p_code is null or char_length(p_code)>64 or btrim(p_code)!~'^[A-Za-z0-9][A-Za-z0-9-]{0,31}$'
 or p_direction is null or p_direction not in ('entry','exit') or p_quantity is null or p_quantity not between 1 and 100000
 or p_document_kind is null or p_document_kind not in ('delivery_note','dispatch_note','internal_pass')
 or p_document_ref is null or char_length(p_document_ref)>64 or btrim(p_document_ref)!~'^[A-Za-z0-9][A-Za-z0-9-]{0,31}$'
 or p_minutes is null or p_minutes not between 15 and 480 then raise exception 'Invalid authorization' using errcode='22023';end if;
 perform 1 from public.posts p where p.organization_id=p_org and p.site_id=p_site and p.id=p_post for share;
 if not found then raise exception 'Forbidden post' using errcode='42501';end if;
 select * into c from sv_private.goods_catalog x where x.organization_id=p_org and x.site_id=p_site and x.item_code=v_code for share;
 if not found then raise exception 'Unavailable item' using errcode='55000';end if;
 select * into a from sv_private.goods_authorizations x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
 if not found then
  if c.retired_at is not null then raise exception 'Unavailable item' using errcode='55000';end if;
  t:=clock_timestamp();
  insert into sv_private.goods_authorizations(organization_id,site_id,post_id,item_id,direction,quantity,document_kind,document_ref,valid_minutes,created_at,expires_at,created_by,request_id)
  values(p_org,p_site,p_post,c.id,p_direction,p_quantity,p_document_kind,v_ref,p_minutes,t,t+make_interval(mins=>p_minutes),auth.uid(),p_request)
  on conflict(organization_id,created_by,request_id) do nothing returning * into a;
  if found then
   insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
   values(p_org,'tenant',auth.uid(),'create','goods_authorization',a.id::text,jsonb_build_object('site_id',p_site,'post_id',p_post,'item_id',c.id,'direction',p_direction,'document_kind',p_document_kind,'expires_at',a.expires_at));
   return a.id;
  end if;
  select * into a from sv_private.goods_authorizations x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
 end if;
 if not found or (a.site_id,a.post_id,a.item_id,a.direction,a.quantity,a.document_kind,a.document_ref,a.valid_minutes) is distinct from (p_site,p_post,c.id,p_direction,p_quantity,p_document_kind,v_ref,p_minutes) then raise exception 'Request conflict' using errcode='23505';end if;
 return a.id;
end $$;
create function public.revoke_goods_authorization(p_org uuid,p_site uuid,p_authorization uuid) returns void
language plpgsql security definer set search_path='' as $$
declare a sv_private.goods_authorizations%rowtype;
begin
 perform sv_private.lock_goods_catalog_manager(p_org,p_site);
 select * into a from sv_private.goods_authorizations x where x.organization_id=p_org and x.site_id=p_site and x.id=p_authorization for update;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 if a.revoked_at is not null then return;end if;
 if a.consumed_at is not null then raise exception 'Authorization consumed' using errcode='55000';end if;
 update sv_private.goods_authorizations set revoked_at=greatest(clock_timestamp(),a.created_at),revoked_by=auth.uid() where id=a.id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'revoke','goods_authorization',a.id::text,jsonb_build_object('site_id',p_site,'post_id',a.post_id));
end $$;
create function public.list_goods_authorizations(p_org uuid,p_site uuid)
returns table(authorization_id uuid,post_name text,item_code text,item_label text,item_kind text,unit text,direction text,quantity integer,document_kind text,document_ref text,created_at timestamptz,expires_at timestamptz,state text,movement_id uuid)
language plpgsql stable security definer set search_path='' as $$
begin
 if sv_private.has_role(p_org,array['owner','admin']) is not true or sv_private.goods_catalog_access(p_org,p_site) is not true then raise exception 'Forbidden' using errcode='42501';end if;
 return query select a.id,p.name,c.item_code,c.item_label,c.item_kind,c.unit,a.direction,a.quantity,a.document_kind,a.document_ref,a.created_at,a.expires_at,
 case when a.consumed_at is not null then 'consumed' when a.revoked_at is not null then 'revoked' when statement_timestamp()>=a.expires_at then 'expired' when c.retired_at is not null then 'unavailable' else 'available' end,a.consumed_movement_id
 from sv_private.goods_authorizations a join sv_private.goods_catalog c on (c.organization_id,c.site_id,c.id)=(a.organization_id,a.site_id,a.item_id)
 join public.posts p on (p.organization_id,p.site_id,p.id)=(a.organization_id,a.site_id,a.post_id)
 where a.organization_id=p_org and a.site_id=p_site order by a.created_at desc,a.id limit 50;
end $$;
create function public.validate_goods_authorization(p_org uuid,p_shift uuid,p_authorization uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;a sv_private.goods_authorizations%rowtype;c sv_private.goods_catalog%rowtype;t timestamptz:=statement_timestamp();
begin
 if sv_private.patrol_is_operator(p_org) is not true or not exists(select 1 from public.organizations where id=p_org and status='active')
 or not exists(select 1 from public.organization_modules where organization_id=p_org and module_key='asset_goods' and enabled) then raise exception 'Forbidden' using errcode='42501';end if;
 select * into s from sv_private.work_shifts x where x.organization_id=p_org and x.id=p_shift and x.user_id=auth.uid();
 if not found or sv_private.patrol_has_assignment(s) is not true or sv_private.patrol_shift_open(s,t) is not true then raise exception 'Forbidden shift' using errcode='42501';end if;
 select * into a from sv_private.goods_authorizations x where x.organization_id=p_org and x.site_id=s.site_id and x.post_id=s.post_id and x.id=p_authorization;
 if not found or a.revoked_at is not null or a.consumed_at is not null or t<a.created_at or t>=a.expires_at then raise exception 'Authorization unavailable' using errcode='55000';end if;
 select * into c from sv_private.goods_catalog x where x.organization_id=p_org and x.site_id=s.site_id and x.id=a.item_id and x.retired_at is null;
 if not found then raise exception 'Authorization unavailable' using errcode='55000';end if;
 return jsonb_build_object('authorization_id',a.id,'item_code',c.item_code,'item_label',c.item_label,'item_kind',c.item_kind,'unit',c.unit,'direction',a.direction,'quantity',a.quantity,'document_kind',a.document_kind,'document_ref',a.document_ref,'expires_at',a.expires_at);
end $$;
create function sv_private.record_goods_movement_checked(p_org uuid,p_shift uuid,p_request uuid,p_code text,p_direction text,p_quantity integer,p_document_kind text,p_document_ref text,p_confirm boolean,p_authorization uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare s sv_private.work_shifts%rowtype;c sv_private.goods_catalog%rowtype;m sv_private.goods_movements%rowtype;a sv_private.goods_authorizations%rowtype;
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
  if (m.shift_id,m.item_id,m.direction,m.quantity,m.document_kind,m.document_ref,m.authorization_id) is distinct from (s.id,c.id,p_direction,p_quantity,p_document_kind,v_ref,p_authorization) then raise exception 'Request conflict' using errcode='23505';end if;
  return m.id;
 end if;
 if p_authorization is not null then
  select * into a from sv_private.goods_authorizations x where x.organization_id=p_org and x.site_id=s.site_id and x.post_id=s.post_id and x.id=p_authorization for update;
  if not found or a.revoked_at is not null or a.consumed_at is not null or (a.item_id,a.direction,a.quantity,a.document_kind,a.document_ref) is distinct from (c.id,p_direction,p_quantity,p_document_kind,v_ref) then raise exception 'Authorization unavailable' using errcode='55000';end if;
 end if;
 t:=clock_timestamp();
 if p_authorization is not null and (t<a.created_at or t>=a.expires_at) then raise exception 'Authorization unavailable' using errcode='55000';end if;
 if sv_private.patrol_shift_open(s,t) is not true or c.retired_at is not null then raise exception 'Movement unavailable' using errcode='55000';end if;
 insert into sv_private.goods_movements(organization_id,site_id,post_id,item_id,shift_id,actor_user_id,request_id,direction,quantity,document_kind,document_ref,recorded_at,authorization_id)
 values(p_org,s.site_id,s.post_id,c.id,s.id,auth.uid(),p_request,p_direction,p_quantity,p_document_kind,v_ref,t,p_authorization)
 on conflict(organization_id,actor_user_id,request_id) do nothing returning * into m;
 if not found then
  select * into m from sv_private.goods_movements x where x.organization_id=p_org and x.actor_user_id=auth.uid() and x.request_id=p_request;
  if not found or (m.shift_id,m.item_id,m.direction,m.quantity,m.document_kind,m.document_ref,m.authorization_id) is distinct from (s.id,c.id,p_direction,p_quantity,p_document_kind,v_ref,p_authorization) then raise exception 'Request conflict' using errcode='23505';end if;
  return m.id;
 end if;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'record','goods_movement',m.id::text,jsonb_build_object('site_id',s.site_id,'post_id',s.post_id,'shift_id',s.id,'item_id',c.id,'direction',p_direction,'document_kind',p_document_kind));
 if p_authorization is not null then
  update sv_private.goods_authorizations set consumed_at=t,consumed_movement_id=m.id where id=a.id;
  insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
  values(p_org,'tenant',auth.uid(),'consume','goods_authorization',a.id::text,jsonb_build_object('site_id',s.site_id,'post_id',s.post_id,'movement_id',m.id));
 end if;
 return m.id;
end $$;
create or replace function public.record_goods_movement(p_org uuid,p_shift uuid,p_request uuid,p_code text,p_direction text,p_quantity integer,p_document_kind text,p_document_ref text,p_confirm boolean) returns uuid
language sql security definer set search_path='' as $$
 select sv_private.record_goods_movement_checked(p_org,p_shift,p_request,p_code,p_direction,p_quantity,p_document_kind,p_document_ref,p_confirm,null)
$$;
create function public.record_authorized_goods_movement(p_org uuid,p_shift uuid,p_request uuid,p_code text,p_direction text,p_quantity integer,p_document_kind text,p_document_ref text,p_confirm boolean,p_authorization uuid) returns uuid
language plpgsql security definer set search_path='' as $$
begin
 if p_authorization is null then raise exception 'Authorization required' using errcode='22023';end if;
 return sv_private.record_goods_movement_checked(p_org,p_shift,p_request,p_code,p_direction,p_quantity,p_document_kind,p_document_ref,p_confirm,p_authorization);
end $$;
create function public.list_shift_goods_movement_access(p_org uuid,p_shift uuid)
returns table(movement_id uuid,item_code text,item_label text,item_kind text,unit text,direction text,quantity integer,document_kind text,document_ref text,recorded_at timestamptz,authorization_id uuid)
language sql stable security definer set search_path='' as $$
 select x.*,m.authorization_id from public.list_shift_goods_movements(p_org,p_shift) x join sv_private.goods_movements m on m.organization_id=p_org and m.id=x.movement_id order by x.recorded_at desc,x.movement_id
$$;
revoke all on function sv_private.guard_goods_authorization(),sv_private.record_goods_movement_checked(uuid,uuid,uuid,text,text,integer,text,text,boolean,uuid),
 public.create_goods_authorization(uuid,uuid,uuid,uuid,text,text,integer,text,text,integer),public.revoke_goods_authorization(uuid,uuid,uuid),public.list_goods_authorizations(uuid,uuid),
 public.validate_goods_authorization(uuid,uuid,uuid),public.record_authorized_goods_movement(uuid,uuid,uuid,text,text,integer,text,text,boolean,uuid),public.list_shift_goods_movement_access(uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.create_goods_authorization(uuid,uuid,uuid,uuid,text,text,integer,text,text,integer),public.revoke_goods_authorization(uuid,uuid,uuid),public.list_goods_authorizations(uuid,uuid),
 public.validate_goods_authorization(uuid,uuid,uuid),public.record_authorized_goods_movement(uuid,uuid,uuid,text,text,integer,text,text,boolean,uuid),public.list_shift_goods_movement_access(uuid,uuid) to authenticated;
commit;
