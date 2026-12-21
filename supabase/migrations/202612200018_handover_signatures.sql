-- F05.03: operational handwritten acknowledgment; not a qualified digital signature.
begin;
create table sv_private.handover_signatures (
 organization_id uuid not null,handover_id uuid not null,side text not null check(side in ('outgoing','incoming')),
 shift_id uuid not null,user_id uuid not null,request_id uuid not null,
 strokes text not null check(char_length(strokes) between 7 and 16000),
 consent_version text not null check(consent_version='handover-v1'),
 snapshot jsonb not null,signature_sha256 text not null check(signature_sha256~'^[a-f0-9]{64}$'),
 snapshot_sha256 text not null check(snapshot_sha256~'^[a-f0-9]{64}$'),
 signed_at timestamptz not null default clock_timestamp(),
 primary key(organization_id,handover_id,side),unique(organization_id,user_id,request_id),
 foreign key(organization_id,handover_id) references sv_private.shift_handovers(organization_id,id),
 foreign key(organization_id,shift_id,user_id) references sv_private.work_shifts(organization_id,id,user_id)
);
alter table sv_private.handover_signatures enable row level security;
revoke all on sv_private.handover_signatures from public,anon,authenticated,service_role;

-- Fixed normalized coordinates, no pressure, timing, raw touch events or biometric matching.
create function sv_private.valid_handover_strokes(p_strokes text) returns boolean
language plpgsql immutable set search_path='' as $$
declare stroke text;point text;xy text[];x integer;y integer;minx integer:=1001;maxx integer:=-1;miny integer:=1001;maxy integer:=-1;num integer:=0;lines integer:=0;linepoints integer;prevx integer;prevy integer;distance integer:=0;
begin
 if p_strokes is null or char_length(p_strokes) not between 7 and 16000 then return false;end if;
 foreach stroke in array string_to_array(p_strokes,'|') loop
  lines:=lines+1;linepoints:=0;if lines>30 then return false;end if;
  foreach point in array string_to_array(stroke,';') loop
   if point !~ '^(0|[1-9][0-9]{0,3}),(0|[1-9][0-9]{0,3})$' or point ~ '[[:space:]]' then return false;end if;
   xy:=string_to_array(point,',');x:=xy[1]::integer;y:=xy[2]::integer;
   if x>1000 or y>1000 then return false;end if;
   if linepoints>0 then distance:=distance+abs(x-prevx)+abs(y-prevy);end if;prevx:=x;prevy:=y;
   num:=num+1;linepoints:=linepoints+1;if num>1200 then return false;end if;
   minx:=least(minx,x);maxx:=greatest(maxx,x);miny:=least(miny,y);maxy:=greatest(maxy,y);
  end loop;
  if linepoints<2 then return false;end if;
 end loop;
 return num>=4 and distance>=60 and maxx-minx>=30 and maxy-miny>=30;
end $$;
revoke all on function sv_private.valid_handover_strokes(text) from public,anon,authenticated,service_role;

create function public.save_handover_signature(p_org uuid,p_handover uuid,p_side text,p_request uuid,p_strokes text,p_consent text,p_signature text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare h sv_private.shift_handovers%rowtype;s sv_private.work_shifts%rowtype;e sv_private.handover_signatures%rowtype;p sv_private.handover_photos%rowtype;
 v_shift uuid;digest text;v_snapshot jsonb;
begin
 if p_handover is null or p_request is null or p_side is null or p_side not in ('outgoing','incoming') or p_consent is distinct from 'handover-v1' or not sv_private.valid_handover_strokes(p_strokes) then raise exception 'Invalid signature' using errcode='22023';end if;
 select * into h from sv_private.shift_handovers x where x.organization_id=p_org and x.id=p_handover;
 if not found or (p_side='outgoing' and h.outgoing_user_id<>auth.uid()) or (p_side='incoming' and h.incoming_user_id<>auth.uid()) then raise exception 'Forbidden handover' using errcode='42501';end if;
 v_shift:=case when p_side='outgoing' then h.outgoing_shift_id else h.incoming_shift_id end;
 s:=sv_private.visitor_lock_shift(p_org,v_shift);
 digest:=encode(sha256(convert_to(p_strokes,'UTF8')),'hex');
 perform sv_private.patrol_require_evidence_mac('handover-signature|'||auth.uid()||'|'||p_org||'|'||p_handover||'|'||p_side||'|'||p_request||'|'||p_consent||'|'||digest,p_signature);
 select * into h from sv_private.shift_handovers x where x.organization_id=p_org and x.id=p_handover for update;
 if not found or h.site_id<>s.site_id or h.post_id<>s.post_id or
 (p_side='outgoing' and (h.outgoing_shift_id<>s.id or h.outgoing_user_id<>auth.uid())) or
 (p_side='incoming' and (h.incoming_shift_id<>s.id or h.incoming_user_id<>auth.uid())) then raise exception 'Forbidden handover' using errcode='42501';end if;
 select * into e from sv_private.handover_signatures x where x.organization_id=p_org and x.handover_id=p_handover and x.side=p_side;
 if found then
  if e.request_id<>p_request or e.signature_sha256<>digest then raise exception 'Signature already confirmed' using errcode='40001';end if;
 else
  if not sv_private.patrol_shift_open(s,clock_timestamp()) or (p_side='incoming' and h.received_at is null) then raise exception 'Shift or receipt unavailable' using errcode='55000';end if;
  select * into p from sv_private.handover_photos x where x.organization_id=p_org and x.handover_id=p_handover and x.side=p_side and x.user_id=auth.uid() and x.shift_id=s.id;
  if not found then raise exception 'Own photo required' using errcode='55000';end if;
  if exists(select 1 from sv_private.handover_signatures x where x.organization_id=p_org and x.user_id=auth.uid() and x.request_id=p_request) then raise exception 'Request conflict' using errcode='22023';end if;
  v_snapshot:=jsonb_build_object('organization_id',p_org,'handover_id',h.id,'site_id',h.site_id,'post_id',h.post_id,
   'side',p_side,'user_id',auth.uid(),'shift_id',s.id,'outgoing_shift_id',h.outgoing_shift_id,'incoming_shift_id',h.incoming_shift_id,
   'prepared_at',h.prepared_at,'received_at',case when p_side='incoming' then h.received_at else null end,
   'logbook_count',h.logbook_count,'open_visitor_count',h.open_visitor_count,'open_incident_count',h.open_incident_count,
   'photo_sha256',encode(sha256(p.jpeg),'hex'),'consent_version',p_consent);
  insert into sv_private.handover_signatures(organization_id,handover_id,side,shift_id,user_id,request_id,strokes,consent_version,snapshot,signature_sha256,snapshot_sha256)
  values(p_org,p_handover,p_side,s.id,auth.uid(),p_request,p_strokes,p_consent,v_snapshot,digest,encode(sha256(convert_to(v_snapshot::text,'UTF8')),'hex')) returning * into e;
  insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details)
  values(p_org,'tenant',auth.uid(),'insert','handover_signatures',p_handover::text,jsonb_build_object('side',p_side,'shift_id',s.id,'consent_version',p_consent,'snapshot_sha256',e.snapshot_sha256));
 end if;
 return jsonb_build_object('handover_id',p_handover,'side',p_side,'request_id',e.request_id,'signature_sha256',e.signature_sha256,'snapshot_sha256',e.snapshot_sha256,'signed_at',e.signed_at,'consent_version',e.consent_version);
end $$;

create function public.list_handover_signature_status(p_org uuid,p_handovers uuid[],p_own boolean)
returns table(handover_id uuid,outgoing_signed_at timestamptz,incoming_signed_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
begin
 if p_handovers is null or cardinality(p_handovers)>21 or p_own is null then raise exception 'Invalid filter' using errcode='22023';end if;
 if (p_own and not sv_private.patrol_is_operator(p_org)) or (not p_own and not sv_private.has_role(p_org,array['owner','admin','supervisor'])) then raise exception 'Forbidden' using errcode='42501';end if;
 return query select h.id,o.signed_at,i.signed_at from sv_private.shift_handovers h
 left join sv_private.handover_signatures o on o.organization_id=h.organization_id and o.handover_id=h.id and o.side='outgoing'
 left join sv_private.handover_signatures i on i.organization_id=h.organization_id and i.handover_id=h.id and i.side='incoming'
 where h.organization_id=p_org and h.id=any(p_handovers) and ((p_own and auth.uid() in (h.outgoing_user_id,h.incoming_user_id)) or (not p_own and sv_private.instruction_can_supervise(p_org,h.site_id)));
end $$;
revoke all on function public.save_handover_signature(uuid,uuid,text,uuid,text,text,text),public.list_handover_signature_status(uuid,uuid[],boolean) from public,anon,authenticated,service_role;
grant execute on function public.save_handover_signature(uuid,uuid,text,uuid,text,text,text),public.list_handover_signature_status(uuid,uuid[],boolean) to authenticated;
commit;
