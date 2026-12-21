-- F16.04: private, scoped, paginated history of immutable sandbox receipts.
begin;
create function public.list_integration_reconciliations(p_org uuid,p_site uuid,p_draft uuid,p_after uuid,p_status text)
returns table(run_id uuid,evaluated_at timestamptz,contract_version integer,local_count bigint,input_count integer,matched_count bigint,retired_count bigint,missing_count bigint,unknown_count bigint,status text,mode text,effect text)
language plpgsql stable security definer set search_path='' as $$
declare cursor_time timestamptz;
begin
 if sv_private.integration_draft_access(p_org,p_site) is not true
 or not exists(select 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='equipment' and m.enabled)
 or not exists(select 1 from sv_private.integration_drafts d where (d.organization_id,d.site_id,d.id)=(p_org,p_site,p_draft))
 then raise exception 'Forbidden' using errcode='42501';end if;
 if p_status is not null and p_status not in ('matched','differences','no_data') then raise exception 'Invalid status' using errcode='22023';end if;
 if p_after is not null then
  select x.evaluated_at into cursor_time from sv_private.integration_reconciliations x
  where (x.organization_id,x.site_id,x.draft_id,x.id)=(p_org,p_site,p_draft,p_after) and (p_status is null or x.status=p_status);
  if not found then raise exception 'Invalid cursor' using errcode='22023';end if;
 end if;
 return query select x.id,x.evaluated_at,x.contract_version,x.local_count,x.input_count,x.matched_count,x.retired_count,x.missing_count,x.unknown_count,x.status,x.mode,x.effect
 from sv_private.integration_reconciliations x
 where (x.organization_id,x.site_id,x.draft_id)=(p_org,p_site,p_draft)
 and (p_status is null or x.status=p_status)
 and (p_after is null or (x.evaluated_at,x.id)<(cursor_time,p_after))
 order by x.evaluated_at desc,x.id desc limit 51;
end $$;
revoke all on function public.list_integration_reconciliations(uuid,uuid,uuid,uuid,text) from public,anon,authenticated,service_role;
grant execute on function public.list_integration_reconciliations(uuid,uuid,uuid,uuid,text) to authenticated;
commit;
