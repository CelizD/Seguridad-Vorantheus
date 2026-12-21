-- F16.03: manual reconciliation against a bounded fictitious batch; no network or operational writes.
begin;
create table sv_private.integration_reconciliations(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,site_id uuid not null,draft_id uuid not null,site_mapping_id uuid not null,
 actor_user_id uuid not null,request_id uuid not null,input_digest bytea not null check(octet_length(input_digest)=32),
 contract_version integer not null default 1 check(contract_version=1),evaluated_at timestamptz not null check(isfinite(evaluated_at)),
 local_count bigint not null check(local_count>=0),input_count integer not null check(input_count between 0 and 100),
 matched_count bigint not null check(matched_count between 0 and least(local_count,input_count)),retired_count bigint not null check(retired_count>=0),
 missing_count bigint generated always as (local_count-matched_count) stored,
 unknown_count bigint generated always as (input_count-matched_count) stored,
 status text generated always as (case when local_count=0 and input_count=0 then 'no_data' when local_count=matched_count and input_count=matched_count then 'matched' else 'differences' end) stored,
 mode text not null default 'sandbox' check(mode='sandbox'),effect text not null default 'none' check(effect='none'),
 unique(organization_id,actor_user_id,request_id),unique(organization_id,site_id,draft_id,id),
 foreign key(organization_id,site_id,draft_id,site_mapping_id) references sv_private.integration_site_mappings(organization_id,site_id,draft_id,id)
);
create index integration_reconciliations_history_idx on sv_private.integration_reconciliations(organization_id,site_id,draft_id,evaluated_at desc,id desc);
alter table sv_private.integration_reconciliations enable row level security;
revoke all on sv_private.integration_reconciliations from public,anon,authenticated,service_role;
create function sv_private.guard_integration_reconciliation() returns trigger language plpgsql set search_path='' as $$
begin raise exception 'Immutable reconciliation' using errcode='55000';end $$;
create trigger integration_reconciliation_immutable before update or delete on sv_private.integration_reconciliations for each row execute function sv_private.guard_integration_reconciliation();

create function public.reconcile_integration_draft(p_org uuid,p_site uuid,p_draft uuid,p_request uuid,p_items jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare d sv_private.integration_drafts%rowtype;plant sv_private.integration_site_mappings%rowtype;r sv_private.integration_reconciliations%rowtype;
 item jsonb;refs text[]:=array[]::text[];ref text;fingerprint bytea;local_n bigint;matched_n bigint;retired_n bigint;t timestamptz;
begin
 perform sv_private.lock_integration_owner(p_org,p_site);
 if p_request is null or p_items is null or jsonb_typeof(p_items)<>'array' or octet_length(p_items::text)>24000 then raise exception 'Invalid batch' using errcode='22023';end if;
 if jsonb_array_length(p_items)>100 then raise exception 'Invalid batch size' using errcode='22023';end if;
 select * into d from sv_private.integration_drafts x where (x.organization_id,x.site_id,x.id)=(p_org,p_site,p_draft) for update;
 if not found or d.archived_at is not null then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organization_modules m where m.organization_id=p_org and m.module_key='equipment' and m.enabled for share;
 if not found then raise exception 'Forbidden' using errcode='42501';end if;
 select * into plant from sv_private.integration_site_mappings x where (x.organization_id,x.site_id,x.draft_id)=(p_org,p_site,p_draft);
 if not found then raise exception 'Plant mapping required' using errcode='55000';end if;
 for item in select value from jsonb_array_elements(p_items) loop
  if jsonb_typeof(item)<>'object' then raise exception 'Invalid contract' using errcode='22023';end if;
  if (select count(*) from jsonb_object_keys(item))<>5
   or not item ?& array['schema_version','mode','operation','plant_ref','asset_ref']
   or item->'schema_version' is distinct from '1'::jsonb or item->'mode' is distinct from '"sandbox"'::jsonb
   or item->'operation' is distinct from '"maintenance_reference"'::jsonb
   or item->'plant_ref' is distinct from to_jsonb(plant.plant_ref)
   or jsonb_typeof(item->'asset_ref') is distinct from 'string'
   or item->>'asset_ref' !~ '^SIM-ASSET-[A-Z0-9][A-Z0-9-]{0,21}$' then raise exception 'Invalid contract or plant' using errcode='22023';end if;
  ref:=item->>'asset_ref';
  if ref=any(refs) then raise exception 'Duplicate reference' using errcode='22023';end if;
  refs:=array_append(refs,ref);
 end loop;
 -- Canonical, order-independent identity of the fictitious input. Do not persist input items.
 select sha256(convert_to(coalesce(jsonb_agg(x order by x collate "C"),'[]'::jsonb)::text,'UTF8')) into fingerprint from unnest(refs) x;
 select * into r from sv_private.integration_reconciliations x where x.organization_id=p_org and x.actor_user_id=auth.uid() and x.request_id=p_request;
 if not found then
  t:=clock_timestamp();
  select count(*) filter(where e.retired_at is null),count(*) filter(where e.retired_at is null and m.asset_ref=any(refs)),count(*) filter(where e.retired_at is not null)
  into local_n,matched_n,retired_n from sv_private.integration_asset_mappings m
  join sv_private.equipment_assets e on (e.organization_id,e.site_id,e.id)=(m.organization_id,m.site_id,m.asset_id)
  where (m.organization_id,m.site_id,m.draft_id,m.site_mapping_id)=(p_org,p_site,p_draft,plant.id);
  insert into sv_private.integration_reconciliations(organization_id,site_id,draft_id,site_mapping_id,actor_user_id,request_id,input_digest,evaluated_at,local_count,input_count,matched_count,retired_count)
  values(p_org,p_site,p_draft,plant.id,auth.uid(),p_request,fingerprint,t,local_n,cardinality(refs),matched_n,retired_n)
  on conflict(organization_id,actor_user_id,request_id) do nothing returning * into r;
  if found then
   insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
   values(p_org,'tenant',auth.uid(),'reconcile','integration_reconciliation',r.id::text,jsonb_build_object('site_id',p_site,'draft_id',p_draft,'contract_version',1,'mode','sandbox','effect','none','status',r.status));
  else
   select * into r from sv_private.integration_reconciliations x where x.organization_id=p_org and x.actor_user_id=auth.uid() and x.request_id=p_request;
   if not found then raise exception 'Request conflict' using errcode='23505';end if;
  end if;
 end if;
 if (r.site_id,r.draft_id,r.site_mapping_id,r.input_digest) is distinct from (p_site,p_draft,plant.id,fingerprint) then raise exception 'Request conflict' using errcode='23505';end if;
 return jsonb_build_object('run_id',r.id,'evaluated_at',r.evaluated_at,'contract_version',r.contract_version,'local_count',r.local_count,'input_count',r.input_count,'matched_count',r.matched_count,'retired_count',r.retired_count,'missing_count',r.missing_count,'unknown_count',r.unknown_count,'status',r.status,'mode',r.mode,'effect',r.effect);
end $$;
revoke all on function sv_private.guard_integration_reconciliation(),public.reconcile_integration_draft(uuid,uuid,uuid,uuid,jsonb) from public,anon,authenticated,service_role;
grant execute on function public.reconcile_integration_draft(uuid,uuid,uuid,uuid,jsonb) to authenticated;
commit;
