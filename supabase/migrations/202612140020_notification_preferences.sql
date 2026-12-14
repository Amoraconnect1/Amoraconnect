-- Member-controlled notification preferences.
-- Staged for prelaunch only; do not apply to production until the full migration set is tested.

create table if not exists public.member_notification_preferences (
  user_id uuid primary key references auth.users(id) on delete cascade,
  likes_matches boolean not null default true,
  messages boolean not null default true,
  moments boolean not null default true,
  community_activity boolean not null default true,
  music_discovery boolean not null default true,
  product_updates boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.member_notification_preferences enable row level security;

drop policy if exists "Members read their own notification preferences"
  on public.member_notification_preferences;
create policy "Members read their own notification preferences"
  on public.member_notification_preferences
  for select to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "Members create their own notification preferences"
  on public.member_notification_preferences;
create policy "Members create their own notification preferences"
  on public.member_notification_preferences
  for insert to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists "Members update their own notification preferences"
  on public.member_notification_preferences;
create policy "Members update their own notification preferences"
  on public.member_notification_preferences
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

revoke all on public.member_notification_preferences from public, anon;
grant select, insert, update on public.member_notification_preferences to authenticated;

-- Only the match notification event currently exists in the database schema.
-- Unknown/future notification types remain allowed until their event source is
-- explicitly wired to the matching preference category.
create or replace function private.amora_notification_allowed(p_user_id uuid, p_type text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when p_type = 'new_match' then coalesce(
      (select pref.likes_matches
       from public.member_notification_preferences as pref
       where pref.user_id = p_user_id),
      true
    )
    else true
  end;
$$;

revoke all on function private.amora_notification_allowed(uuid, text) from public;
revoke all on function private.amora_notification_allowed(uuid, text) from anon, authenticated;

-- Respect each member's likes/matches setting at the moment a match is created.
create or replace function private.create_match_notifications()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  insert into public.notifications (user_id, type, title, body, match_id)
  select
    recipient.user_id,
    'new_match',
    'It’s a match!',
    'You and another member liked each other. You can now start a conversation.',
    new.id
  from (values (new.user_a), (new.user_b)) as recipient(user_id)
  where private.amora_notification_allowed(recipient.user_id, 'new_match')
  on conflict (user_id, match_id, type) do nothing;

  return new;
end;
$function$;

comment on table public.member_notification_preferences is
  'Per-member notification category choices. Essential account, security and billing notices are not user-disableable.';
