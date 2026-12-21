-- F22.02: versioned single-service simulations; no binding offer, invoice or payment.
begin;
alter table sv_private.commercial_service_references add constraint commercial_reference_client_identity unique(organization_id,client_id,id);
create table sv_private.commercial_proposals(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,client_id uuid not null,reference_id uuid not null,
 proposal_code text not null check(char_length(proposal_code) between 2 and 32 and proposal_code collate "C" ~ '^[A-Z0-9][A-Z0-9_-]{1,31}$'),
 created_at timestamptz not null default clock_timestamp() check(isfinite(created_at)),
 created_by uuid not null,current_version integer not null default 1 check(current_version between 1 and 1000),
 unique(organization_id,client_id,id),unique(organization_id,client_id,proposal_code),
 foreign key(organization_id,client_id,reference_id) references sv_private.commercial_service_references(organization_id,client_id,id)
);
create index commercial_proposals_cursor on sv_private.commercial_proposals(organization_id,client_id,id);
create table sv_private.commercial_proposal_versions(
 id uuid primary key default gen_random_uuid(),organization_id uuid not null,client_id uuid not null,proposal_id uuid not null,
 version integer not null check(version between 1 and 1000),
 quantity integer not null check(quantity between 1 and 1000),
 unit_price_minor bigint not null check(unit_price_minor between 0 and 1000000000),
 currency text not null check(currency in ('MXN','USD')),
 billing_unit text not null check(billing_unit in ('shift','month','one_time')),
 valid_until date not null check(isfinite(valid_until) and valid_until between date '2000-01-01' and date '2101-01-01'),
 total_minor bigint generated always as (quantity::bigint*unit_price_minor) stored,
 simulation_only boolean not null default true check(simulation_only),
 created_at timestamptz not null default clock_timestamp() check(isfinite(created_at)),created_by uuid not null,request_id uuid not null,
 unique(organization_id,client_id,proposal_id,version),unique(organization_id,created_by,request_id),
 foreign key(organization_id,client_id,proposal_id) references sv_private.commercial_proposals(organization_id,client_id,id)
);
-- A head can never commit without the corresponding version.
alter table sv_private.commercial_proposals add constraint commercial_proposal_head_fk
 foreign key(organization_id,client_id,id,current_version)
 references sv_private.commercial_proposal_versions(organization_id,client_id,proposal_id,version) deferrable initially deferred;
alter table sv_private.commercial_proposals enable row level security;
alter table sv_private.commercial_proposal_versions enable row level security;
revoke all on sv_private.commercial_proposals,sv_private.commercial_proposal_versions from public,anon,authenticated,service_role;

create function sv_private.guard_commercial_proposal() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='INSERT' then
  if new.current_version<>1 then raise exception 'Initial proposal version required' using errcode='55000';end if;
  return new;
 end if;
 if tg_op='DELETE' then raise exception 'Immutable proposal' using errcode='55000';end if;
 if (new.id,new.organization_id,new.client_id,new.reference_id,new.proposal_code,new.created_at,new.created_by)
 is distinct from (old.id,old.organization_id,old.client_id,old.reference_id,old.proposal_code,old.created_at,old.created_by)
 or new.current_version is distinct from old.current_version+1 then raise exception 'Immutable proposal' using errcode='55000';end if;
 return new;
end $$;
create trigger commercial_proposal_immutable before insert or update or delete on sv_private.commercial_proposals
for each row execute function sv_private.guard_commercial_proposal();
create function sv_private.guard_commercial_proposal_version() returns trigger language plpgsql set search_path='' as $$
declare p sv_private.commercial_proposals%rowtype;prior_at timestamptz;
begin
 if tg_op<>'INSERT' then raise exception 'Immutable proposal version' using errcode='55000';end if;
 select * into p from sv_private.commercial_proposals x where (x.organization_id,x.client_id,x.id)=(new.organization_id,new.client_id,new.proposal_id);
 if not found or p.current_version is distinct from new.version or new.created_at<p.created_at then raise exception 'Version must match proposal head' using errcode='55000';end if;
 if new.created_by is distinct from auth.uid() or (new.version=1 and new.created_by is distinct from p.created_by) then raise exception 'Forbidden version actor' using errcode='42501';end if;
 if new.version>1 then
  select v.created_at into prior_at from sv_private.commercial_proposal_versions v where (v.organization_id,v.client_id,v.proposal_id,v.version)=(new.organization_id,new.client_id,new.proposal_id,new.version-1);
  if not found or new.created_at<prior_at then raise exception 'Invalid version chronology' using errcode='55000';end if;
 end if;
 return new;
end $$;
create trigger commercial_proposal_version_immutable before insert or update or delete on sv_private.commercial_proposal_versions
for each row execute function sv_private.guard_commercial_proposal_version();

create function sv_private.validate_commercial_proposal_terms(p_quantity integer,p_unit_price bigint,p_currency text,p_unit text,p_until date,p_request uuid) returns void
language plpgsql immutable set search_path='' as $$
begin
 if p_quantity is null or p_quantity not between 1 and 1000 or p_unit_price is null or p_unit_price not between 0 and 1000000000
 or p_currency is null or p_currency not in ('MXN','USD') or p_unit is null or p_unit not in ('shift','month','one_time')
 or p_until is null or not isfinite(p_until) or p_until not between date '2000-01-01' and date '2101-01-01' or p_request is null then
  raise exception 'Invalid simulated terms' using errcode='22023';
 end if;
end $$;

create function public.create_commercial_proposal(p_org uuid,p_client uuid,p_reference uuid,p_code text,p_quantity integer,p_unit_price bigint,p_currency text,p_unit text,p_until date,p_request uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare p sv_private.commercial_proposals%rowtype;v sv_private.commercial_proposal_versions%rowtype;
begin
 perform sv_private.lock_commercial_manager(p_org,p_client);
 if p_code is null or char_length(p_code) not between 2 and 32 or p_code collate "C" !~ '^[A-Z0-9][A-Z0-9_-]{1,31}$' then raise exception 'Invalid proposal code' using errcode='22023';end if;
 perform sv_private.validate_commercial_proposal_terms(p_quantity,p_unit_price,p_currency,p_unit,p_until,p_request);
 perform 1 from sv_private.commercial_service_references r where (r.organization_id,r.client_id,r.id)=(p_org,p_client,p_reference) and r.retired_at is null for share;
 if not found then raise exception 'Forbidden active reference' using errcode='42501';end if;
 select * into v from sv_private.commercial_proposal_versions x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
 if not found then
  insert into sv_private.commercial_proposals(organization_id,client_id,reference_id,proposal_code,created_by)
  values(p_org,p_client,p_reference,p_code,auth.uid()) on conflict do nothing returning * into p;
  if found then
   insert into sv_private.commercial_proposal_versions(organization_id,client_id,proposal_id,version,quantity,unit_price_minor,currency,billing_unit,valid_until,created_by,request_id)
   values(p_org,p_client,p.id,1,p_quantity,p_unit_price,p_currency,p_unit,p_until,auth.uid(),p_request) on conflict do nothing returning * into v;
   if not found then raise exception 'Request conflict' using errcode='23505';end if;
   insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
   values(p_org,'tenant',auth.uid(),'create','commercial_proposal',p.id::text,jsonb_build_object('sandbox_only',true,'version',1));
   return p.id;
  end if;
  select * into v from sv_private.commercial_proposal_versions x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
 end if;
 if not found or (v.client_id,v.version,v.quantity,v.unit_price_minor,v.currency,v.billing_unit,v.valid_until)
 is distinct from (p_client,1,p_quantity,p_unit_price,p_currency,p_unit,p_until) then raise exception 'Request conflict' using errcode='23505';end if;
 select * into p from sv_private.commercial_proposals x where (x.organization_id,x.client_id,x.id)=(p_org,p_client,v.proposal_id);
 if not found or (p.reference_id,p.proposal_code) is distinct from (p_reference,p_code) then raise exception 'Request conflict' using errcode='23505';end if;
 return p.id;
end $$;

create function public.revise_commercial_proposal(p_org uuid,p_client uuid,p_proposal uuid,p_expected integer,p_quantity integer,p_unit_price bigint,p_currency text,p_unit text,p_until date,p_request uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare p sv_private.commercial_proposals%rowtype;v sv_private.commercial_proposal_versions%rowtype;
begin
 perform sv_private.lock_commercial_manager(p_org,p_client);
 if p_expected is null or p_expected not between 1 and 999 then raise exception 'Invalid expected version' using errcode='22023';end if;
 perform sv_private.validate_commercial_proposal_terms(p_quantity,p_unit_price,p_currency,p_unit,p_until,p_request);
 select * into p from sv_private.commercial_proposals x where (x.organization_id,x.client_id,x.id)=(p_org,p_client,p_proposal);
 if not found then raise exception 'Forbidden proposal' using errcode='42501';end if;
 perform 1 from sv_private.commercial_service_references r where (r.organization_id,r.client_id,r.id)=(p_org,p_client,p.reference_id) and r.retired_at is null for share;
 if not found then raise exception 'Forbidden active reference' using errcode='42501';end if;
 select * into p from sv_private.commercial_proposals x where (x.organization_id,x.client_id,x.id)=(p_org,p_client,p_proposal) for update;
 select * into v from sv_private.commercial_proposal_versions x where x.organization_id=p_org and x.created_by=auth.uid() and x.request_id=p_request;
 if found then
  if (v.client_id,v.proposal_id,v.version,v.quantity,v.unit_price_minor,v.currency,v.billing_unit,v.valid_until)
  is distinct from (p_client,p_proposal,p_expected+1,p_quantity,p_unit_price,p_currency,p_unit,p_until) then raise exception 'Request conflict' using errcode='23505';end if;
  return v.id;
 end if;
 if p.current_version<>p_expected then raise exception 'Stale proposal version' using errcode='40001';end if;
 update sv_private.commercial_proposals set current_version=p_expected+1 where id=p_proposal;
 insert into sv_private.commercial_proposal_versions(organization_id,client_id,proposal_id,version,quantity,unit_price_minor,currency,billing_unit,valid_until,created_by,request_id)
 values(p_org,p_client,p_proposal,p_expected+1,p_quantity,p_unit_price,p_currency,p_unit,p_until,auth.uid(),p_request) on conflict do nothing returning * into v;
 if not found then raise exception 'Request conflict' using errcode='23505';end if;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
 values(p_org,'tenant',auth.uid(),'revise','commercial_proposal',p_proposal::text,jsonb_build_object('sandbox_only',true,'version',v.version));
 return v.id;
end $$;

create function public.list_commercial_proposals(p_org uuid,p_client uuid,p_after uuid default null)
returns table(proposal_id uuid,reference_id uuid,proposal_code text,current_version integer,reference_retired boolean,simulation_only boolean)
language plpgsql stable security definer set search_path='' as $$
begin
 if sv_private.commercial_access(p_org,p_client) is not true then raise exception 'Forbidden' using errcode='42501';end if;
 return query select p.id,p.reference_id,p.proposal_code,p.current_version,r.retired_at is not null,true
 from sv_private.commercial_proposals p join sv_private.commercial_service_references r on (r.organization_id,r.client_id,r.id)=(p.organization_id,p.client_id,p.reference_id)
 where (p.organization_id,p.client_id)=(p_org,p_client) and (p_after is null or p.id>p_after) order by p.id limit 51;
end $$;
create function public.list_commercial_proposal_versions(p_org uuid,p_client uuid,p_proposal uuid,p_before integer default null)
returns table(version_id uuid,version integer,quantity integer,unit_price_minor bigint,currency text,billing_unit text,valid_until date,total_minor bigint,simulation_only boolean,created_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
begin
 if sv_private.commercial_access(p_org,p_client) is not true or not exists(select 1 from sv_private.commercial_proposals p where (p.organization_id,p.client_id,p.id)=(p_org,p_client,p_proposal)) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_before is not null and p_before<=0 then raise exception 'Invalid cursor' using errcode='22023';end if;
 return query select v.id,v.version,v.quantity,v.unit_price_minor,v.currency,v.billing_unit,v.valid_until,v.total_minor,v.simulation_only,v.created_at
 from sv_private.commercial_proposal_versions v where (v.organization_id,v.client_id,v.proposal_id)=(p_org,p_client,p_proposal)
 and (p_before is null or v.version<p_before) order by v.version desc limit 51;
end $$;
revoke all on function sv_private.guard_commercial_proposal(),sv_private.guard_commercial_proposal_version(),sv_private.validate_commercial_proposal_terms(integer,bigint,text,text,date,uuid),
 public.create_commercial_proposal(uuid,uuid,uuid,text,integer,bigint,text,text,date,uuid),public.revise_commercial_proposal(uuid,uuid,uuid,integer,integer,bigint,text,text,date,uuid),
 public.list_commercial_proposals(uuid,uuid,uuid),public.list_commercial_proposal_versions(uuid,uuid,uuid,integer) from public,anon,authenticated,service_role;
grant execute on function public.create_commercial_proposal(uuid,uuid,uuid,text,integer,bigint,text,text,date,uuid),public.revise_commercial_proposal(uuid,uuid,uuid,integer,integer,bigint,text,text,date,uuid),
 public.list_commercial_proposals(uuid,uuid,uuid),public.list_commercial_proposal_versions(uuid,uuid,uuid,integer) to authenticated;
commit;
