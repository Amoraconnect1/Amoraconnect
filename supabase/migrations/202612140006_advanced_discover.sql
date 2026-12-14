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

commit;
