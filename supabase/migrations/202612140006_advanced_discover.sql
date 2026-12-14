-- Advanced Discover tools for AmoraConnect. Apply only to the separate development database.
begin;

create table if not exists public.profile_super_likes (
  id uuid primary key default gen_random_uuid(),
  from_user_id uuid not null references auth.users(id) on delete cascade,
  to_user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  constraint profile_super_likes_not_self check (from_user_id <> to_user_id),
  constraint profile_super_likes_once unique (from_user_id,to_user_id)
);
alter table public.profile_super_likes enable row level security;
revoke all on public.profile_super_likes from anon;
grant select, insert on public.profile_super_likes to authenticated;
drop policy if exists "Members can send super likes" on public.profile_super_likes;
create policy "Members can send super likes" on public.profile_super_likes for insert to authenticated
with check (auth.uid() = from_user_id and exists (select 1 from public.profiles p where p.id = to_user_id and p.is_discoverable = true and p.visibility in ('public','members')));
drop policy if exists "Members can view super likes involving them" on public.profile_super_likes;
create policy "Members can view super likes involving them" on public.profile_super_likes for select to authenticated
using (auth.uid() = from_user_id or auth.uid() = to_user_id);

create policy "Members can undo their own passes" on public.profile_passes for delete to authenticated
using (auth.uid() = from_user_id);

create or replace function public.undo_last_amora_pass()
returns boolean language plpgsql security definer set search_path = ''
as $$
declare removed_id uuid;
begin
  delete from public.profile_passes p
  where p.id = (
    select id from public.profile_passes
    where from_user_id = (select auth.uid())
    order by created_at desc, id desc limit 1
  ) returning p.id into removed_id;
  return removed_id is not null;
end;
$$;
revoke all on function public.undo_last_amora_pass() from public, anon;
grant execute on function public.undo_last_amora_pass() to authenticated;

create or replace function public.get_amora_likes_received()
returns table (id uuid, display_name text, username text, avatar_url text, country text, is_super_like boolean, liked_at timestamptz)
language sql stable security definer set search_path = ''
as $
  select p.id, p.display_name, p.username, p.avatar_url, p.country,
         (s.id is not null) as is_super_like, l.created_at
  from public.profile_likes l
  join public.profiles p on p.id = l.from_user_id
  left join public.profile_super_likes s on s.from_user_id = l.from_user_id and s.to_user_id = l.to_user_id
  where l.to_user_id = (select auth.uid())
    and p.is_discoverable = true and p.visibility in ('public','members')
    and not exists (select 1 from public.user_blocks b where (b.blocker_id = l.from_user_id and b.blocked_user_id = (select auth.uid())) or (b.blocker_id = (select auth.uid()) and b.blocked_user_id = l.from_user_id))
  order by l.created_at desc limit 50;
$;
revoke all on function public.get_amora_likes_received() from public, anon;
grant execute on function public.get_amora_likes_received() to authenticated;

commit;
