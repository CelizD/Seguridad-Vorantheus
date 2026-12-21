-- F19.04: independent UTC events and scoped, minimized aggregated report.
begin;
create index parcel_delivery_site_delivered on sv_private.parcel_delivery_authorizations(organization_id,site_id,delivered_at desc,receipt_id) where delivered_at is not null;
create function sv_private.require_parcel_history(p_org uuid,p_site uuid,p_days integer) returns void
language plpgsql stable set search_path='' as $$
begin
 if sv_private.has_role(p_org,array['owner','admin']) is not true or sv_private.parcel_receiving_point_access(p_org,p_site) is not true then raise exception 'Forbidden' using errcode='42501';end if;
 if p_days is null or p_days not in (7,30) then raise exception 'Invalid period' using errcode='22023';end if;
end $$;
create function public.list_parcel_history(p_org uuid,p_site uuid,p_days integer,p_after_at timestamptz default null,p_after_id uuid default null,p_after_kind text default null)
returns table(receipt_id uuid,event_kind text,event_at timestamptz,parcel_kind text)
language plpgsql stable security definer set search_path='' as $$
declare t timestamptz:=statement_timestamp();f timestamptz;
begin
 perform sv_private.require_parcel_history(p_org,p_site,p_days);
 f:=((t at time zone 'UTC')::date-p_days+1)::timestamp at time zone 'UTC';
 if (p_after_at is null)<>(p_after_id is null) or (p_after_at is null)<>(p_after_kind is null)
 or (p_after_at is not null and (not isfinite(p_after_at) or p_after_at<f or p_after_at>t or p_after_kind not in ('received','delivered'))) then raise exception 'Invalid cursor' using errcode='22023';end if;
 return query
 select e.rid,e.kind,e.event_time,e.pk from (
  select r.id rid,'received'::text kind,r.recorded_at event_time,r.parcel_kind pk from sv_private.parcel_receipts r
   where r.organization_id=p_org and r.site_id=p_site and r.recorded_at between f and t
  union all
  select r.id,'delivered'::text,a.delivered_at,r.parcel_kind from sv_private.parcel_delivery_authorizations a
   join sv_private.parcel_receipts r on (r.organization_id,r.site_id,r.post_id,r.id)=(a.organization_id,a.site_id,a.post_id,a.receipt_id)
   where a.organization_id=p_org and a.site_id=p_site and a.delivered_at between f and t
 ) e
 where p_after_at is null or (e.event_time,e.rid,e.kind)<(p_after_at,p_after_id,p_after_kind)
 order by e.event_time desc,e.rid desc,e.kind desc limit 51;
end $$;
create function sv_private.parcel_report(p_org uuid,p_site uuid,p_days integer) returns jsonb
language plpgsql stable set search_path='' as $$
declare t timestamptz:=statement_timestamp();d date:=(t at time zone 'UTC')::date;f timestamptz;rows jsonb;
begin
 perform sv_private.require_parcel_history(p_org,p_site,p_days);
 f:=(d-p_days+1)::timestamp at time zone 'UTC';
 with categories(k) as (values ('received'),('delivered'),('authorization_valid'),('authorization_expired'),('authorization_revoked'),('authorization_delivered')),
 events(k) as (
 select 'received'::text from sv_private.parcel_receipts r where r.organization_id=p_org and r.site_id=p_site and r.recorded_at between f and t
 union all
 select 'delivered'::text from sv_private.parcel_delivery_authorizations a where a.organization_id=p_org and a.site_id=p_site and a.delivered_at between f and t
 union all
 select case when a.delivered_at is not null then 'authorization_delivered' when a.revoked_at is not null then 'authorization_revoked' when t>=a.expires_at then 'authorization_expired' else 'authorization_valid' end
 from sv_private.parcel_delivery_authorizations a where a.organization_id=p_org and a.site_id=p_site and a.created_at between f and t
 ), counts as (select c.k,count(e.k) n from categories c left join events e on e.k=c.k group by c.k)
 select jsonb_agg(jsonb_build_object('key',k,'status',case when n between 1 and 4 then 'suppressed' else 'ok' end,'count',case when n between 1 and 4 then null else n end) order by k) into rows from counts;
 return jsonb_build_object('format','vorantheus-parcel-report-v1','privacy_threshold',5,'organization_id',p_org,'site_id',p_site,'days',p_days,'from_day',d-p_days+1,'to_day',d,'as_of',t,'rows',rows);
end $$;
create function public.get_parcel_report(p_org uuid,p_site uuid,p_days integer) returns jsonb
language sql stable security definer set search_path='' as $$
 select sv_private.parcel_report(p_org,p_site,p_days)
$$;
create function public.export_parcel_report(p_org uuid,p_site uuid,p_days integer) returns jsonb
language plpgsql security definer set search_path='' as $$
declare result jsonb;
begin
 perform sv_private.lock_parcel_manager(p_org,p_site);
 result:=sv_private.parcel_report(p_org,p_site,p_days);
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'export','parcel_report',p_site::text,jsonb_build_object('site_id',p_site,'days',p_days,'from_day',result->'from_day','to_day',result->'to_day','format','vorantheus-parcel-report-v1','privacy_threshold',5));
 return result;
end $$;
revoke all on function sv_private.require_parcel_history(uuid,uuid,integer),sv_private.parcel_report(uuid,uuid,integer),public.list_parcel_history(uuid,uuid,integer,timestamptz,uuid,text),public.get_parcel_report(uuid,uuid,integer),public.export_parcel_report(uuid,uuid,integer) from public,anon,authenticated,service_role;
grant execute on function public.list_parcel_history(uuid,uuid,integer,timestamptz,uuid,text),public.get_parcel_report(uuid,uuid,integer),public.export_parcel_report(uuid,uuid,integer) to authenticated;
commit;
