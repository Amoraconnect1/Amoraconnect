-- Production-specific Community post notifications.
-- DRAFT ONLY. Requires the Group Dates notification compatibility and Communities foundations.

do $preflight$
declare v_type_check text;
begin
  if to_regclass('public.notifications') is null
     or to_regclass('public.amora_communities') is null
     or to_regclass('public.amora_community_posts') is null then
    raise exception 'Community notifications require notifications and Communities tables';
  end if;
  if to_regprocedure('public.is_amora_app_available()') is null
     or to_regprocedure('public.is_amora_feature_enabled(text)') is null
     or to_regprocedure('public.are_users_blocked(uuid,uuid)') is null then
    raise exception 'Community notifications require app, feature and block helpers';
  end if;
  select pg_get_constraintdef(oid) into v_type_check
  from pg_constraint
  where conrelid='public.notifications'::regclass and conname='notifications_type_check' and contype='c';
  if v_type_check is null
     or position('new_match' in v_type_check)=0
     or position('group_date_invite' in v_type_check)=0
     or position('group_date_response' in v_type_check)=0
     or position('group_date_cancelled' in v_type_check)=0 then
    raise exception 'Expected Group Dates notification type constraint was not found';
  end if;
  if not exists (select 1 from information_schema.columns where table_schema='public' and table_name='notifications' and column_name='group_date_id')
     or not exists (select 1 from information_schema.columns where table_schema='public' and table_name='notifications' and column_name='title')
     or not exists (select 1 from information_schema.columns where table_schema='public' and table_name='notifications' and column_name='body')
     or not exists (select 1 from information_schema.columns where table_schema='public' and table_name='notifications' and column_name='read_at') then
    raise exception 'Notification compatibility columns are incomplete';
  end if;
  if exists (select 1 from information_schema.columns where table_schema='public' and table_name='notifications' and column_name in ('community_id','community_post_id')) then
    raise exception 'Community notification columns already exist; inspect before applying';
  end if;
end;
$preflight$;

begin;

alter table public.notifications
  add column community_id uuid references public.amora_communities(id) on delete set null,
  add column community_post_id uuid references public.amora_community_posts(id) on delete set null;

alter table public.notifications
  drop constraint notifications_type_check,
  add constraint notifications_type_check
  check (type in (
    'new_match','group_date_invite','group_date_response','group_date_cancelled',
    'community_post'
  ));

create unique index notifications_user_community_post_type_uidx
  on public.notifications(user_id,community_post_id,type)
  where community_post_id is not null;

create or replace function public.amora_notify_community_post()
returns trigger
language plpgsql
security definer
set search_path = ''
as $fn$
begin
  if not public.is_amora_app_available()
     or not public.is_amora_feature_enabled('communities_enabled') then
    return new;
  end if;

  insert into public.notifications(
    user_id,match_id,type,title,body,community_id,community_post_id
  )
  select m.user_id,null,'community_post','New community post',
    'A member shared a new post in a community you joined.',
    new.community_id,new.id
  from public.amora_community_members m
  where m.community_id=new.community_id
    and m.user_id<>new.user_id
    and not public.are_users_blocked(new.user_id,m.user_id)
  on conflict (user_id,community_post_id,type) where community_post_id is not null
  do nothing;

  return new;
end;
$fn$;

revoke all on function public.amora_notify_community_post() from public,anon,authenticated;

drop trigger if exists amora_community_post_notification on public.amora_community_posts;
create trigger amora_community_post_notification
after insert on public.amora_community_posts
for each row execute function public.amora_notify_community_post();

comment on column public.notifications.community_id is
  'Optional community context for community post notifications.';
comment on column public.notifications.community_post_id is
  'Optional post reference for community notifications; null after post deletion.';

commit;
