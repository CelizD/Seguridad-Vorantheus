-- F18.04: scoped history and minimized report; no physical access or stock inference.
begin;
create function sv_private.require_goods_history(p_org uuid,p_site uuid,p_days integer) returns void
language plpgsql stable set search_path='' as $$
begin
 if sv_private.has_role(p_org,array['owner','admin']) is not true or sv_private.goods_catalog_access(p_org,p_site) is not true then raise exception 'Forbidden' using errcode='42501';end if;
 if p_days is null or p_days not in (7,30) then raise exception 'Invalid period' using errcode='22023';end if;
end $$;
create function public.list_goods_history(p_org uuid,p_site uuid,p_days integer,p_after_at timestamptz default null,p_after_id uuid default null)
returns table(movement_id uuid,recorded_at timestamptz,item_code text,item_label text,item_kind text,unit text,direction text,quantity integer,linked boolean)
language plpgsql stable security definer set search_path='' as $$
declare t timestamptz:=statement_timestamp();f timestamptz;
begin
 perform sv_private.require_goods_history(p_org,p_site,p_days);
 f:=((t at time zone 'UTC')::date-p_days+1)::timestamp at time zone 'UTC';
 if (p_after_at is null)<>(p_after_id is null) or (p_after_at is not null and (not isfinite(p_after_at) or p_after_at<f or p_after_at>t)) then raise exception 'Invalid cursor' using errcode='22023';end if;
 return query select m.id,m.recorded_at,c.item_code,c.item_label,c.item_kind,c.unit,m.direction,m.quantity,m.authorization_id is not null
 from sv_private.goods_movements m join sv_private.goods_catalog c on (c.organization_id,c.site_id,c.id)=(m.organization_id,m.site_id,m.item_id)
 where m.organization_id=p_org and m.site_id=p_site and m.recorded_at>=f and m.recorded_at<=t
 and (p_after_at is null or (m.recorded_at,m.id)<(p_after_at,p_after_id))
 order by m.recorded_at desc,m.id desc limit 51;
end $$;
create function sv_private.goods_report(p_org uuid,p_site uuid,p_days integer) returns jsonb
language plpgsql stable set search_path='' as $$
declare t timestamptz:=statement_timestamp();d date:=(t at time zone 'UTC')::date;f timestamptz;rows jsonb;
begin
 perform sv_private.require_goods_history(p_org,p_site,p_days);
 f:=(d-p_days+1)::timestamp at time zone 'UTC';
 with categories(k) as (values ('entry_linked'),('entry_unlinked'),('exit_linked'),('exit_unlinked'),('available'),('expired'),('revoked'),('consumed'),('unavailable')),
 events(k) as (
 select m.direction||case when m.authorization_id is null then '_unlinked' else '_linked' end
 from sv_private.goods_movements m where m.organization_id=p_org and m.site_id=p_site and m.recorded_at between f and t
 union all
 select case when a.consumed_at is not null then 'consumed' when a.revoked_at is not null then 'revoked' when t>=a.expires_at then 'expired' when c.retired_at is not null then 'unavailable' else 'available' end
 from sv_private.goods_authorizations a join sv_private.goods_catalog c on (c.organization_id,c.site_id,c.id)=(a.organization_id,a.site_id,a.item_id)
 where a.organization_id=p_org and a.site_id=p_site and a.created_at between f and t
 ), counts as (select c.k,count(e.k) n from categories c left join events e on e.k=c.k group by c.k)
 select jsonb_agg(jsonb_build_object('key',k,'status',case when n between 1 and 4 then 'suppressed' else 'ok' end,'count',case when n between 1 and 4 then null else n end) order by k) into rows from counts;
 return jsonb_build_object('format','vorantheus-goods-report-v1','privacy_threshold',5,'organization_id',p_org,'site_id',p_site,'days',p_days,'from_day',d-p_days+1,'to_day',d,'as_of',t,'rows',rows);
end $$;
create function public.get_goods_report(p_org uuid,p_site uuid,p_days integer) returns jsonb
language sql stable security definer set search_path='' as $$
 select sv_private.goods_report(p_org,p_site,p_days)
$$;
create function public.export_goods_report(p_org uuid,p_site uuid,p_days integer) returns jsonb
language plpgsql security definer set search_path='' as $$
declare result jsonb;
begin
 perform sv_private.lock_goods_catalog_manager(p_org,p_site);
 result:=sv_private.goods_report(p_org,p_site,p_days);
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'export','goods_report',p_site::text,jsonb_build_object('site_id',p_site,'days',p_days,'from_day',result->'from_day','to_day',result->'to_day','format','vorantheus-goods-report-v1','privacy_threshold',5));
 return result;
end $$;
revoke all on function sv_private.require_goods_history(uuid,uuid,integer),sv_private.goods_report(uuid,uuid,integer),public.list_goods_history(uuid,uuid,integer,timestamptz,uuid),public.get_goods_report(uuid,uuid,integer),public.export_goods_report(uuid,uuid,integer) from public,anon,authenticated,service_role;
grant execute on function public.list_goods_history(uuid,uuid,integer,timestamptz,uuid),public.get_goods_report(uuid,uuid,integer),public.export_goods_report(uuid,uuid,integer) to authenticated;
commit;
