-- AmoraConnect production Realtime publication alignment — DRAFT ONLY.
-- The current client subscribes to messages and user-filtered notifications.
-- messages is already published in production; notifications is not.
-- Schedule after notification schema and RLS policies are installed.

begin;

do $preflight$
begin
  if to_regclass('public.notifications') is null then
    raise exception 'public.notifications is missing';
  end if;
  if not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='notifications' and column_name='user_id'
  ) then
    raise exception 'notifications.user_id is missing';
  end if;
  if not exists (
    select 1 from pg_publication where pubname='supabase_realtime'
  ) then
    raise exception 'supabase_realtime publication is missing; provision it through the approved Supabase publication workflow';
  end if;
end;
$preflight$;

do $publication$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname='supabase_realtime'
      and schemaname='public'
      and tablename='notifications'
  ) then
    alter publication supabase_realtime add table public.notifications;
  end if;
end;
$publication$;

commit;

-- Verify only the intended client tables are published for this feature set:
-- public.messages and public.notifications.
-- Client subscriptions always filter notifications by user_id and rely on
-- notifications RLS to return only the signed-in member's rows.
