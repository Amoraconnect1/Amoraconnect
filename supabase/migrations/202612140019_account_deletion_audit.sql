-- Preserve payment audit references when a member deletes their Amora account.
-- Personal account linkage is removed; transaction reference, amount, provider and status remain.

alter table public.membership_payments
  alter column user_id drop not null;

alter table public.membership_payments
  drop constraint if exists membership_payments_user_id_fkey;

alter table public.membership_payments
  add constraint membership_payments_user_id_fkey
  foreign key (user_id)
  references auth.users(id)
  on delete set null;

comment on column public.membership_payments.user_id is
  'Nullable so payment audit rows can be retained without identifying a deleted member.';

-- This narrowly scoped RPC exposes only storage object paths owned by the requested user.
-- It is executable only by the service_role key used inside trusted server-side functions.
create or replace function public.amora_list_owned_storage_objects(p_user_id uuid)
returns table(bucket_id text, name text)
language plpgsql
security definer
set search_path = pg_catalog, storage, public
as $$
begin
  if current_setting('request.jwt.claim.role', true) is distinct from 'service_role' then
    raise exception 'forbidden';
  end if;

  return query
    select o.bucket_id, o.name
    from storage.objects as o
    where o.owner_id = p_user_id::text
       or o.owner = p_user_id
    order by o.bucket_id, o.name;
end;
$$;

revoke all on function public.amora_list_owned_storage_objects(uuid) from public;
revoke all on function public.amora_list_owned_storage_objects(uuid) from anon, authenticated;
grant execute on function public.amora_list_owned_storage_objects(uuid) to service_role;

