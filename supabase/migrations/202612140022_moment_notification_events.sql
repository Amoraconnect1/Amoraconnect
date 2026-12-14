-- Moment likes and approved comments create private inbox notifications.
-- Staged on amora-prelaunch only. Test against a separate development database
-- before applying the complete migration set anywhere else.

begin;

alter table public.notifications
  add column if not exists moment_id uuid references public.moments(id) on delete set null;

create unique index if not exists notifications_user_moment_type_uidx
  on public.notifications(user_id, moment_id, type)
  where moment_id is not null;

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
    else true
  end;
$$;

revoke all on function private.amora_notification_allowed(uuid, text)
  from public, anon, authenticated;

create or replace function private.notify_amora_moment_like()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_owner uuid;
begin
  select m.user_id into v_owner
  from public.moments m
  where m.id = new.moment_id
    and m.expires_at > now()
    and m.moderation_status = 'approved';

  if v_owner is null or v_owner = new.user_id then
    return new;
  end if;

  if not private.amora_notification_allowed(v_owner, 'moment_like') then
    return new;
  end if;

  insert into public.notifications(user_id,type,title,body,moment_id)
  values(v_owner,'moment_like','Someone liked your Moment',
    'A member liked one of your Moments.',new.moment_id)
  on conflict (user_id,moment_id,type) where moment_id is not null
  do update set title=excluded.title, body=excluded.body,
    created_at=now(), read_at=null;

  return new;
end;
$function$;

create or replace function private.notify_amora_moment_comment()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_owner uuid;
begin
  if new.moderation_status <> 'approved' then
    return new;
  end if;

  select m.user_id into v_owner
  from public.moments m
  where m.id = new.moment_id
    and m.expires_at > now()
    and m.moderation_status = 'approved';

  if v_owner is null or v_owner = new.user_id then
    return new;
  end if;

  if not private.amora_notification_allowed(v_owner, 'moment_comment') then
    return new;
  end if;

  insert into public.notifications(user_id,type,title,body,moment_id)
  values(v_owner,'moment_comment','New comment on your Moment',
    'A member commented on one of your Moments.',new.moment_id)
  on conflict (user_id,moment_id,type) where moment_id is not null
  do update set title=excluded.title, body=excluded.body,
    created_at=now(), read_at=null;

  return new;
end;
$function$;

drop trigger if exists amora_moment_like_notification_after_insert on public.moment_likes;
create trigger amora_moment_like_notification_after_insert
after insert on public.moment_likes
for each row execute function private.notify_amora_moment_like();

drop trigger if exists amora_moment_comment_notification_after_approval on public.moment_comments;
create trigger amora_moment_comment_notification_after_approval
after insert or update of moderation_status on public.moment_comments
for each row
when (new.moderation_status = 'approved')
execute function private.notify_amora_moment_comment();

revoke all on function private.notify_amora_moment_like() from public, anon, authenticated;
revoke all on function private.notify_amora_moment_comment() from public, anon, authenticated;

commit;
