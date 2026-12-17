-- AmoraConnect staff member lookup (draft only).
-- Dependency: admin/staff foundation from candidate bundle 04, including
-- public.is_amora_admin() and public.is_amora_staff_scope(text).
-- No production DDL has been executed.

begin;

create table if not exists public.amora_admin_member_lookup_audit (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid null references auth.users(id) on delete set null,
  searched_member_id uuid null references auth.users(id) on delete set null,
  reason text not null check (char_length(trim(reason)) between 5 and 300),
  created_at timestamptz not null default now()
);
create index if not exists amora_admin_member_lookup_audit_created_idx
  on public.amora_admin_member_lookup_audit(created_at desc);
alter table public.amora_admin_member_lookup_audit enable row level security;
revoke all on public.amora_admin_member_lookup_audit from public,anon,authenticated;
grant all on public.amora_admin_member_lookup_audit to service_role;

create or replace function public.admin_search_members(
  p_query text,
  p_reason text,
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
volatile
security definer
set search_path = ''
as $function$
declare
  v_query text := trim(coalesce(p_query,''));
  v_reason text := trim(coalesce(p_reason,''));
  v_actor uuid := (select auth.uid());
  v_limit integer := least(greatest(coalesce(p_limit,25),1),50);
begin
  if not public.is_amora_admin()
     and not public.is_amora_staff_scope('member_lookup') then
    raise exception 'Member lookup permission required' using errcode='42501';
  end if;

  if char_length(v_query) < 2 or char_length(v_query) > 50 then
    raise exception 'Search must contain between 2 and 50 characters';
  end if;
  if char_length(v_reason) < 5 or char_length(v_reason) > 300 then
    raise exception 'Enter a reason for this member lookup (5–300 characters)';
  end if;

  insert into public.amora_admin_member_lookup_audit(actor_id,searched_member_id,reason)
  select v_actor,p.id,v_reason
  from public.profiles p
  where strpos(lower(p.username),lower(v_query)) > 0
     or strpos(lower(p.display_name),lower(v_query)) > 0
  order by p.created_at desc
  limit v_limit;

  return query
  select p.id,p.username,p.display_name,p.created_at,p.is_discoverable,p.visibility
  from public.profiles p
  where strpos(lower(p.username),lower(v_query)) > 0
     or strpos(lower(p.display_name),lower(v_query)) > 0
  order by p.created_at desc
  limit v_limit;
end;
$function$;

revoke all on function public.admin_search_members(text,text,integer) from public,anon;
grant execute on function public.admin_search_members(text,text,integer) to authenticated;

create or replace function public.admin_list_member_lookup_audit(p_limit integer default 100)
returns table(
  actor_username text,
  member_username text,
  member_display_name text,
  reason text,
  created_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $function$
begin
  if not public.is_amora_admin() then
    raise exception 'Owner administrator access required' using errcode='42501';
  end if;
  if p_limit is null or p_limit<1 or p_limit>200 then
    raise exception 'Audit limit must be between 1 and 200';
  end if;
  return query
    select actor.username,member.username,member.display_name,a.reason,a.created_at
    from public.amora_admin_member_lookup_audit a
    left join public.profiles actor on actor.id=a.actor_id
    left join public.profiles member on member.id=a.searched_member_id
    order by a.created_at desc
    limit p_limit;
end;
$function$;
revoke all on function public.admin_list_member_lookup_audit(integer) from public,anon,service_role;
grant execute on function public.admin_list_member_lookup_audit(integer) to authenticated;

commit;
