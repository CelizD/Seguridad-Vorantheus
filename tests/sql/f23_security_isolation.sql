-- F23.04: synthetic multi-role isolation, revocation and staff separation.
\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
 ('f2300000-0000-4000-8000-000000000001','dual@example.invalid',now()),
 ('f2300000-0000-4000-8000-000000000002','unconfirmed@example.invalid',null),
 ('f2300000-0000-4000-8000-000000000003','support@example.invalid',now());
insert into public.organizations(id,name) values
 ('f2300000-0000-4000-8000-000000000011','Synthetic A'),
 ('f2300000-0000-4000-8000-000000000012','Synthetic B'),
 ('f2300000-0000-4000-8000-000000000013','Synthetic C');
insert into public.organization_members(organization_id,user_id,role) values
 ('f2300000-0000-4000-8000-000000000011','f2300000-0000-4000-8000-000000000001','admin'),
 ('f2300000-0000-4000-8000-000000000012','f2300000-0000-4000-8000-000000000001','guard'),
 ('f2300000-0000-4000-8000-000000000013','f2300000-0000-4000-8000-000000000002','admin');
insert into public.clients(id,organization_id,name) values
 ('f2300000-0000-4000-8000-000000000021','f2300000-0000-4000-8000-000000000011','A1'),
 ('f2300000-0000-4000-8000-000000000022','f2300000-0000-4000-8000-000000000011','A2'),
 ('f2300000-0000-4000-8000-000000000023','f2300000-0000-4000-8000-000000000012','B1'),
 ('f2300000-0000-4000-8000-000000000024','f2300000-0000-4000-8000-000000000012','B2'),
 ('f2300000-0000-4000-8000-000000000025','f2300000-0000-4000-8000-000000000013','C1');
insert into public.sites(id,organization_id,client_id,name) values
 ('f2300000-0000-4000-8000-000000000031','f2300000-0000-4000-8000-000000000011','f2300000-0000-4000-8000-000000000021','A1'),
 ('f2300000-0000-4000-8000-000000000032','f2300000-0000-4000-8000-000000000011','f2300000-0000-4000-8000-000000000022','A2'),
 ('f2300000-0000-4000-8000-000000000033','f2300000-0000-4000-8000-000000000012','f2300000-0000-4000-8000-000000000023','B1'),
 ('f2300000-0000-4000-8000-000000000034','f2300000-0000-4000-8000-000000000012','f2300000-0000-4000-8000-000000000024','B2'),
 ('f2300000-0000-4000-8000-000000000035','f2300000-0000-4000-8000-000000000013','f2300000-0000-4000-8000-000000000025','C1');
insert into public.site_assignments(organization_id,site_id,user_id) values
 ('f2300000-0000-4000-8000-000000000012','f2300000-0000-4000-8000-000000000033','f2300000-0000-4000-8000-000000000001');
insert into sv_private.platform_staff(user_id,role) values ('f2300000-0000-4000-8000-000000000003','support');
set local role authenticated;
select set_config('request.jwt.claim.sub','f2300000-0000-4000-8000-000000000001',true);
do $security_test$
declare a uuid:='f2300000-0000-4000-8000-000000000011'; b uuid:='f2300000-0000-4000-8000-000000000012'; c uuid:='f2300000-0000-4000-8000-000000000013'; n integer;
begin
 if sv_private.my_role(a) is distinct from 'admin' or sv_private.my_role(b) is distinct from 'guard' or sv_private.my_role(c) is not null then raise exception 'Role leaked across organizations'; end if;
 if (select count(*) from public.sites where organization_id=a)<>2 or (select count(*) from public.sites where organization_id=b)<>1 or (select count(*) from public.sites where organization_id=c)<>0 then raise exception 'Multi-role site scope incorrect'; end if;
 if (select count(*) from public.clients where organization_id=a)<>2 or (select count(*) from public.clients where organization_id=b)<>1 or (select count(*) from public.clients where organization_id=c)<>0 then raise exception 'Multi-role client scope incorrect'; end if;
 if public.my_staff_role() is not null then raise exception 'Tenant inherited staff role'; end if;
 perform public.list_organization_audit(a);
 begin perform public.list_organization_audit(b); raise exception 'Guard read organization audit'; exception when insufficient_privilege then null; end;
 begin perform public.list_organization_audit(c); raise exception 'Nonmember read organization audit'; exception when insufficient_privilege then null; end;
 begin perform 1 from sv_private.audit_events; raise exception 'Direct audit table access'; exception when insufficient_privilege then null; end;
 update public.clients set name='Forbidden' where organization_id=b; get diagnostics n=row_count; if n<>0 then raise exception 'Guard inherited admin write'; end if;
end $security_test$;
reset role;
update public.organization_members set status='suspended' where organization_id='f2300000-0000-4000-8000-000000000012' and user_id='f2300000-0000-4000-8000-000000000001';
set local role authenticated;
do $security_test$
begin
 if exists(select 1 from public.sites where organization_id='f2300000-0000-4000-8000-000000000012') or (select count(*) from public.sites where organization_id='f2300000-0000-4000-8000-000000000011')<>2 then raise exception 'Membership revocation or other tenant scope failed'; end if;
end $security_test$;
reset role;
update public.organizations set status='suspended' where id='f2300000-0000-4000-8000-000000000011';
set local role authenticated;
do $security_test$
begin
 if exists(select 1 from public.sites where organization_id in ('f2300000-0000-4000-8000-000000000011','f2300000-0000-4000-8000-000000000012')) then raise exception 'Suspended organization still readable'; end if;
end $security_test$;
select set_config('request.jwt.claim.sub','f2300000-0000-4000-8000-000000000002',true);
do $security_test$
begin
 if sv_private.my_role('f2300000-0000-4000-8000-000000000013') is not null or exists(select 1 from public.sites where organization_id='f2300000-0000-4000-8000-000000000013') then raise exception 'Unconfirmed membership bypass'; end if;
end $security_test$;
select set_config('request.jwt.claim.sub','f2300000-0000-4000-8000-000000000003',true);
do $security_test$
begin
 if public.my_staff_role() is distinct from 'support' or exists(select 1 from public.sites where organization_id in ('f2300000-0000-4000-8000-000000000011','f2300000-0000-4000-8000-000000000012','f2300000-0000-4000-8000-000000000013')) then raise exception 'Platform support inherited tenant role'; end if;
 begin perform public.staff_list_audit(); raise exception 'Support read platform audit'; exception when insufficient_privilege then null; end;
end $security_test$;
reset role;
rollback;
select 'PASS F23.04 multi-role isolation and revocation' as result;
