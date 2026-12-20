\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
 ('00000000-0000-4000-8000-000000000051','owner-a@example.test',now()),
 ('00000000-0000-4000-8000-000000000052','owner-b@example.test',now()),
 ('00000000-0000-4000-8000-000000000053','guard@example.test',now()),
 ('00000000-0000-4000-8000-000000000054','other-guard@example.test',now()),
 ('00000000-0000-4000-8000-000000000055','supervisor@example.test',now());
set local role service_role;
select set_config('svtest.orga',public.provision_organization('90000000-0000-4000-8000-000000000051','Guard A','00000000-0000-4000-8000-000000000051')::text,true);
select set_config('svtest.orgb',public.provision_organization('90000000-0000-4000-8000-000000000052','Guard B','00000000-0000-4000-8000-000000000052')::text,true);
reset role;
insert into public.organization_members(organization_id,user_id,role) values
 (current_setting('svtest.orga')::uuid,'00000000-0000-4000-8000-000000000053','guard'),
 (current_setting('svtest.orgb')::uuid,'00000000-0000-4000-8000-000000000054','guard'),
 (current_setting('svtest.orga')::uuid,'00000000-0000-4000-8000-000000000055','supervisor');
select set_config('svtest.captured',now()::text,true);
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000053',true);
do $$
declare a record; b record;
begin
  select * into a from public.submit_guard_connectivity_check(current_setting('svtest.orga')::uuid,'91000000-0000-4000-8000-000000000001',current_setting('svtest.captured')::timestamptz);
  select * into b from public.submit_guard_connectivity_check(current_setting('svtest.orga')::uuid,'91000000-0000-4000-8000-000000000001',current_setting('svtest.captured')::timestamptz);
  if a.received_at is null or a.received_at<>b.received_at or a.user_id<>auth.uid() or a.organization_id<>current_setting('svtest.orga')::uuid then raise exception 'Receipt replay invalid'; end if;
  begin
    perform public.submit_guard_connectivity_check(current_setting('svtest.orga')::uuid,'91000000-0000-4000-8000-000000000001',now()-interval '1 minute');raise exception 'ID conflict accepted';
  exception when invalid_parameter_value then null;end;
  begin
    perform public.submit_guard_connectivity_check(current_setting('svtest.orgb')::uuid,'91000000-0000-4000-8000-000000000001',now());raise exception 'cross-tenant sync allowed';
  exception when insufficient_privilege then null;end;
  begin
    perform public.submit_guard_connectivity_check(current_setting('svtest.orga')::uuid,'91000000-0000-4000-8000-000000000002',now()+interval '1 day');raise exception 'future timestamp accepted';
  exception when invalid_parameter_value then null;end;
  begin
    perform public.submit_guard_connectivity_check(current_setting('svtest.orga')::uuid,'91000000-0000-4000-8000-000000000002',now()-interval '31 days');raise exception 'stale timestamp accepted';
  exception when invalid_parameter_value then null;end;
  begin
    perform 1 from sv_private.guard_connectivity_checks;raise exception 'direct receipt read allowed';
  exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000054',true);
do $$
declare a record;
begin
  select * into a from public.submit_guard_connectivity_check(current_setting('svtest.orgb')::uuid,'91000000-0000-4000-8000-000000000001',current_setting('svtest.captured')::timestamptz);
  if a.user_id<>auth.uid() or a.organization_id<>current_setting('svtest.orgb')::uuid then raise exception 'receipt scope leak';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000055',true);
select public.submit_guard_connectivity_check(current_setting('svtest.orga')::uuid,'91000000-0000-4000-8000-000000000003',now());
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000051',true);
do $$
begin
  begin
    perform public.submit_guard_connectivity_check(current_setting('svtest.orga')::uuid,'91000000-0000-4000-8000-000000000004',now());raise exception 'owner diagnostic role allowed';
  exception when insufficient_privilege then null;end;
  perform public.update_organization_member(current_setting('svtest.orga')::uuid,'00000000-0000-4000-8000-000000000053','guard','suspended');
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000053',true);
do $$
begin
  begin
    perform public.submit_guard_connectivity_check(current_setting('svtest.orga')::uuid,'91000000-0000-4000-8000-000000000001',current_setting('svtest.captured')::timestamptz);raise exception 'suspended guard receipt replay';
  exception when insufficient_privilege then null;end;
end $$;
reset role;
update public.organizations set status='suspended' where id=current_setting('svtest.orga')::uuid;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000055',true);
do $$
begin
  begin
    perform public.submit_guard_connectivity_check(current_setting('svtest.orga')::uuid,'91000000-0000-4000-8000-000000000004',now());raise exception 'suspended company sync allowed';
  exception when insufficient_privilege then null;end;
end $$;
reset role;
do $$
begin
  if (select count(*) from sv_private.guard_connectivity_checks)<>3 then raise exception 'duplicate or invalid receipt persisted';end if;
end $$;
set local role anon;
do $$
begin
  begin
    perform public.submit_guard_connectivity_check(current_setting('svtest.orga')::uuid,'91000000-0000-4000-8000-000000000005',now());raise exception 'anonymous sync allowed';
  exception when insufficient_privilege then null;end;
end $$;
reset role;
rollback;
select 'F02.01 connectivity receipt integration passed' as result;
