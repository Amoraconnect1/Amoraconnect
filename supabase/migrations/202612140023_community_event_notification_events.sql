-- Community and event activity notifications.
-- Staged on amora-prelaunch only. Validate against a separate development
-- database after the full migration chain is reviewed; never apply to production
-- as part of this pre-launch build.

begin;

alter table public.notifications
  add column if not exists community_id uuid references public.amora_communities(id) on delete set null,
  add column if not exists event_id uuid references public.amora_events(id) on delete set null;

create unique index if not exists notifications_user_community_type_uidx
  on public.notifications(user_id, community_id, type)
  where community_id is not null;

create unique index if not exists notifications_user_event_type_uidx
  on public.notifications(user_id, event_id, type)
  where event_id is not null;

-- Extend the private preference gate without changing existing match,
-- message, or Moment behavior.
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
    else true
  end;
$$;

revoke all on function private.amora_notification_allowed(uuid, text)
  from public, anon, authenticated;

-- Notify current members when someone posts in a community. The post body is
-- not copied into the notification, and the author never receives their own.
create or replace function private.notify_amora_community_post()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  insert into public.notifications(user_id,type,title,body,community_id)
  select member.user_id,
    'community_post',
    'New community activity',
    'A member shared a new post in a community you joined.',
    new.community_id
  from public.amora_community_members member
  join public.amora_communities community
    on community.id = member.community_id and community.is_active
  where member.community_id = new.community_id
    and member.user_id <> new.user_id
    and private.amora_notification_allowed(member.user_id, 'community_post')
  on conflict (user_id,community_id,type) where community_id is not null
  do update set title=excluded.title, body=excluded.body,
    created_at=now(), read_at=null;

  return new;
end;
$function$;

drop trigger if exists amora_community_post_notification_after_insert
  on public.amora_community_posts;
create trigger amora_community_post_notification_after_insert
after insert on public.amora_community_posts
for each row execute function private.notify_amora_community_post();

-- Notify an event host when another member confirms attendance.
create or replace function private.notify_amora_event_rsvp()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_host uuid;
  v_title text;
begin
  if new.status <> 'going' then
    return new;
  end if;

  select event.host_user_id, event.title
  into v_host, v_title
  from public.amora_events event
  where event.id = new.event_id
    and event.status = 'planned'
    and event.starts_at > now();

  if v_host is null or v_host = new.user_id then
    return new;
  end if;

  if not private.amora_notification_allowed(v_host, 'event_rsvp') then
    return new;
  end if;

  insert into public.notifications(user_id,type,title,body,event_id)
  values(v_host,'event_rsvp','Someone joined your event',
    'A member is going to "' || left(v_title, 70) || '".',new.event_id)
  on conflict (user_id,event_id,type) where event_id is not null
  do update set title=excluded.title, body=excluded.body,
    created_at=now(), read_at=null;

  return new;
end;
$function$;

drop trigger if exists amora_event_rsvp_notification_after_change
  on public.amora_event_rsvps;
create trigger amora_event_rsvp_notification_after_change
after insert or update on public.amora_event_rsvps
for each row execute function private.notify_amora_event_rsvp();

-- Notify attendees when the host cancels a planned event.
create or replace function private.notify_amora_event_cancelled()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if old.status = 'cancelled' or new.status <> 'cancelled' then
    return new;
  end if;

  insert into public.notifications(user_id,type,title,body,event_id)
  select rsvp.user_id,
    'event_cancelled',
    'An event was cancelled',
    'The host cancelled "' || left(new.title, 70) || '".',
    new.id
  from public.amora_event_rsvps rsvp
  where rsvp.event_id = new.id
    and rsvp.user_id <> new.host_user_id
    and private.amora_notification_allowed(rsvp.user_id, 'event_cancelled')
  on conflict (user_id,event_id,type) where event_id is not null
  do update set title=excluded.title, body=excluded.body,
    created_at=now(), read_at=null;

  return new;
end;
$function$;

drop trigger if exists amora_event_cancelled_notification_after_update
  on public.amora_events;
create trigger amora_event_cancelled_notification_after_update
after update of status on public.amora_events
for each row execute function private.notify_amora_event_cancelled();

revoke all on function private.notify_amora_community_post() from public, anon, authenticated;
revoke all on function private.notify_amora_event_rsvp() from public, anon, authenticated;
revoke all on function private.notify_amora_event_cancelled() from public, anon, authenticated;

commit;
