-- Notify existing matches when a member shares music for discovery.
-- Staged on amora-prelaunch only. Validate in a separate development
-- database after the complete migration chain is available.

begin;

alter table public.notifications
  add column if not exists music_share_id uuid
    references public.amora_music_shares(id) on delete set null;

create unique index if not exists notifications_user_music_share_type_uidx
  on public.notifications(user_id, music_share_id, type)
  where music_share_id is not null;

-- Preserve every existing notification preference gate and add the
-- dedicated Music Discovery preference.
create or replace function private.amora_notification_allowed(p_user_id uuid, p_type text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when p_type = 'new_match' then coalesce(
      (select pref.likes_matches from public.member_notification_preferences pref
       where pref.user_id = p_user_id), true)
    when p_type = 'new_message' then coalesce(
      (select pref.messages from public.member_notification_preferences pref
       where pref.user_id = p_user_id), true)
    when p_type in ('moment_like','moment_comment') then coalesce(
      (select pref.moments from public.member_notification_preferences pref
       where pref.user_id = p_user_id), true)
    when p_type in ('community_post','event_rsvp','event_cancelled') then coalesce(
      (select pref.community_activity from public.member_notification_preferences pref
       where pref.user_id = p_user_id), true)
    when p_type = 'music_share' then coalesce(
      (select pref.music_discovery from public.member_notification_preferences pref
       where pref.user_id = p_user_id), true)
    else true
  end;
$$;

revoke all on function private.amora_notification_allowed(uuid, text)
  from public, anon, authenticated;

-- Music shares are visible only from discoverable profiles. Notify only
-- existing mutual matches (not every member), and suppress either-direction
-- blocks. No private note or external music URL is copied to the inbox.
create or replace function private.notify_amora_music_share()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if not exists (
    select 1
    from public.profiles profile
    where profile.id = new.user_id
      and profile.is_discoverable = true
      and profile.visibility in ('public','members')
  ) then
    return new;
  end if;

  insert into public.notifications(user_id,type,title,body,music_share_id)
  select
    case when match.user_a = new.user_id then match.user_b else match.user_a end,
    'music_share',
    'New music from your match',
    'Your match shared "' || left(new.title, 80) || '" by ' || left(new.artist, 80) || '.',
    new.id
  from public.matches match
  where (match.user_a = new.user_id or match.user_b = new.user_id)
    and private.amora_notification_allowed(
      case when match.user_a = new.user_id then match.user_b else match.user_a end,
      'music_share'
    )
    and not exists (
      select 1
      from public.user_blocks block_record
      where (block_record.blocker_id = new.user_id
             and block_record.blocked_user_id =
               case when match.user_a = new.user_id then match.user_b else match.user_a end)
         or (block_record.blocker_id =
               case when match.user_a = new.user_id then match.user_b else match.user_a end
             and block_record.blocked_user_id = new.user_id)
    )
  on conflict (user_id,music_share_id,type) where music_share_id is not null
  do update set title=excluded.title, body=excluded.body,
    created_at=now(), read_at=null;

  return new;
end;
$function$;

drop trigger if exists amora_music_share_notification_after_insert
  on public.amora_music_shares;
create trigger amora_music_share_notification_after_insert
after insert on public.amora_music_shares
for each row execute function private.notify_amora_music_share();

revoke all on function private.notify_amora_music_share()
  from public, anon, authenticated;

commit;
