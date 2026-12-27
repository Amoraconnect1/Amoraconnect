-- Production-specific Amora Events notifications.
-- DRAFT ONLY. Requires Group Dates and Community notification compatibility plus Events foundation.

do $preflight$
declare v_type_check text;
begin
  if to_regclass('public.notifications') is null
     or to_regclass('public.amora_events') is null
     or to_regclass('public.amora_event_rsvps') is null then
    raise exception 'Event notifications require notifications and Events tables';
  end if;
  if to_regprocedure('public.is_amora_app_available()') is null
     or to_regprocedure('public.is_amora_feature_enabled(text)') is null
     or to_regprocedure('public.are_users_blocked(uuid,uuid)') is null then
    raise exception 'Event notifications require app, feature and block helpers';
  end if;
  select pg_get_constraintdef(oid) into v_type_check
  from pg_constraint
  where conrelid='public.notifications'::regclass and conname='notifications_type_check' and contype='c';
  if v_type_check is null
     or position('new_match' in v_type_check)=0
     or position('group_date_invite' in v_type_check)=0
     or position('community_post' in v_type_check)=0 then
    raise exception 'Expected Group Dates and Community notification types were not found';
  end if;
  if not exists (select 1 from information_schema.columns where table_schema='public' and table_name='notifications' and column_name='community_post_id')
     or exists (select 1 from information_schema.columns where table_schema='public' and table_name='notifications' and column_name='event_id') then
    raise exception 'Expected community notification compatibility or event_id baseline is missing';
  end if;
end;
$preflight$;

begin;

alter table public.notifications
  add column event_id uuid references public.amora_events(id) on delete set null;

alter table public.notifications
  drop constraint notifications_type_check,
  add constraint notifications_type_check
  check (type in (
    'new_match','group_date_invite','group_date_response','group_date_cancelled',
    'community_post','event_rsvp','event_cancelled'
  ));

create unique index notifications_user_event_type_uidx
  on public.notifications(user_id,event_id,type)
  where event_id is not null;

create or replace function public.amora_notify_event_rsvp()
returns trigger
language plpgsql
security definer
set search_path = ''
as $fn$
declare v_host uuid;
begin
  if new.status<>'going'
     or (tg_op='UPDATE' and old.status='going')
     or not public.is_amora_app_available()
     or not public.is_amora_feature_enabled('events_enabled') then
    return new;
  end if;

  select host_user_id into v_host
  from public.amora_events
  where id=new.event_id and status='planned' and starts_at>now();

  if v_host is null or v_host=new.user_id
     or public.are_users_blocked(new.user_id,v_host) then
    return new;
  end if;

  insert into public.notifications(user_id,match_id,type,title,body,event_id)
  values(v_host,null,'event_rsvp','New event RSVP',
    'A member is going to your event.',new.event_id)
  on conflict (user_id,event_id,type) where event_id is not null
  do update set title=excluded.title,body=excluded.body,created_at=now(),read_at=null;

  return new;
end;
$fn$;

create or replace function public.amora_notify_event_cancelled()
returns trigger
language plpgsql
security definer
set search_path = ''
as $fn$
begin
  if old.status='cancelled' or new.status<>'cancelled'
     or not public.is_amora_app_available()
     or not public.is_amora_feature_enabled('events_enabled') then
    return new;
  end if;

  insert into public.notifications(user_id,match_id,type,title,body,event_id)
  select r.user_id,null,'event_cancelled','Event cancelled',
    'The host cancelled an event you planned to attend.',new.id
  from public.amora_event_rsvps r
  where r.event_id=new.id
    and r.user_id<>new.host_user_id
    and not public.are_users_blocked(new.host_user_id,r.user_id)
  on conflict (user_id,event_id,type) where event_id is not null
  do update set title=excluded.title,body=excluded.body,created_at=now(),read_at=null;

  return new;
end;
$fn$;

revoke all on function public.amora_notify_event_rsvp() from public,anon,authenticated;
revoke all on function public.amora_notify_event_cancelled() from public,anon,authenticated;

drop trigger if exists amora_event_rsvp_notification on public.amora_event_rsvps;
create trigger amora_event_rsvp_notification
after insert or update of status on public.amora_event_rsvps
for each row execute function public.amora_notify_event_rsvp();

drop trigger if exists amora_event_cancelled_notification on public.amora_events;
create trigger amora_event_cancelled_notification
after update of status on public.amora_events
for each row execute function public.amora_notify_event_cancelled();

comment on column public.notifications.event_id is
  'Optional event context for event RSVP and cancellation notifications.';

commit;
