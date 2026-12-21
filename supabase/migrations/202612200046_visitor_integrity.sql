-- F11.05: enforce reciprocal linkage and irreversible departure for preregistered visits.
begin;
alter table sv_private.visitor_preregistrations add constraint preregistration_reciprocal_key unique(id,arrival_visit_id);
alter table sv_private.visitor_visits add constraint visitor_arrival_reciprocal
 foreign key(preregistration_id,id) references sv_private.visitor_preregistrations(id,arrival_visit_id)
 deferrable initially deferred;
create or replace function sv_private.guard_arrival_link() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='DELETE' then
  if old.preregistration_id is not null then raise exception 'Immutable arrival' using errcode='55000';end if;
  return old;
 end if;
 if (old.preregistration_id,old.invitation_id) is distinct from (new.preregistration_id,new.invitation_id)
 or (old.preregistration_id is not null and (old.organization_id,old.site_id,old.post_id,old.visitor_name,old.purpose,old.entry_shift_id,old.entry_user_id,old.entry_request,old.entered_at,old.id) is distinct from (new.organization_id,new.site_id,new.post_id,new.visitor_name,new.purpose,new.entry_shift_id,new.entry_user_id,new.entry_request,new.entered_at,new.id))
 or (old.preregistration_id is not null and old.exited_at is not null and (old.exit_shift_id,old.exit_user_id,old.exit_request,old.exited_at) is distinct from (new.exit_shift_id,new.exit_user_id,new.exit_request,new.exited_at)) then
  raise exception 'Immutable arrival' using errcode='55000';
 end if;
 return new;
end $$;

commit;
