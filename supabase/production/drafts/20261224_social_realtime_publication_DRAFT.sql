-- Production-specific Realtime publication for Amora social features.
-- DRAFT ONLY. Apply only after all listed feature schemas and their RLS policies exist.
-- This adds RLS-protected tables to the existing supabase_realtime publication;
-- it does not change RLS, grants, data or the existing messages publication entry.

do $preflight$
declare
  v_table text;
  v_tables text[] := array[
    'notifications',
    'amora_group_dates',
    'amora_communities',
    'amora_community_posts',
    'amora_events',
    'amora_music_shares'
  ];
begin
  if not exists (select 1 from pg_publication where pubname='supabase_realtime') then
    raise exception 'Expected existing supabase_realtime publication was not found';
  end if;
  if to_regclass('public.messages') is null
     or not exists (
       select 1 from pg_publication_tables
       where pubname='supabase_realtime' and schemaname='public' and tablename='messages'
     ) then
    raise exception 'Existing messages Realtime publication entry is missing';
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname='public' and tablename='notifications'
      and cmd='SELECT' and qual ilike '%auth.uid%'
  ) then
    raise exception 'Notifications require a member-scoped SELECT RLS policy before Realtime';
  end if;

  foreach v_table in array v_tables loop
    if to_regclass('public.'||v_table) is null then
      raise exception 'Required social Realtime table public.% is missing',v_table;
    end if;
    if not exists (
      select 1 from pg_class c
      join pg_namespace n on n.oid=c.relnamespace
      where n.nspname='public' and c.relname=v_table and c.relrowsecurity
    ) then
      raise exception 'Social Realtime table public.% must have RLS enabled',v_table;
    end if;
  end loop;
end;
$preflight$;

begin;

do $publication$
declare
  v_table text;
  v_tables text[] := array[
    'notifications',
    'amora_group_dates',
    'amora_communities',
    'amora_community_posts',
    'amora_events',
    'amora_music_shares'
  ];
begin
  foreach v_table in array v_tables loop
    if not exists (
      select 1 from pg_publication_tables
      where pubname='supabase_realtime'
        and schemaname='public'
        and tablename=v_table
    ) then
      execute format('alter publication supabase_realtime add table public.%I',v_table);
    end if;
  end loop;
end;
$publication$;

commit;

-- Verification: the six social tables above and public.messages should all
-- appear in pg_publication_tables for supabase_realtime. RLS remains enabled.
