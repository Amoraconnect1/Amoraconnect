\set ON_ERROR_STOP on

DO $assert$
BEGIN
  IF (SELECT is_nullable FROM information_schema.columns
      WHERE table_schema='public' AND table_name='notifications' AND column_name='match_id') <> 'YES' THEN
    RAISE EXCEPTION 'notifications.match_id must be nullable after compatibility migration';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.notifications'::regclass
      AND conname='notifications_match_link_check'
  ) THEN
    RAISE EXCEPTION 'Match-linked notification constraint is missing';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.notifications'::regclass
      AND conname='notifications_one_match_notice'
  ) THEN
    RAISE EXCEPTION 'Existing match notification uniqueness must be preserved';
  END IF;
END
$assert$;

INSERT INTO public.notifications(user_id,match_id,type)
VALUES ('10000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001','new_match');

INSERT INTO public.notifications(user_id,match_id,type)
VALUES ('10000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001','new_message');

INSERT INTO public.notifications(user_id,match_id,type)
VALUES
('10000000-0000-0000-0000-000000000002',null,'moment_like'),
('10000000-0000-0000-0000-000000000002',null,'moment_comment'),
('10000000-0000-0000-0000-000000000002',null,'community_post'),
('10000000-0000-0000-0000-000000000002',null,'event_rsvp'),
('10000000-0000-0000-0000-000000000002',null,'event_cancelled'),
('10000000-0000-0000-0000-000000000002',null,'music_share');

-- The match unique constraint has ordinary NULL semantics. Event-specific
-- partial unique indexes are installed only after their target IDs exist.
INSERT INTO public.notifications(user_id,match_id,type)
VALUES ('10000000-0000-0000-0000-000000000002',null,'moment_like');

DO $invalid$
BEGIN
  BEGIN
    INSERT INTO public.notifications(user_id,match_id,type)
    VALUES ('10000000-0000-0000-0000-000000000003',null,'new_match');
    RAISE EXCEPTION 'Expected new_match with NULL match_id to fail';
  EXCEPTION WHEN check_violation THEN NULL;
  END;

  BEGIN
    INSERT INTO public.notifications(user_id,match_id,type)
    VALUES ('10000000-0000-0000-0000-000000000003',null,'new_message');
    RAISE EXCEPTION 'Expected new_message with NULL match_id to fail';
  EXCEPTION WHEN check_violation THEN NULL;
  END;

  BEGIN
    INSERT INTO public.notifications(user_id,match_id,type)
    VALUES ('10000000-0000-0000-0000-000000000003',null,'group_join');
    RAISE EXCEPTION 'Expected unknown notification type to fail';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
END
$invalid$;

DO $counts$
DECLARE
  v_count integer;
BEGIN
  SELECT count(*) INTO v_count FROM public.notifications;
  IF v_count <> 9 THEN
    RAISE EXCEPTION 'Expected 9 valid notification rows, got %',v_count;
  END IF;
END
$counts$;

SELECT 'notification compatibility assertions passed' AS result;
