-- Bridge owner-managed Support role to the existing private support inbox scope.
-- Preserve legacy staff permission assignments.
begin;
create or replace function public.is_amora_staff_scope(p_scope text)
returns boolean
language plpgsql stable security definer set search_path=''
as $fn$
declare
  v_user_id uuid := (select auth.uid());
  v_legacy boolean := false;
begin
  if p_scope not in ('support','moderation','verification','member_lookup','payments_view','health_view') then
    return false;
  end if;
  if v_user_id is null then return false; end if;
  if public.is_amora_admin() then return true; end if;
  if to_regclass('public.amora_admin_staff_permissions') is not null then
    execute 'select exists(select 1 from public.amora_admin_staff_permissions where user_id=$1 and $2=any(permissions))'
      into v_legacy using v_user_id,p_scope;
  end if;
  return v_legacy or (p_scope='support' and public.is_amora_staff('support'));
end;
$fn$;
revoke all on function public.is_amora_staff_scope(text) from public,anon;
grant execute on function public.is_amora_staff_scope(text) to authenticated;
commit;
