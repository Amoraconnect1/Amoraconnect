-- AMORA GROUP 3 — OWNED STORAGE INVENTORY RPC FOR ACCOUNT DELETION
-- DRAFT ONLY. DO NOT EXECUTE AGAINST PRODUCTION OR DEVELOPMENT.
--
-- Live production storage.objects catalog confirms both owner_id text and
-- owner uuid columns exist. The RPC exposes only bucket_id/name for objects
-- owned by the supplied Auth user and is callable only with service_role.
--
-- This is a prerequisite for delete-account v9. It does not itself remove files
-- or delete Auth users.

begin;

create or replace function public.amora_list_owned_storage_objects(p_user_id uuid)
returns table(bucket_id text, name text)
language plpgsql
security definer
set search_path = pg_catalog, storage, public
as $function$
begin
  if current_setting('request.jwt.claim.role', true) is distinct from 'service_role' then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  if p_user_id is null then
    raise exception 'user ID is required' using errcode = '22023';
  end if;

  return query
    select o.bucket_id, o.name
    from storage.objects as o
    where o.owner_id = p_user_id::text
       or o.owner = p_user_id
    order by o.bucket_id, o.name;
end;
$function$;

revoke all on function public.amora_list_owned_storage_objects(uuid)
  from public, anon, authenticated;
grant execute on function public.amora_list_owned_storage_objects(uuid)
  to service_role;

commit;

-- ISOLATED STAGING TESTS:
-- 1. service_role can enumerate all objects owned by the supplied user.
-- 2. owner_id-only legacy objects and owner-only objects are both included.
-- 3. another user's objects are never included.
-- 4. anon/authenticated cannot execute the RPC.
-- 5. NULL user ID is rejected.
-- 6. More than 500 objects can be paginated using the Edge Function's range calls.
-- 7. Verify no bucket/object names or user data are exposed to member-facing RPCs.
