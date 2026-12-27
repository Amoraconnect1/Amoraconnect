\set ON_ERROR_STOP on

DO $publication_assertions$
DECLARE v_missing text[];
BEGIN
 SELECT array_agg(required.table_name)
 INTO v_missing
 FROM unnest(ARRAY[
  'messages','notifications','amora_group_dates','amora_communities',
  'amora_community_posts','amora_events','amora_music_shares'
 ]) AS required(table_name)
 WHERE NOT EXISTS (
  SELECT 1 FROM pg_publication_tables p
  WHERE p.pubname='supabase_realtime'
    AND p.schemaname='public'
    AND p.tablename=required.table_name
 );
 IF coalesce(cardinality(v_missing),0)>0 THEN
  RAISE EXCEPTION 'Realtime publication is missing tables: %',v_missing;
 END IF;

 IF EXISTS (
  SELECT 1 FROM unnest(ARRAY[
   'notifications','amora_group_dates','amora_communities',
   'amora_community_posts','amora_events','amora_music_shares'
  ]) AS required(table_name)
  JOIN pg_class c ON c.relname=required.table_name
  JOIN pg_namespace n ON n.oid=c.relnamespace AND n.nspname='public'
  WHERE NOT c.relrowsecurity
 ) THEN
  RAISE EXCEPTION 'A social Realtime table has RLS disabled';
 END IF;

 IF NOT EXISTS (
  SELECT 1 FROM pg_policies
  WHERE schemaname='public' AND tablename='notifications'
    AND cmd='SELECT' AND qual ilike '%auth.uid%'
 ) THEN
  RAISE EXCEPTION 'Notifications Realtime must retain member-scoped SELECT RLS';
 END IF;
END
$publication_assertions$;

-- Applying the migration twice is expected to be harmless.
\i supabase/production/drafts/20261224_social_realtime_publication_DRAFT.sql

DO $idempotency$
BEGIN
 IF (SELECT count(*) FROM pg_publication_tables
     WHERE pubname='supabase_realtime' AND schemaname='public'
       AND tablename in (
        'messages','notifications','amora_group_dates','amora_communities',
        'amora_community_posts','amora_events','amora_music_shares'
       ))<>7 THEN
  RAISE EXCEPTION 'Realtime publication must contain each expected table exactly once';
 END IF;
END
$idempotency$;
