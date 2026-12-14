-- Connect real-time database events to member notification preferences.
-- Staged for the Amora pre-launch branch only. Apply only after the full
-- migration set has been reviewed and tested in a separate development project.

begin;

-- The preference helper is private and intentionally not callable by clients.
create or replace function private.amora_notification_allowed(p_user_id uuid, p_type text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when p_type in ('new_match') then coalesce(
      (select pref.likes_matches
       from public.member_notification_preferences as pref
       where pref.user_id = p_user_id),
      true
    )
    when p_type = 'new_message' then coalesce(
      (select pref.messages
       from public.member_notification_preferences as pref
       where pref.user_id = p_user_id),
      true
    )
    else true
  end;
$$;

revoke all on function private.amora_notification_allowed(uuid, text) from public, anon, authenticated;

-- A mutual match creates one inbox notification for each member, unless
-- that member has disabled likes/matches notifications.
create or replace function private.create_match_notifications()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  insert into public.notifications (user_id, type, title, body, match_id)
  select recipient.user_id,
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

drop trigger if exists amora_match_notification_after_insert on public.matches;
create trigger amora_match_notification_after_insert
after insert on public.matches
for each row execute function private.create_match_notifications();

-- A new message notifies only the other participant. Message text and media
-- paths are deliberately excluded from notification payloads for privacy.
create or replace function private.create_message_notification()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_match_id uuid;
  v_recipient uuid;
begin
  select c.match_id,
    case
      when m.user_a = new.sender_id then m.user_b
      when m.user_b = new.sender_id then m.user_a
      else null
    end
  into v_match_id, v_recipient
  from public.conversations as c
  join public.matches as m on m.id = c.match_id
  where c.id = new.conversation_id;

  if v_recipient is null or v_match_id is null then
    return new;
  end if;

  if not private.amora_notification_allowed(v_recipient, 'new_message') then
    return new;
  end if;

  insert into public.notifications (user_id, type, title, body, match_id)
  values (
    v_recipient,
    'new_message',
    'New message',
    'You have a new message. Open Amora to read it.',
    v_match_id
  )
  on conflict (user_id, match_id, type) do update
    set title = excluded.title,
        body = excluded.body,
        created_at = now(),
        read_at = null;

  return new;
end;
$function$;

drop trigger if exists amora_message_notification_after_insert on public.messages;
create trigger amora_message_notification_after_insert
after insert on public.messages
for each row execute function private.create_message_notification();

revoke all on function private.create_match_notifications() from public, anon, authenticated;
revoke all on function private.create_message_notification() from public, anon, authenticated;

commit;
