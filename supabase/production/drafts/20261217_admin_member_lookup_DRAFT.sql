-- AmoraConnect staff member lookup (draft only).
-- Dependency: admin/staff foundation from candidate bundle 04, including
-- public.is_amora_admin() and public.is_amora_staff_scope(text).
-- No production DDL has been executed.

begin;

create or replace function public.admin_search_members(
  p_query text,
  p_limit integer default 25
)
returns table(
  member_id uuid,
  username text,
  display_name text,
  created_at timestamptz,
  is_discoverable boolean,
  visibility text
)
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  v_query text := trim(coalesce(p_query,''));
  v_limit integer := least(greatest(coalesce(p_limit,25),1),50);
begin
  if not public.is_amora_admin()
     and not public.is_amora_staff_scope('member_lookup') then
    raise exception 'Member lookup permission required' using errcode='42501';
  end if;

  if char_length(v_query) < 2 or char_length(v_query) > 50 then
    raise exception 'Search must contain between 2 and 50 characters';
  end if;

  return query
  select p.id,p.username,p.display_name,p.created_at,p.is_discoverable,p.visibility
  from public.profiles p
  where strpos(lower(p.username),lower(v_query)) > 0
     or strpos(lower(p.display_name),lower(v_query)) > 0
  order by p.created_at desc
  limit v_limit;
end;
$function$;

revoke all on function public.admin_search_members(text,integer) from public,anon;
grant execute on function public.admin_search_members(text,integer) to authenticated;

commit;
