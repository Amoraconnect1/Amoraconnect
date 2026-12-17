-- AmoraConnect account-deletion Storage inventory hardening — DRAFT ONLY.
-- Create a service-role-only owner inventory for the account deletion Edge Function.
-- Includes path conventions for app-owned objects created without Storage owner metadata.
-- Requires the matching delete-account Edge Function and disposable tests.

begin;

do $preflight$
begin
  if to_regclass('storage.objects') is null then
    raise exception 'Supabase Storage objects table is missing';
  end if;
  if to_regclass('public.moments') is null
     or to_regprocedure('auth.uid()') is null
     or to_regprocedure('storage.foldername(text)') is null then
    raise exception 'Account deletion upload lock requires the current Auth, Storage and Moments foundations';
  end if;

  if not exists (select 1 from pg_policies where schemaname='storage' and tablename='objects' and policyname='Members can upload their own profile photos' and cmd='INSERT')
     or not exists (select 1 from pg_policies where schemaname='storage' and tablename='objects' and policyname='Members can update their own profile photos' and cmd='UPDATE')
     or not exists (select 1 from pg_policies where schemaname='storage' and tablename='objects' and policyname='Signed-in members can upload their own moments' and cmd='INSERT')
     or not exists (select 1 from pg_policies where schemaname='public' and tablename='moments' and policyname='Members can submit their own pending moments' and cmd='INSERT') then
    raise exception 'Account deletion upload lock found unexpected Storage or Moments policy baseline';
  end if;

  if not exists (select 1 from information_schema.columns where table_schema='storage' and table_name='objects' and column_name='owner_id')
     or not exists (select 1 from information_schema.columns where table_schema='storage' and table_name='objects' and column_name='owner')
     or not exists (select 1 from information_schema.columns where table_schema='storage' and table_name='objects' and column_name='bucket_id')
     or not exists (select 1 from information_schema.columns where table_schema='storage' and table_name='objects' and column_name='name') then
    raise exception 'Storage objects table is missing required owner/path columns';
  end if;
end;
$preflight$;

-- Serialize account deletion against in-flight member uploads. Every authenticated
-- upload acquires the same transaction advisory lock before checking this table.
create table if not exists public.account_deletion_locks (
  user_id uuid primary key references auth.users(id) on delete cascade,
  request_id uuid not null unique,
  requested_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '30 minutes')
);
alter table public.account_deletion_locks
  add column if not exists expires_at timestamptz not null default (now() + interval '30 minutes');
alter table public.account_deletion_locks enable row level security;
revoke all on table public.account_deletion_locks from public, anon, authenticated;
grant all on table public.account_deletion_locks to service_role;

create or replace function public.amora_member_media_upload_allowed()
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $upload_gate$
declare
  v_user_id uuid := auth.uid();
begin
  if v_user_id is null then
    return false;
  end if;

  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_user_id::text, 0));
  return not exists (
    select 1 from public.account_deletion_locks l where l.user_id = v_user_id and l.expires_at > now()
  );
end;
$upload_gate$;

revoke all on function public.amora_member_media_upload_allowed() from public, anon, service_role;
grant execute on function public.amora_member_media_upload_allowed() to authenticated;

create or replace function public.amora_begin_account_deletion(p_user_id uuid, p_request_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $begin_delete$
declare
  v_inserted integer;
begin
  if pg_catalog.current_setting('request.jwt.claim.role', true) is distinct from 'service_role' then
    raise exception 'forbidden' using errcode='42501';
  end if;
  if p_user_id is null or p_request_id is null then
    raise exception 'user ID and request ID are required';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_user_id::text, 0));
  insert into public.account_deletion_locks(user_id, request_id, requested_at, expires_at)
  values (p_user_id, p_request_id, now(), now() + interval '30 minutes')
  on conflict (user_id) do update
    set request_id = excluded.request_id,
        requested_at = now(),
        expires_at = excluded.expires_at
    where public.account_deletion_locks.expires_at <= now();
  get diagnostics v_inserted = row_count;
  return v_inserted = 1;
end;
$begin_delete$;

revoke all on function public.amora_begin_account_deletion(uuid, uuid) from public, anon, authenticated, service_role;
grant execute on function public.amora_begin_account_deletion(uuid, uuid) to service_role;

create or replace function public.amora_cancel_account_deletion(p_user_id uuid, p_request_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $cancel_delete$
begin
  if pg_catalog.current_setting('request.jwt.claim.role', true) is distinct from 'service_role' then
    raise exception 'forbidden' using errcode='42501';
  end if;
  if p_user_id is null or p_request_id is null then
    raise exception 'user ID and request ID are required';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_user_id::text, 0));
  delete from public.account_deletion_locks
  where user_id = p_user_id and request_id = p_request_id;
end;
$cancel_delete$;

create or replace function public.amora_renew_account_deletion(p_user_id uuid, p_request_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $renew_delete$
declare
  v_updated integer;
begin
  if pg_catalog.current_setting('request.jwt.claim.role', true) is distinct from 'service_role' then
    raise exception 'forbidden' using errcode='42501';
  end if;
  if p_user_id is null or p_request_id is null then
    raise exception 'user ID and request ID are required';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_user_id::text, 0));
  update public.account_deletion_locks
  set requested_at = now(),
      expires_at = now() + interval '30 minutes'
  where user_id = p_user_id and request_id = p_request_id
    and expires_at > now();
  get diagnostics v_updated = row_count;
  return v_updated = 1;
end;
$renew_delete$;

revoke all on function public.amora_renew_account_deletion(uuid, uuid) from public, anon, authenticated, service_role;
grant execute on function public.amora_renew_account_deletion(uuid, uuid) to service_role;

revoke all on function public.amora_cancel_account_deletion(uuid, uuid) from public, anon, authenticated, service_role;
grant execute on function public.amora_cancel_account_deletion(uuid, uuid) to service_role;

-- Prevent a new upload or media update once the service has locked the account.
drop policy "Members can upload their own profile photos" on storage.objects;
create policy "Members can upload their own profile photos"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'avatars'
  and (storage.foldername(name))[1] = (select auth.uid())::text
  and public.amora_member_media_upload_allowed()
);

drop policy "Members can update their own profile photos" on storage.objects;
create policy "Members can update their own profile photos"
on storage.objects for update to authenticated
using (
  bucket_id = 'avatars'
  and (storage.foldername(name))[1] = (select auth.uid())::text
  and public.amora_member_media_upload_allowed()
)
with check (
  bucket_id = 'avatars'
  and (storage.foldername(name))[1] = (select auth.uid())::text
  and public.amora_member_media_upload_allowed()
);

drop policy "Signed-in members can upload their own moments" on storage.objects;
create policy "Signed-in members can upload their own moments"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'moments'
  and (storage.foldername(name))[1] = (select auth.uid())::text
  and public.amora_member_media_upload_allowed()
);

drop policy "Members can submit their own pending moments" on public.moments;
create policy "Members can submit their own pending moments"
on public.moments for insert to authenticated
with check (
  (select auth.uid()) = user_id
  and moderation_status = 'pending'
  and public.amora_member_media_upload_allowed()
);

create or replace function public.amora_list_owned_storage_objects(p_user_id uuid)
returns table(bucket_id text, name text)
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if pg_catalog.current_setting('request.jwt.claim.role', true) is distinct from 'service_role' then
    raise exception 'forbidden' using errcode='42501';
  end if;

  return query
    select o.bucket_id, o.name
    from storage.objects as o
    where o.owner_id = p_user_id::text
       or o.owner = p_user_id
       or (
         o.owner_id is null
         and o.owner is null
         and (
           (
             o.bucket_id in ('avatars','moments','profile-media','verification-selfies')
             and pg_catalog.split_part(o.name,'/',1)=p_user_id::text
           )
           or (
             o.bucket_id='chat-media'
             and pg_catalog.split_part(o.name,'/',2)=p_user_id::text
           )
         )
       )
    order by o.bucket_id, o.name;
end;
$function$;

revoke all on function public.amora_list_owned_storage_objects(uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.amora_list_owned_storage_objects(uuid)
  to service_role;

commit;

-- Staging tests must create synthetic objects in each known bucket with owner
-- metadata present and absent, then prove the correct user's inventory includes
-- them and a different user's inventory excludes them. Also test pagination
-- above 500 objects and removal batches above 100 objects.
-- Verify active locks block uploads, renewal extends the lease, expired locks
-- stop blocking uploads, a new begin can replace an expired lock, and cancel
-- releases the exact request. The 30-minute lease is renewed before each
-- inventory page and each Storage removal batch by the Edge Function.
-- Do not use production member media as test fixtures.
