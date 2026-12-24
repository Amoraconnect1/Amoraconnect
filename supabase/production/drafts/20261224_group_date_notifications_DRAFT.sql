-- Production-specific Group Dates notification compatibility.
-- DRAFT ONLY. Requires the production Group Dates foundation and notification baseline.
-- Existing match notifications remain valid; match_id becomes nullable for feature notices.

do $preflight$
begin
  if to_regclass('public.notifications') is null
     or to_regclass('public.amora_group_dates') is null
     or to_regclass('public.amora_group_date_members') is null then
    raise exception 'Group Date notifications require notifications and Group Dates tables';
  end if;
  if to_regprocedure('public.is_amora_app_available()') is null
     or to_regprocedure('public.is_amora_feature_enabled(text)') is null then
    raise exception 'Group Date notifications require app and feature gates';
  end if;
  if not exists (
    select 1 from pg_constraint
    where conrelid='public.notifications'::regclass
      and conname='notifications_type_check'
      and contype='c'
      and pg_get_constraintdef(oid) = 'CHECK ((type = ''new_match''::text))'
  ) then
    raise exception 'Expected notifications_type_check new_match baseline was not found';
  end if;
  if not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='notifications'
      and column_name='match_id' and is_nullable='NO'
  ) then
    raise exception 'Expected notifications.match_id NOT NULL baseline was not found';
  end if;
  if exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='notifications' and column_name='group_date_id'
  ) then
    raise exception 'notifications.group_date_id already exists; inspect before applying this draft';
  end if;
end;
$preflight$;

begin;

alter table public.notifications
  alter column match_id drop not null,
  add column group_date_id uuid references public.amora_group_dates(id) on delete set null;

alter table public.notifications
  drop constraint notifications_type_check,
  add constraint notifications_type_check
  check (type in ('new_match','group_date_invite','group_date_response','group_date_cancelled'));

create unique index notifications_user_group_date_type_uidx
  on public.notifications(user_id,group_date_id,type)
  where group_date_id is not null;

create or replace function public.amora_notify_group_date_invitation()
returns trigger
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_date public.amora_group_dates%rowtype;
begin
  if new.status <> 'invited'
     or not public.is_amora_app_available()
     or not public.is_amora_feature_enabled('group_dates_enabled') then
    return new;
  end if;

  select * into v_date
  from public.amora_group_dates d
  where d.id=new.group_date_id and d.status='planned' and d.starts_at>now();

  if not found or v_date.host_user_id=new.user_id then
    return new;
  end if;

  insert into public.notifications(user_id,match_id,type,title,body,group_date_id)
  values(new.user_id,null,'group_date_invite','New group date invitation',
    'A match invited you to a group date. Open Group Dates to respond.',new.group_date_id)
  on conflict (user_id,group_date_id,type) where group_date_id is not null
  do update set title=excluded.title,body=excluded.body,created_at=now(),read_at=null;

  return new;
end;
$fn$;

create or replace function public.amora_notify_group_date_response()
returns trigger
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_host uuid;
begin
  if old.status <> 'invited'
     or new.status not in ('accepted','declined')
     or not public.is_amora_app_available()
     or not public.is_amora_feature_enabled('group_dates_enabled') then
    return new;
  end if;

  select host_user_id into v_host
  from public.amora_group_dates
  where id=new.group_date_id and status='planned';

  if v_host is null or v_host=new.user_id then
    return new;
  end if;

  insert into public.notifications(user_id,match_id,type,title,body,group_date_id)
  values(v_host,null,'group_date_response','Group date invitation updated',
    'A member responded to your group date invitation.',new.group_date_id)
  on conflict (user_id,group_date_id,type) where group_date_id is not null
  do update set title=excluded.title,body=excluded.body,created_at=now(),read_at=null;

  return new;
end;
$fn$;

create or replace function public.amora_notify_group_date_cancelled()
returns trigger
language plpgsql
security definer
set search_path = ''
as $fn$
begin
  if old.status='cancelled' or new.status<>'cancelled'
     or not public.is_amora_app_available()
     or not public.is_amora_feature_enabled('group_dates_enabled') then
    return new;
  end if;

  insert into public.notifications(user_id,match_id,type,title,body,group_date_id)
  select m.user_id,null,'group_date_cancelled','Group date cancelled',
    'The host cancelled a group date you were invited to.',new.id
  from public.amora_group_date_members m
  where m.group_date_id=new.id
    and m.user_id<>new.host_user_id
    and not public.are_users_blocked(new.host_user_id,m.user_id)
  on conflict (user_id,group_date_id,type) where group_date_id is not null
  do update set title=excluded.title,body=excluded.body,created_at=now(),read_at=null;

  return new;
end;
$fn$;

revoke all on function public.amora_notify_group_date_invitation() from public,anon,authenticated;
revoke all on function public.amora_notify_group_date_response() from public,anon,authenticated;
revoke all on function public.amora_notify_group_date_cancelled() from public,anon,authenticated;

drop trigger if exists amora_group_date_invitation_notification on public.amora_group_date_members;
create trigger amora_group_date_invitation_notification
after insert on public.amora_group_date_members
for each row execute function public.amora_notify_group_date_invitation();

drop trigger if exists amora_group_date_response_notification on public.amora_group_date_members;
create trigger amora_group_date_response_notification
after update of status on public.amora_group_date_members
for each row execute function public.amora_notify_group_date_response();

drop trigger if exists amora_group_date_cancelled_notification on public.amora_group_dates;
create trigger amora_group_date_cancelled_notification
after update of status on public.amora_group_dates
for each row execute function public.amora_notify_group_date_cancelled();

commit;

-- Existing match notifications retain their unique key and type. New group-date
-- notifications carry no match_id, use group_date_id, and are delivered only to
-- the invitee, host, or existing participants as appropriate.
