-- F04.01: versioned instructions, scoped audience and immutable reading receipts.
begin;
create table sv_private.operational_instructions (
 id uuid primary key,organization_id uuid not null,site_id uuid not null,post_id uuid,
 current_revision_id uuid,active boolean not null default true,created_by uuid not null,
 created_at timestamptz not null default clock_timestamp(),archived_at timestamptz,
 unique(organization_id,id),
 foreign key(organization_id,site_id) references public.sites(organization_id,id),
 foreign key(organization_id,site_id,post_id) references public.posts(organization_id,site_id,id),
 foreign key(organization_id,created_by) references public.organization_members(organization_id,user_id),
 check(active=(archived_at is null))
);
create index instruction_site_list on sv_private.operational_instructions(organization_id,site_id,active,created_at desc,id);
create table sv_private.instruction_revisions (
 id uuid primary key,organization_id uuid not null,instruction_id uuid not null,version integer not null check(version>0),
 previous_revision_id uuid,previous_active boolean,title text not null check(char_length(btrim(title)) between 1 and 120),
 body text not null check(char_length(btrim(body)) between 1 and 4000),
 priority text not null check(priority in ('normal','urgent')),published_by uuid not null,published_at timestamptz not null default clock_timestamp(),
 unique(organization_id,instruction_id,version),unique(organization_id,instruction_id,id),
 foreign key(organization_id,instruction_id) references sv_private.operational_instructions(organization_id,id),
 foreign key(organization_id,instruction_id,previous_revision_id) references sv_private.instruction_revisions(organization_id,instruction_id,id),
 foreign key(organization_id,published_by) references public.organization_members(organization_id,user_id),
 check((version=1)=(previous_revision_id is null)),check((version=1)=(previous_active is null))
);
alter table sv_private.operational_instructions add foreign key(organization_id,id,current_revision_id) references sv_private.instruction_revisions(organization_id,instruction_id,id);
create table sv_private.instruction_receipts (
 organization_id uuid not null,instruction_id uuid not null,revision_id uuid not null,user_id uuid not null,
 display_name text not null,employee_number text not null,acknowledged_at timestamptz not null default clock_timestamp(),
 primary key(organization_id,revision_id,user_id),
 foreign key(organization_id,instruction_id,revision_id) references sv_private.instruction_revisions(organization_id,instruction_id,id),
 foreign key(organization_id,user_id) references public.organization_members(organization_id,user_id)
);
alter table sv_private.operational_instructions enable row level security;
alter table sv_private.instruction_revisions enable row level security;
alter table sv_private.instruction_receipts enable row level security;
revoke all on sv_private.operational_instructions,sv_private.instruction_revisions,sv_private.instruction_receipts from public,anon,authenticated,service_role;

create function sv_private.instruction_can_manage(p_org uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select sv_private.has_role(p_org,array['owner','admin'])
$$;
create function sv_private.instruction_can_supervise(p_org uuid,p_site uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select sv_private.instruction_can_manage(p_org) or (sv_private.has_role(p_org,array['supervisor']) and exists(
  select 1 from public.site_assignments a where a.organization_id=p_org and a.site_id=p_site and a.user_id=auth.uid()))
$$;
-- Dynamic audience: only current, verified, active guard/supervisor profiles assigned
-- to the site and, for targeted instructions, the exact post.
create function sv_private.instruction_audience(p_org uuid,p_site uuid,p_post uuid)
returns table(user_id uuid,display_name text,employee_number text)
language sql stable security definer set search_path='' as $$
 select p.user_id,p.display_name,p.employee_number
 from sv_private.personnel_profiles p
 join public.organization_members m using(organization_id,user_id)
 join public.site_assignments a on a.organization_id=p.organization_id and a.user_id=p.user_id and a.site_id=p_site
 where p.organization_id=p_org and m.role in ('guard','supervisor') and sv_private.personnel_active(p_org,p.user_id)
 and (p_post is null or exists(select 1 from sv_private.personnel_posts x where x.organization_id=p_org and x.site_id=p_site and x.post_id=p_post and x.user_id=p.user_id))
$$;
create function sv_private.instruction_can_receive(p_org uuid,p_site uuid,p_post uuid)
returns boolean language sql stable security definer set search_path='' as $$
 select sv_private.patrol_is_operator(p_org) and exists(select 1 from sv_private.instruction_audience(p_org,p_site,p_post) a where a.user_id=auth.uid())
$$;
create function sv_private.instruction_lock_manager(p_org uuid) returns void
language plpgsql security definer set search_path='' as $$
begin
 if not sv_private.instruction_can_manage(p_org) then raise exception 'Forbidden' using errcode='42501';end if;
 perform 1 from public.organization_members m where m.organization_id=p_org and m.user_id=auth.uid() for share;
 if not sv_private.instruction_can_manage(p_org) then raise exception 'Forbidden' using errcode='42501';end if;
end $$;

create function public.publish_instruction(p_org uuid,p_site uuid,p_post uuid,p_instruction uuid,p_expected uuid,p_expected_active boolean,p_request uuid,p_title text,p_body text,p_priority text)
returns uuid language plpgsql security definer set search_path='' as $$
declare i sv_private.operational_instructions%rowtype;old_revision sv_private.instruction_revisions%rowtype;next_version integer;v_id uuid;v_title text:=btrim(p_title,E' \t\n\r');v_body text:=btrim(p_body,E' \t\n\r');
begin
 perform sv_private.instruction_lock_manager(p_org);
 if p_site is null or p_request is null or v_title is null or char_length(v_title) not between 1 and 120 or v_body is null or char_length(v_body) not between 1 and 4000 or p_priority is null or p_priority not in ('normal','urgent') or ((p_instruction is null)<>(p_expected is null)) or ((p_instruction is null)<>(p_expected_active is null)) then raise exception 'Invalid instruction' using errcode='22023';end if;
 if not exists(select 1 from public.sites s where s.organization_id=p_org and s.id=p_site) or (p_post is not null and not exists(select 1 from public.posts p where p.organization_id=p_org and p.site_id=p_site and p.id=p_post)) then raise exception 'Invalid site or post' using errcode='22023';end if;
 -- Serialize publication in the installation (including concurrent first creates).
 perform sv_private.patrol_lock_site(p_org,p_site);
 select * into old_revision from sv_private.instruction_revisions r where r.organization_id=p_org and r.id=p_request;
 if found then
  if old_revision.instruction_id<>coalesce(p_instruction,p_request) or old_revision.previous_revision_id is distinct from p_expected or old_revision.previous_active is distinct from p_expected_active or old_revision.published_by<>auth.uid() or old_revision.title<>v_title or old_revision.body<>v_body or old_revision.priority<>p_priority or not exists(select 1 from sv_private.operational_instructions x where x.organization_id=p_org and x.id=old_revision.instruction_id and x.site_id=p_site and x.post_id is not distinct from p_post) then raise exception 'Request already used' using errcode='22023';end if;
  return old_revision.instruction_id;
 end if;
 if p_instruction is null then
  v_id:=p_request;next_version:=1;
  insert into sv_private.operational_instructions(id,organization_id,site_id,post_id,created_by) values(v_id,p_org,p_site,p_post,auth.uid());
 else
  select * into i from sv_private.operational_instructions x where x.organization_id=p_org and x.site_id=p_site and x.post_id is not distinct from p_post and x.id=p_instruction for update;
  if not found or i.current_revision_id is distinct from p_expected or i.active is distinct from p_expected_active then raise exception 'Instruction changed or unavailable' using errcode='40001';end if;
  v_id:=i.id;
  select r.version+1 into next_version from sv_private.instruction_revisions r where r.organization_id=p_org and r.instruction_id=v_id and r.id=p_expected;
 end if;
 insert into sv_private.instruction_revisions(id,organization_id,instruction_id,version,previous_revision_id,previous_active,title,body,priority,published_by)
 values(p_request,p_org,v_id,next_version,p_expected,p_expected_active,v_title,v_body,p_priority,auth.uid());
 update sv_private.operational_instructions x set current_revision_id=p_request,active=true,archived_at=null where x.organization_id=p_org and x.id=v_id;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details) values
 (p_org,'tenant',auth.uid(),case when p_instruction is null then 'insert' else 'update' end,'instruction_revisions',p_request::text,jsonb_build_object('instruction_id',v_id,'site_id',p_site,'post_id',p_post,'version',next_version,'priority',p_priority));
 return v_id;
end $$;

create function public.archive_instruction(p_org uuid,p_instruction uuid,p_expected uuid) returns void
language plpgsql security definer set search_path='' as $$
declare i sv_private.operational_instructions%rowtype;
begin
 perform sv_private.instruction_lock_manager(p_org);
 if p_instruction is null or p_expected is null then raise exception 'Invalid archive' using errcode='22023';end if;
 select * into i from sv_private.operational_instructions x where x.organization_id=p_org and x.id=p_instruction for update;
 if not found or i.current_revision_id is distinct from p_expected then raise exception 'Instruction changed or unavailable' using errcode='40001';end if;
 if not i.active then return;end if;
 update sv_private.operational_instructions x set active=false,archived_at=clock_timestamp() where x.organization_id=p_org and x.id=p_instruction;
 insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details) values
 (p_org,'tenant',auth.uid(),'update','operational_instructions',p_instruction::text,jsonb_build_object('site_id',i.site_id,'revision_id',p_expected,'active',false));
end $$;

create function public.acknowledge_instruction(p_org uuid,p_instruction uuid,p_revision uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare i sv_private.operational_instructions%rowtype;person sv_private.personnel_profiles%rowtype;v_ack timestamptz;
begin
 if p_instruction is null or p_revision is null then raise exception 'Invalid receipt' using errcode='22023';end if;
 perform sv_private.patrol_lock_actor(p_org);
 select * into i from sv_private.operational_instructions x where x.organization_id=p_org and x.id=p_instruction for update;
 if not found or not sv_private.instruction_can_receive(p_org,i.site_id,i.post_id) then raise exception 'Forbidden instruction' using errcode='42501';end if;
 -- Lock the actual assignments against concurrent removal; never accept stale access.
 perform 1 from public.site_assignments a where a.organization_id=p_org and a.site_id=i.site_id and a.user_id=auth.uid() for key share;
 if not found then raise exception 'Assignment withdrawn' using errcode='42501';end if;
 if i.post_id is not null then
  perform 1 from sv_private.personnel_posts p where p.organization_id=p_org and p.site_id=i.site_id and p.post_id=i.post_id and p.user_id=auth.uid() for key share;
  if not found then raise exception 'Post assignment withdrawn' using errcode='42501';end if;
 end if;
 select * into person from sv_private.personnel_profiles p where p.organization_id=p_org and p.user_id=auth.uid() for share;
 if not found or not sv_private.instruction_can_receive(p_org,i.site_id,i.post_id) then raise exception 'Forbidden personnel' using errcode='42501';end if;
 select r.acknowledged_at into v_ack from sv_private.instruction_receipts r where r.organization_id=p_org and r.instruction_id=p_instruction and r.revision_id=p_revision and r.user_id=auth.uid();
 if v_ack is null then
  if not i.active or i.current_revision_id is distinct from p_revision then raise exception 'Read the current published version' using errcode='40001';end if;
  insert into sv_private.instruction_receipts(organization_id,instruction_id,revision_id,user_id,display_name,employee_number)
   values(p_org,p_instruction,p_revision,auth.uid(),person.display_name,person.employee_number) returning acknowledged_at into v_ack;
  insert into sv_private.audit_events(organization_id,scope,actor_user_id,action,entity_type,entity_id,details) values
   (p_org,'tenant',auth.uid(),'insert','instruction_receipts',p_revision::text,jsonb_build_object('instruction_id',p_instruction,'site_id',i.site_id));
 end if;
 return jsonb_build_object('organization_id',p_org,'instruction_id',p_instruction,'revision_id',p_revision,'user_id',auth.uid(),'acknowledged_at',v_ack);
end $$;

-- Current audience and historical receipts are deliberately separate: transfers
-- and deactivations must not erase previously confirmed reads.
create function sv_private.instruction_counts(p_org uuid,p_site uuid,p_post uuid,p_revision uuid)
returns table(current_expected bigint,current_read bigint,total_read bigint) language sql stable security definer set search_path='' as $$
 select (select count(*) from sv_private.instruction_audience(p_org,p_site,p_post)),
 (select count(*) from sv_private.instruction_audience(p_org,p_site,p_post) a join sv_private.instruction_receipts r on r.organization_id=p_org and r.revision_id=p_revision and r.user_id=a.user_id),
 (select count(*) from sv_private.instruction_receipts r where r.organization_id=p_org and r.revision_id=p_revision)
$$;
create function public.list_instructions(p_org uuid,p_site uuid,p_state text,p_offset integer)
returns table(instruction_id uuid,site_id uuid,post_id uuid,post_name text,revision_id uuid,version integer,title text,priority text,published_at timestamptz,active boolean,current_expected bigint,current_read bigint,total_read bigint)
language plpgsql stable security definer set search_path='' as $$
begin
 if not sv_private.instruction_can_supervise(p_org,p_site) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_site is null or not exists(select 1 from public.sites s where s.organization_id=p_org and s.id=p_site) or p_state is null or p_state not in ('all','active','archived') or p_offset is null or p_offset<0 or p_offset>100000 then raise exception 'Invalid filter' using errcode='22023';end if;
 return query select i.id,i.site_id,i.post_id,p.name,r.id,r.version,r.title,r.priority,r.published_at,i.active,c.current_expected,c.current_read,c.total_read
 from (select x.* from sv_private.operational_instructions x join sv_private.instruction_revisions v on v.organization_id=x.organization_id and v.instruction_id=x.id and v.id=x.current_revision_id
 where x.organization_id=p_org and x.site_id=p_site and (p_state='all' or x.active=(p_state='active'))
 order by x.active desc,v.published_at desc,x.id offset p_offset limit 21) i
 join sv_private.instruction_revisions r on r.organization_id=i.organization_id and r.instruction_id=i.id and r.id=i.current_revision_id
 left join public.posts p on p.organization_id=i.organization_id and p.site_id=i.site_id and p.id=i.post_id
 cross join lateral sv_private.instruction_counts(i.organization_id,i.site_id,i.post_id,r.id) c
 order by i.active desc,r.published_at desc,i.id;
end $$;

create function public.get_instruction(p_org uuid,p_instruction uuid,p_revision uuid default null)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare i sv_private.operational_instructions%rowtype;r sv_private.instruction_revisions%rowtype;c record;
begin
 select * into i from sv_private.operational_instructions x where x.organization_id=p_org and x.id=p_instruction;
 if not found or not sv_private.instruction_can_supervise(p_org,i.site_id) then return null;end if;
 select * into r from sv_private.instruction_revisions x where x.organization_id=p_org and x.instruction_id=p_instruction and x.id=coalesce(p_revision,i.current_revision_id);
 if not found then return null;end if;
 select * into c from sv_private.instruction_counts(p_org,i.site_id,i.post_id,r.id);
 return jsonb_build_object('instruction_id',i.id,'site_id',i.site_id,'site_name',(select s.name from public.sites s where s.organization_id=p_org and s.id=i.site_id),
 'post_id',i.post_id,'post_name',(select p.name from public.posts p where p.organization_id=p_org and p.site_id=i.site_id and p.id=i.post_id),'current_revision_id',i.current_revision_id,'active',i.active,'archived_at',i.archived_at,
 'revision_id',r.id,'version',r.version,'title',r.title,'body',r.body,'priority',r.priority,'published_at',r.published_at,'published_by',r.published_by,
 'current_expected',c.current_expected,'current_read',c.current_read,'total_read',c.total_read);
end $$;
create function public.list_instruction_versions(p_org uuid,p_instruction uuid,p_offset integer)
returns table(revision_id uuid,version integer,title text,priority text,published_at timestamptz,is_current boolean)
language plpgsql stable security definer set search_path='' as $$
declare i sv_private.operational_instructions%rowtype;
begin
 select * into i from sv_private.operational_instructions x where x.organization_id=p_org and x.id=p_instruction;
 if not found or not sv_private.instruction_can_supervise(p_org,i.site_id) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_offset is null or p_offset<0 or p_offset>100000 then raise exception 'Invalid page' using errcode='22023';end if;
 return query select r.id,r.version,r.title,r.priority,r.published_at,r.id=i.current_revision_id from sv_private.instruction_revisions r
 where r.organization_id=p_org and r.instruction_id=p_instruction order by r.version desc offset p_offset limit 21;
end $$;
create function public.list_instruction_receipts(p_org uuid,p_instruction uuid,p_revision uuid,p_offset integer)
returns table(user_id uuid,display_name text,employee_number text,current_recipient boolean,acknowledged_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
declare i sv_private.operational_instructions%rowtype;
begin
 select * into i from sv_private.operational_instructions x where x.organization_id=p_org and x.id=p_instruction;
 if not found or not sv_private.instruction_can_supervise(p_org,i.site_id) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_revision is null or not exists(select 1 from sv_private.instruction_revisions r where r.organization_id=p_org and r.instruction_id=p_instruction and r.id=p_revision) or p_offset is null or p_offset<0 or p_offset>100000 then raise exception 'Invalid version or page' using errcode='22023';end if;
 return query select coalesce(a.user_id,r.user_id),coalesce(a.display_name,r.display_name),coalesce(a.employee_number,r.employee_number),a.user_id is not null,r.acknowledged_at
 from sv_private.instruction_audience(p_org,i.site_id,i.post_id) a full outer join
 (select x.* from sv_private.instruction_receipts x where x.organization_id=p_org and x.instruction_id=p_instruction and x.revision_id=p_revision) r on r.user_id=a.user_id
 order by (a.user_id is not null and r.acknowledged_at is null) desc,coalesce(a.display_name,r.display_name),coalesce(a.user_id,r.user_id)
 offset p_offset limit 21;
end $$;

create function public.list_my_instructions(p_org uuid,p_offset integer)
returns table(instruction_id uuid,site_name text,post_name text,revision_id uuid,version integer,title text,body text,priority text,published_at timestamptz,acknowledged_at timestamptz)
language plpgsql stable security definer set search_path='' as $$
begin
 if not sv_private.patrol_is_operator(p_org) then raise exception 'Forbidden' using errcode='42501';end if;
 if p_offset is null or p_offset<0 or p_offset>100000 then raise exception 'Invalid page' using errcode='22023';end if;
 return query select i.id,s.name,p.name,r.id,r.version,r.title,r.body,r.priority,r.published_at,a.acknowledged_at
 from sv_private.operational_instructions i join sv_private.instruction_revisions r on r.organization_id=i.organization_id and r.instruction_id=i.id and r.id=i.current_revision_id
 join public.sites s on s.organization_id=i.organization_id and s.id=i.site_id
 left join public.posts p on p.organization_id=i.organization_id and p.site_id=i.site_id and p.id=i.post_id
 left join sv_private.instruction_receipts a on a.organization_id=i.organization_id and a.revision_id=r.id and a.user_id=auth.uid()
 where i.organization_id=p_org and i.active and sv_private.instruction_can_receive(p_org,i.site_id,i.post_id)
 order by (a.acknowledged_at is null) desc,(r.priority='urgent') desc,r.published_at desc,i.id offset p_offset limit 21;
end $$;

revoke all on function sv_private.instruction_can_manage(uuid),sv_private.instruction_can_supervise(uuid,uuid),sv_private.instruction_audience(uuid,uuid,uuid),sv_private.instruction_can_receive(uuid,uuid,uuid),sv_private.instruction_lock_manager(uuid),sv_private.instruction_counts(uuid,uuid,uuid,uuid) from public,anon,authenticated,service_role;
revoke all on function public.publish_instruction(uuid,uuid,uuid,uuid,uuid,boolean,uuid,text,text,text),public.archive_instruction(uuid,uuid,uuid),public.acknowledge_instruction(uuid,uuid,uuid),public.list_instructions(uuid,uuid,text,integer),public.get_instruction(uuid,uuid,uuid),public.list_instruction_versions(uuid,uuid,integer),public.list_instruction_receipts(uuid,uuid,uuid,integer),public.list_my_instructions(uuid,integer) from public,anon,authenticated,service_role;
grant execute on function public.publish_instruction(uuid,uuid,uuid,uuid,uuid,boolean,uuid,text,text,text),public.archive_instruction(uuid,uuid,uuid),public.acknowledge_instruction(uuid,uuid,uuid),public.list_instructions(uuid,uuid,text,integer),public.get_instruction(uuid,uuid,uuid),public.list_instruction_versions(uuid,uuid,integer),public.list_instruction_receipts(uuid,uuid,uuid,integer),public.list_my_instructions(uuid,integer) to authenticated;
commit;
