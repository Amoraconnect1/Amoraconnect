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
  if not exists (select 1 from information_schema.columns where table_schema='storage' and table_name='objects' and column_name='owner_id')
     or not exists (select 1 from information_schema.columns where table_schema='storage' and table_name='objects' and column_name='owner')
     or not exists (select 1 from information_schema.columns where table_schema='storage' and table_name='objects' and column_name='bucket_id')
     or not exists (select 1 from information_schema.columns where table_schema='storage' and table_name='objects' and column_name='name') then
    raise exception 'Storage objects table is missing required owner/path columns';
  end if;
end;
$preflight$;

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
-- above 500 objects and removal batches above 100 objects. Do not use production
-- member media as test fixtures.
