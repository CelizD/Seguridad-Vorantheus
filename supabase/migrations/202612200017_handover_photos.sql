-- F05.02: one protected photo per participant; no biometric recognition.
begin;
alter table sv_private.shift_handovers add constraint shift_handovers_org_id_unique unique(organization_id,id);
create table sv_private.handover_photos (
 organization_id uuid not null,handover_id uuid not null,side text not null check(side in ('outgoing','incoming')),
 shift_id uuid not null,user_id uuid not null,request_id uuid not null,
 jpeg bytea not null check(octet_length(jpeg) between 100 and 64000),
 redactions integer not null check(redactions between 0 and 30),uploaded_at timestamptz not null default clock_timestamp(),
 primary key(organization_id,handover_id,side),unique(organization_id,user_id,request_id),
 foreign key(organization_id,handover_id) references sv_private.shift_handovers(organization_id,id),
 foreign key(organization_id,shift_id,user_id) references sv_private.work_shifts(organization_id,id,user_id)
);
alter table sv_private.handover_photos enable row level security;
revoke all on sv_private.handover_photos from public,anon,authenticated,service_role;

create function public.save_handover_photo(p_org uuid,p_handover uuid,p_side text,p_request uuid,p_jpeg_b64 text,p_redactions integer,p_signature text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare h sv_private.shift_handovers%rowtype;s sv_private.work_shifts%rowtype;e sv_private.handover_photos%rowtype;
 v_shift uuid;img bytea;digest text;
begin
 if p_handover is null or p_request is null or p_side is null or p_side not in ('outgoing','incoming')
 or p_jpeg_b64 is null or char_length(p_jpeg_b64)>86000 or p_redactions is null or p_redactions not between 0 and 30 then raise exception 'Invalid photo' using errcode='22023';end if;
 select * into h from sv_private.shift_handovers x where x.organization_id=p_org and x.id=p_handover;
 if not found or (p_side='outgoing' and h.outgoing_user_id<>auth.uid()) or (p_side='incoming' and h.incoming_user_id<>auth.uid()) then raise exception 'Forbidden handover' using errcode='42501';end if;
 v_shift:=case when p_side='outgoing' then h.outgoing_shift_id else h.incoming_shift_id end;
 s:=sv_private.visitor_lock_shift(p_org,v_shift);
 img:=decode(p_jpeg_b64,'base64');
 if octet_length(img) not between 100 and 64000 or substring(img from 1 for 2)<>decode('ffd8','hex') or substring(img from octet_length(img)-1)<>decode('ffd9','hex') then raise exception 'Invalid JPEG' using errcode='22023';end if;
 digest:=encode(sha256(img),'hex');
 perform sv_private.patrol_require_evidence_mac('handover-photo|'||auth.uid()||'|'||p_org||'|'||p_handover||'|'||p_side||'|'||p_request||'|'||p_redactions||'|'||digest,p_signature);
 select * into h from sv_private.shift_handovers x where x.organization_id=p_org and x.id=p_handover for update;
 if not found or h.site_id<>s.site_id or h.post_id<>s.post_id or
 (p_side='outgoing' and (h.outgoing_shift_id<>s.id or h.outgoing_user_id<>auth.uid())) or
 (p_side='incoming' and (h.incoming_shift_id<>s.id or h.incoming_user_id<>auth.uid())) then raise exception 'Forbidden handover' using errcode='42501';end if;
 select * into e from sv_private.handover_photos x where x.organization_id=p_org and x.handover_id=p_handover and x.side=p_side;
 if found then
  if e.request_id<>p_request or e.redactions<>p_redactions or sha256(e.jpeg)<>sha256(img) then raise exception 'Photo already confirmed' using errcode='40001';end if;
 else
  if not sv_private.patrol_shift_open(s,clock_timestamp()) then raise exception 'Shift closed' using errcode='55000';end if;
  if exists(select 1 from sv_private.handover_photos x where x.organization_id=p_org and x.user_id=auth.uid() and x.request_id=p_request) then raise exception 'Request conflict' using errcode='22023';end if;
  insert into sv_private.handover_photos(organization_id,handover_id,side,shift_id,user_id,request_id,jpeg,redactions)
  values(p_org,p_handover,p_side,s.id,auth.uid(),p_request,img,p_redactions) returning * into e;
  insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
  values(p_org,'tenant',auth.uid(),'insert','handover_photos',p_handover::text,jsonb_build_object('side',p_side,'shift_id',s.id,'size_bytes',octet_length(e.jpeg),'redactions',e.redactions));
 end if;
 return jsonb_build_object('handover_id',p_handover,'side',p_side,'request_id',e.request_id,'sha256',digest,'uploaded_at',e.uploaded_at);
end $$;

-- Metadata only. Return statuses only for handovers the caller is allowed to see.
create function public.list_handover_photo_status(p_org uuid,p_handovers uuid[],p_own boolean)
returns table(handover_id uuid,outgoing_photo boolean,incoming_photo boolean,own_side text)
language plpgsql stable security definer set search_path='' as $$
begin
 if p_handovers is null or cardinality(p_handovers)>21 or p_own is null then raise exception 'Invalid filter' using errcode='22023';end if;
 if (p_own and not sv_private.patrol_is_operator(p_org)) or (not p_own and not sv_private.has_role(p_org,array['owner','admin','supervisor'])) then raise exception 'Forbidden' using errcode='42501';end if;
 return query select h.id,
 exists(select 1 from sv_private.handover_photos e where e.organization_id=p_org and e.handover_id=h.id and e.side='outgoing'),
 exists(select 1 from sv_private.handover_photos e where e.organization_id=p_org and e.handover_id=h.id and e.side='incoming'),
 case when p_own and auth.uid()=h.outgoing_user_id then 'outgoing' when p_own and auth.uid()=h.incoming_user_id then 'incoming' else null end
 from sv_private.shift_handovers h where h.organization_id=p_org and h.id=any(p_handovers) and
 ((p_own and auth.uid() in (h.outgoing_user_id,h.incoming_user_id)) or (not p_own and sv_private.instruction_can_supervise(p_org,h.site_id)));
end $$;

-- File bytes never appear in lists. Operator may read only their own image,
-- while owner/admin or assigned supervisor can retrieve either image.
create function public.get_handover_photo_file(p_org uuid,p_handover uuid,p_side text,p_own boolean,p_signature text)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare h sv_private.shift_handovers%rowtype;e sv_private.handover_photos%rowtype;
begin
 if p_handover is null or p_side is null or p_side not in ('outgoing','incoming') or p_own is null then raise exception 'Invalid photo' using errcode='22023';end if;
 select * into h from sv_private.shift_handovers x where x.organization_id=p_org and x.id=p_handover;
 if not found or (p_own and (not sv_private.patrol_is_operator(p_org) or (p_side='outgoing' and h.outgoing_user_id<>auth.uid()) or (p_side='incoming' and h.incoming_user_id<>auth.uid())))
 or (not p_own and not sv_private.instruction_can_supervise(p_org,h.site_id)) then raise exception 'Forbidden handover' using errcode='42501';end if;
 perform sv_private.patrol_require_evidence_mac('handover-read|'||auth.uid()||'|'||p_org||'|'||p_handover||'|'||p_side||'|'||p_own::text,p_signature);
 select * into e from sv_private.handover_photos x where x.organization_id=p_org and x.handover_id=p_handover and x.side=p_side;
 if not found then return null;end if;
 return jsonb_build_object('jpeg_b64',encode(e.jpeg,'base64'),'sha256',encode(sha256(e.jpeg),'hex'),'size_bytes',octet_length(e.jpeg));
end $$;
revoke all on function public.save_handover_photo(uuid,uuid,text,uuid,text,integer,text),public.list_handover_photo_status(uuid,uuid[],boolean),public.get_handover_photo_file(uuid,uuid,text,boolean,text) from public,anon,authenticated,service_role;
grant execute on function public.save_handover_photo(uuid,uuid,text,uuid,text,integer,text),public.list_handover_photo_status(uuid,uuid[],boolean),public.get_handover_photo_file(uuid,uuid,text,boolean,text) to authenticated;
commit;
