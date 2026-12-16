-- AmoraConnect private Double Date and Group Dating invitations.
-- Apply only to a separate development database before any production rollout.
begin;

create table if not exists public.amora_group_dates (
  id uuid primary key default gen_random_uuid(),
  host_user_id uuid not null references auth.users(id) on delete cascade,
  title text not null check (char_length(trim(title)) between 2 and 80),
  venue text not null check (char_length(trim(venue)) between 2 and 160),
  starts_at timestamptz not null,
  description text not null default '' check (char_length(description) <= 500),
  status text not null default 'planned' check (status in ('planned','cancelled')),
  created_at timestamptz not null default now(),
  constraint group_date_future check (starts_at > created_at)
);

create table if not exists public.amora_group_date_members (
  group_date_id uuid not null references public.amora_group_dates(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'invited' check (status in ('invited','accepted','declined')),
  responded_at timestamptz,
  created_at timestamptz not null default now(),
  primary key (group_date_id,user_id)
);

create index if not exists amora_group_date_members_user_idx
  on public.amora_group_date_members(user_id,created_at desc);
create index if not exists amora_group_dates_start_idx
  on public.amora_group_dates(starts_at);

alter table public.amora_group_dates enable row level security;
alter table public.amora_group_date_members enable row level security;

drop policy if exists "Members can view group dates they belong to" on public.amora_group_dates;
create policy "Members can view group dates they belong to"
on public.amora_group_dates for select to authenticated
using (exists (
  select 1 from public.amora_group_date_members m
  where m.group_date_id = amora_group_dates.id and m.user_id = (select auth.uid())
));

drop policy if exists "Members can view their own group date membership" on public.amora_group_date_members;
create policy "Members can view their own group date membership"
on public.amora_group_date_members for select to authenticated
using (user_id = (select auth.uid()));

create or replace function public.create_amora_group_date(
  p_title text,
  p_venue text,
  p_starts_at timestamptz,
  p_description text,
  p_invitee_ids uuid[]
)
returns uuid
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_user uuid := auth.uid();
  v_date_id uuid;
  v_invitee uuid;
  v_unique_ids uuid[];
begin
  if v_user is null then raise exception 'Sign in to create a group date.'; end if;
  if char_length(trim(coalesce(p_title,''))) not between 2 and 80 then raise exception 'Enter a date name between 2 and 80 characters.'; end if;
  if char_length(trim(coalesce(p_venue,''))) not between 2 and 160 then raise exception 'Enter a venue between 2 and 160 characters.'; end if;
  if p_starts_at <= now() or p_starts_at > now() + interval '90 days' then raise exception 'Choose a date within the next 90 days.'; end if;
  if char_length(coalesce(p_description,'')) > 500 then raise exception 'Details must be 500 characters or fewer.'; end if;
  select array_agg(distinct x) into v_unique_ids from unnest(coalesce(p_invitee_ids,'{}'::uuid[])) x where x is not null and x <> v_user;
  if coalesce(cardinality(v_unique_ids),0) not between 1 and 5 then raise exception 'Invite between 1 and 5 matches.'; end if;

  foreach v_invitee in array v_unique_ids loop
    if not exists (
      select 1 from public.matches m
      where (m.user_a = v_user and m.user_b = v_invitee)
         or (m.user_b = v_user and m.user_a = v_invitee)
    ) then raise exception 'You can only invite people you have matched with.'; end if;
    if exists (
      select 1 from public.user_blocks b
      where (b.blocker_id = v_user and b.blocked_user_id = v_invitee)
         or (b.blocker_id = v_invitee and b.blocked_user_id = v_user)
    ) then raise exception 'A blocked member cannot be invited.'; end if;
  end loop;

  insert into public.amora_group_dates(host_user_id,title,venue,starts_at,description)
  values(v_user,trim(p_title),trim(p_venue),p_starts_at,trim(coalesce(p_description,'')))
  returning id into v_date_id;

  insert into public.amora_group_date_members(group_date_id,user_id,status)
  values(v_date_id,v_user,'accepted');
  insert into public.amora_group_date_members(group_date_id,user_id,status)
  select v_date_id,x,'invited' from unnest(v_unique_ids) x;
  return v_date_id;
end;
$$;

create or replace function public.respond_amora_group_date(
  p_group_date_id uuid,
  p_response text
)
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare v_user uuid := auth.uid();
begin
  if v_user is null then raise exception 'Sign in first.'; end if;
  if p_response not in ('accepted','declined') then raise exception 'Invalid invitation response.'; end if;
  update public.amora_group_date_members m
  set status = p_response, responded_at = now()
  from public.amora_group_dates d
  where m.group_date_id = d.id
    and m.group_date_id = p_group_date_id
    and m.user_id = v_user
    and m.status = 'invited'
    and d.status = 'planned'
    and d.starts_at > now();
  if not found then raise exception 'This invitation is no longer available.'; end if;
end;
$$;

create or replace function public.cancel_amora_group_date(p_group_date_id uuid)
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
begin
  if auth.uid() is null then raise exception 'Sign in first.'; end if;
  update public.amora_group_dates
  set status = 'cancelled'
  where id = p_group_date_id and host_user_id = auth.uid() and status = 'planned' and starts_at > now();
  if not found then raise exception 'You cannot cancel this group date.'; end if;
end;
$$;


create or replace function public.get_amora_group_date_roster(p_group_date_id uuid)
returns table(user_id uuid, display_name text, username text, avatar_url text, status text)
language plpgsql
security definer
set search_path = public, auth
as $$
begin
  if auth.uid() is null or not exists (
    select 1 from public.amora_group_date_members m
    where m.group_date_id = p_group_date_id and m.user_id = auth.uid()
  ) then
    raise exception 'You are not part of this group date.';
  end if;
  return query
  select m.user_id, p.display_name, p.username, p.avatar_url, m.status
  from public.amora_group_date_members m
  left join public.profiles p on p.id = m.user_id
  where m.group_date_id = p_group_date_id
  order by case m.status when 'accepted' then 1 when 'invited' then 2 else 3 end, p.display_name;
end;
$$;

revoke all on function public.get_amora_group_date_roster(uuid) from public, anon;
grant execute on function public.get_amora_group_date_roster(uuid) to authenticated;

revoke all on function public.create_amora_group_date(text,text,timestamptz,text,uuid[]) from public, anon;
revoke all on function public.respond_amora_group_date(uuid,text) from public, anon;
revoke all on function public.cancel_amora_group_date(uuid) from public, anon;
grant execute on function public.create_amora_group_date(text,text,timestamptz,text,uuid[]) to authenticated;
grant execute on function public.respond_amora_group_date(uuid,text) to authenticated;
grant execute on function public.cancel_amora_group_date(uuid) to authenticated;

grant select on public.amora_group_dates, public.amora_group_date_members to authenticated;
commit;
