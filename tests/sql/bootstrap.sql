-- Test-only Supabase identity shim. Never run on a Supabase project.
-- Fail before any changes, including when a partially initialized test cluster is reused.
-- This is a defense in depth, not authorization to point the harness at a real project.
begin;
do $bootstrap_guard$
begin
 if exists(select 1 from pg_namespace where nspname not in ('public','information_schema') and nspname !~ '^pg_')
 or exists(select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public')
 or exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public')
 or exists(select 1 from pg_type t join pg_namespace n on n.oid=t.typnamespace where n.nspname='public')
 or exists(select 1 from pg_roles where rolname in ('anon','authenticated','service_role'))
 then raise exception 'SV_TEST_DB_NOT_EMPTY: use an empty disposable PostgreSQL cluster';end if;
end $bootstrap_guard$;
create role anon nologin;
create role authenticated nologin;
create role service_role nologin bypassrls;
create schema auth;
create table auth.users (id uuid primary key, email text unique, email_confirmed_at timestamptz);
create function auth.uid() returns uuid language sql stable as $$
  select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;
grant usage on schema auth to authenticated, service_role;
grant execute on function auth.uid() to authenticated, service_role;

-- Test-only metadata shim for Storage RLS; actual object API requires a Supabase sandbox.
create schema storage;
create table storage.buckets(id text primary key,name text not null,public boolean not null default false,file_size_limit bigint,allowed_mime_types text[]);
create table storage.objects(id uuid primary key default gen_random_uuid(),bucket_id text references storage.buckets(id),name text not null,unique(bucket_id,name));
alter table storage.objects enable row level security;
grant usage on schema storage to authenticated;
grant select,insert,update,delete on storage.objects to authenticated;

commit;
