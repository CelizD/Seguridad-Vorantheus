\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-4000-8000-000000001791','f17-owner@example.test',now()),
('00000000-0000-4000-8000-000000001792','f17-admin@example.test',now()),
('00000000-0000-4000-8000-000000001793','f17-guard@example.test',now()),
('00000000-0000-4000-8000-000000001794','f17-foreign-owner@example.test',now());
set local role service_role;
select set_config('f17.org',public.provision_organization('90000000-0000-4000-8000-000000001791','F17 synthetic A','00000000-0000-4000-8000-000000001791')::text,true);
select set_config('f17.foreign',public.provision_organization('90000000-0000-4000-8000-000000001794','F17 synthetic B','00000000-0000-4000-8000-000000001794')::text,true);
reset role;
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('f17.org')::uuid,'00000000-0000-4000-8000-000000001792','admin'),
(current_setting('f17.org')::uuid,'00000000-0000-4000-8000-000000001793','guard');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000001791',current_setting('f17.org')::uuid,'Synthetic A'),
('91000000-0000-4000-8000-000000001794',current_setting('f17.foreign')::uuid,'Synthetic B');
insert into public.sites(id,organization_id,client_id,name) values
('92000000-0000-4000-8000-000000001791',current_setting('f17.org')::uuid,'91000000-0000-4000-8000-000000001791','Synthetic A'),
('92000000-0000-4000-8000-000000001794',current_setting('f17.foreign')::uuid,'91000000-0000-4000-8000-000000001794','Synthetic B');
update public.organization_modules set enabled=true where organization_id=current_setting('f17.org')::uuid and module_key in ('indicators','equipment','monitoring');

-- Privileged fixture deliberately rejects an audit write; the RPC must not emit a successful report.
create function sv_private.f17_test_reject_export() returns trigger language plpgsql set search_path='' as $$
begin
 if new.entity_type='indicator_report' and new.action='export' then raise exception 'Synthetic audit outage' using errcode='P1705';end if;
 return new;
end $$;
create trigger f17_test_reject_export before insert on sv_private.audit_events for each row execute function sv_private.f17_test_reject_export();
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001791',true);
do $$ declare a uuid:=current_setting('f17.org')::uuid;s uuid:='92000000-0000-4000-8000-000000001791';j jsonb;
begin
 j:=public.get_indicator_report(a,s,7);
 if not exists(select 1 from jsonb_array_elements(j->'rows') x where x->>'metric_key'='maintenance_open_count' and x->>'status'='ok' and x->'value'='0'::jsonb) then raise exception 'Missing real zero';end if;
 begin perform public.export_indicator_report(a,s,7);raise exception 'Export succeeded without audit';exception when sqlstate 'P1705' then null;end;
end $$;
reset role;
drop trigger f17_test_reject_export on sv_private.audit_events;
drop function sv_private.f17_test_reject_export();
do $$ begin
 if exists(select 1 from sv_private.audit_events where organization_id=current_setting('f17.org')::uuid and entity_type='indicator_report') then raise exception 'Preview or failed export audited as success';end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001792',true);
do $$ declare a uuid:=current_setting('f17.org')::uuid;s uuid:='92000000-0000-4000-8000-000000001791';j jsonb;u uuid;f text;
begin
 j:=public.export_indicator_report(a,s,30);
 if j is distinct from public.get_indicator_report(a,s,30) or j->>'organization_id'<>a::text or j->>'site_id'<>s::text then raise exception 'Scoped export mismatch';end if;
 -- Guard, foreign owner, unknown identity and absent JWT must be denied on every RPC.
 foreach u in array array['00000000-0000-4000-8000-000000001793'::uuid,'00000000-0000-4000-8000-000000001794'::uuid,'00000000-0000-4000-8000-000000000000'::uuid,null::uuid] loop
  perform set_config('request.jwt.claim.sub',coalesce(u::text,''),true);
  foreach f in array array['list_indicator_definitions','get_indicator_values','get_indicator_dashboard','get_indicator_report','export_indicator_report'] loop
   begin
    if f='list_indicator_definitions' then execute format('select public.%I($1,$2)',f) using a,s;
    else execute format('select public.%I($1,$2,7)',f) using a,s;end if;
    raise exception 'Unauthorized RPC % %',f,u;
   exception when insufficient_privilege then null;end;
  end loop;
 end loop;
end $$;
reset role;
update public.organization_members set status='suspended' where organization_id=current_setting('f17.org')::uuid and user_id='00000000-0000-4000-8000-000000001792';
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000001792',true);
do $$ declare a uuid:=current_setting('f17.org')::uuid;s uuid:='92000000-0000-4000-8000-000000001791';
begin
 begin perform public.get_indicator_report(a,s,7);raise exception 'Suspended admin read';exception when insufficient_privilege then null;end;
 begin perform public.export_indicator_report(a,s,7);raise exception 'Suspended admin export';exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$ declare a uuid:=current_setting('f17.org')::uuid;
begin
 if (select count(*) from sv_private.audit_events where organization_id=a and entity_type='indicator_report')<>1 then raise exception 'Wrong audit count';end if;
 if not exists(select 1 from sv_private.audit_events e where e.organization_id=a and e.actor_user_id='00000000-0000-4000-8000-000000001792' and e.action='export' and e.entity_type='indicator_report' and e.entity_id='92000000-0000-4000-8000-000000001791' and e.scope='tenant' and e.details->>'days'='30' and e.details->>'site_id'=e.entity_id and e.details->>'format'='vorantheus-indicator-report-v1' and e.details->>'privacy_threshold'='5' and (select count(*) from jsonb_object_keys(e.details))=6) then raise exception 'Wrong audit attribution or projection';end if;
 if exists(select 1 from sv_private.patrol_runs where organization_id=a) or exists(select 1 from sv_private.equipment_maintenance where organization_id=a) or exists(select 1 from sv_private.coverage_targets where organization_id=a) or exists(select 1 from sv_private.integration_drafts where organization_id=a) or exists(select 1 from sv_private.automation_simulations where organization_id=a) then raise exception 'Unexpected operational effects';end if;
end $$;
rollback;
select 'F17.05 fail-closed audit, role revocation, exact actor/scope and no operational effects passed' as result;
