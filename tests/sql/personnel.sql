\set ON_ERROR_STOP on
begin;
insert into auth.users(id,email,email_confirmed_at) values
 ('00000000-0000-4000-8000-000000000061','pa-owner@example.test',now()),
 ('00000000-0000-4000-8000-000000000062','pb-owner@example.test',now()),
 ('00000000-0000-4000-8000-000000000063','pa-guard@example.test',now()),
 ('00000000-0000-4000-8000-000000000064','pb-guard@example.test',now()),
 ('00000000-0000-4000-8000-000000000065','pa-sup@example.test',now()),
 ('00000000-0000-4000-8000-000000000066','pa-guard2@example.test',now());
set local role service_role;
select set_config('p.a',public.provision_organization('90000000-0000-4000-8000-000000000061','Personnel A','00000000-0000-4000-8000-000000000061')::text,true);
select set_config('p.b',public.provision_organization('90000000-0000-4000-8000-000000000062','Personnel B','00000000-0000-4000-8000-000000000062')::text,true);
reset role;
insert into public.organization_members(organization_id,user_id,role) values
(current_setting('p.a')::uuid,'00000000-0000-4000-8000-000000000063','guard'),
(current_setting('p.b')::uuid,'00000000-0000-4000-8000-000000000064','guard'),
(current_setting('p.a')::uuid,'00000000-0000-4000-8000-000000000065','supervisor'),
(current_setting('p.a')::uuid,'00000000-0000-4000-8000-000000000066','guard');
insert into public.clients(id,organization_id,name) values
('91000000-0000-4000-8000-000000000061',current_setting('p.a')::uuid,'Client A'),
('91000000-0000-4000-8000-000000000062',current_setting('p.b')::uuid,'Client B');
insert into public.sites(id,organization_id,client_id,name) values
('92000000-0000-4000-8000-000000000061',current_setting('p.a')::uuid,'91000000-0000-4000-8000-000000000061','Site A'),
('92000000-0000-4000-8000-000000000062',current_setting('p.b')::uuid,'91000000-0000-4000-8000-000000000062','Site B');
insert into public.posts(id,organization_id,site_id,name) values
('93000000-0000-4000-8000-000000000061',current_setting('p.a')::uuid,'92000000-0000-4000-8000-000000000061','Post A'),
('93000000-0000-4000-8000-000000000062',current_setting('p.b')::uuid,'92000000-0000-4000-8000-000000000062','Post B');
insert into public.site_assignments(organization_id,site_id,user_id) values
(current_setting('p.a')::uuid,'92000000-0000-4000-8000-000000000061','00000000-0000-4000-8000-000000000063');
select set_config('p.guard','00000000-0000-4000-8000-000000000063',true);
select set_config('p.photo',current_setting('p.a')||'/'||current_setting('p.guard')||'/94000000-0000-4000-8000-000000000001.jpg',true);
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000061',true);
do $$
declare a uuid:=current_setting('p.a')::uuid; b uuid:=current_setting('p.b')::uuid; g uuid:=current_setting('p.guard')::uuid; c1 uuid; c2 uuid;
begin
 perform public.upsert_personnel_profile(a,g,' g-01 ','Test Guard');
 if (select employee_number from public.list_personnel(a) where user_id=g)<>'G-01' then raise exception 'Normalization failed';end if;
 if (select count(*) from public.list_personnel(a))<>3 then raise exception 'Personnel scope';end if;
 begin perform public.list_personnel(b);raise exception 'Cross tenant list';exception when insufficient_privilege then null;end;
 begin perform public.upsert_personnel_profile(a,'00000000-0000-4000-8000-000000000066','G-01','Duplicate');raise exception 'Duplicate accepted';exception when unique_violation then null;end;
 begin perform public.upsert_personnel_profile(a,'00000000-0000-4000-8000-000000000064','G-02','Cross tenant');raise exception 'Cross tenant profile';exception when invalid_parameter_value then null;end;
 begin perform public.set_personnel_post(a,g,'93000000-0000-4000-8000-000000000062',true);raise exception 'Cross tenant post';exception when invalid_parameter_value then null;end;
 perform public.set_personnel_post(a,g,'93000000-0000-4000-8000-000000000061',true);
 if (select count(*) from public.list_personnel_posts(a))<>1 then raise exception 'Assignment missing';end if;
 begin perform public.issue_personnel_credential(a,g,366);raise exception 'Invalid duration';exception when invalid_parameter_value then null;end;
 perform public.issue_personnel_credential(a,g,30);
 select code into c1 from public.get_personnel_card(a,g);
 if c1 is null or (select credential_status from public.verify_personnel_credential(a,c1))<>'valid' then raise exception 'Invalid issued credential';end if;
 perform public.issue_personnel_credential(a,g,30);
 select code into c2 from public.get_personnel_card(a,g);
 if c2 is null or c2=c1 or (select credential_status from public.verify_personnel_credential(a,c1))<>'revoked' then raise exception 'Replacement failed';end if;
 perform set_config('p.code',c2::text,true);
 insert into storage.objects(bucket_id,name) values('personnel-photos',current_setting('p.photo'));
 if not public.set_personnel_photo(a,g,null,current_setting('p.photo')) then raise exception 'Photo link failed';end if;
 if public.set_personnel_photo(a,g,null,null) then raise exception 'Stale photo overwrite';end if;
 delete from storage.objects where name=current_setting('p.photo');
 if not exists(select 1 from storage.objects where name=current_setting('p.photo')) then raise exception 'Linked photo deleted';end if;
 begin insert into storage.objects(bucket_id,name) values('personnel-photos',current_setting('p.b')||'/'||g||'/94000000-0000-4000-8000-000000000001.jpg');raise exception 'Cross tenant upload';exception when insufficient_privilege then null;end;
 begin perform public.set_personnel_photo(a,g,current_setting('p.photo'),current_setting('p.photo')||'x');raise exception 'Malformed path linked';exception when invalid_parameter_value then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000062',true);
do $$
declare b uuid:=current_setting('p.b')::uuid;
begin
 perform public.upsert_personnel_profile(b,'00000000-0000-4000-8000-000000000064','G-01','Guard B');
 if exists(select 1 from public.verify_personnel_credential(b,current_setting('p.code')::uuid)) then raise exception 'QR tenant leak';end if;
 if exists(select 1 from storage.objects where name=current_setting('p.photo')) then raise exception 'Photo tenant leak';end if;
end $$;
select set_config('request.jwt.claim.sub',current_setting('p.guard'),true);
do $$
declare a uuid:=current_setting('p.a')::uuid;g uuid:=current_setting('p.guard')::uuid;
begin
 if (select code from public.get_personnel_card(a,g)) is distinct from current_setting('p.code')::uuid then raise exception 'Own card';end if;
 if not exists(select 1 from storage.objects where name=current_setting('p.photo')) then raise exception 'Own photo missing';end if;
 begin perform public.list_personnel(a);raise exception 'Guard list';exception when insufficient_privilege then null;end;
 begin perform public.issue_personnel_credential(a,g,30);raise exception 'Guard issue';exception when insufficient_privilege then null;end;
 begin perform public.verify_personnel_credential(a,current_setting('p.code')::uuid);raise exception 'Guard verify';exception when insufficient_privilege then null;end;
 begin perform public.get_personnel_card(a,'00000000-0000-4000-8000-000000000066');raise exception 'Other card';exception when insufficient_privilege then null;end;
 begin perform 1 from sv_private.personnel_credentials;raise exception 'Direct access';exception when insufficient_privilege then null;end;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000065',true);
do $$
begin
 if exists(select 1 from public.verify_personnel_credential(current_setting('p.a')::uuid,current_setting('p.code')::uuid)) then raise exception 'Supervisor without shared site';end if;
end $$;
reset role;
insert into public.site_assignments(organization_id,site_id,user_id) values(current_setting('p.a')::uuid,'92000000-0000-4000-8000-000000000061','00000000-0000-4000-8000-000000000065');
set local role authenticated;
do $$
begin
 if (select credential_status from public.verify_personnel_credential(current_setting('p.a')::uuid,current_setting('p.code')::uuid)) is distinct from 'valid' then raise exception 'Shared supervisor verification';end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000061',true);
do $$
declare a uuid:=current_setting('p.a')::uuid;g uuid:=current_setting('p.guard')::uuid;
begin
 perform public.update_organization_member(a,g,'guard','suspended');
 if (select credential_status from public.verify_personnel_credential(a,current_setting('p.code')::uuid)) is distinct from 'revoked' then raise exception 'Suspension did not revoke';end if;
 perform public.update_organization_member(a,g,'guard','active');
 if (select code from public.get_personnel_card(a,g)) is not null then raise exception 'Reactivation resurrected card';end if;
 perform public.issue_personnel_credential(a,g,1);
 perform set_config('p.expired',(select code::text from public.get_personnel_card(a,g)),true);
 if not public.set_personnel_photo(a,g,current_setting('p.photo'),null) then raise exception 'Photo remove failed';end if;
 delete from storage.objects where name=current_setting('p.photo');
 if exists(select 1 from storage.objects where name=current_setting('p.photo')) then raise exception 'Photo cleanup failed';end if;
 delete from public.site_assignments where organization_id=a and user_id=g;
 if exists(select 1 from public.list_personnel_posts(a)) then raise exception 'Post cascade failed';end if;
end $$;
reset role;
update sv_private.personnel_credentials set issued_at=now()-interval '2 days',expires_at=now()-interval '1 day' where code=current_setting('p.expired')::uuid;
set local role authenticated;
do $$
begin
 if (select credential_status from public.verify_personnel_credential(current_setting('p.a')::uuid,current_setting('p.expired')::uuid)) is distinct from 'expired' then raise exception 'Expired card accepted';end if;
end $$;
reset role;
do $$
begin
 if not exists(select 1 from sv_private.audit_events where entity_type='personnel_credentials') then raise exception 'Missing audit';end if;
 if exists(select 1 from sv_private.audit_events where entity_type like 'personnel_%' and (details::text like '%Test Guard%' or details::text like '%G-01%' or details::text like '%'||current_setting('p.code')||'%' or details::text like '%jpg%')) then raise exception 'Audit leaked identity or token';end if;
end $$;
set local role anon;
do $$
begin
 begin perform public.verify_personnel_credential(current_setting('p.a')::uuid,current_setting('p.code')::uuid);raise exception 'Anonymous verification';exception when insufficient_privilege then null;end;
end $$;
reset role;
rollback;
select 'F02.02 personnel credentials and Storage metadata policies passed' as result;
