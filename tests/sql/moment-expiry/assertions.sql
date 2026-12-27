\set ON_ERROR_STOP on

-- Legacy Moment expiry must be exactly creation + 24 hours.
DO $backfill$
DECLARE v_expiry timestamptz;
BEGIN
  SELECT expires_at INTO v_expiry FROM public.moments
  WHERE id='50000000-0000-0000-0000-000000000001';
  IF v_expiry IS DISTINCT FROM (
    SELECT created_at + interval '24 hours' FROM public.moments
    WHERE id='50000000-0000-0000-0000-000000000001'
  ) THEN RAISE EXCEPTION 'Legacy expiry backfill mismatch'; END IF;
  IF v_expiry >= now() THEN RAISE EXCEPTION '48-hour-old Moment should be expired'; END IF;
  IF (SELECT expires_at FROM public.moments WHERE id='50000000-0000-0000-0000-000000000002') <= now()
  THEN RAISE EXCEPTION 'One-hour-old Moment should remain active'; END IF;
END
$backfill$;

-- Member other than owner sees only the active approved Moment.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
DO $member$
DECLARE v_moments integer; v_likes integer; v_comments integer; v_media integer;
BEGIN
  SELECT count(*) INTO v_moments FROM public.moments
  WHERE id IN ('50000000-0000-0000-0000-000000000001','50000000-0000-0000-0000-000000000002');
  SELECT count(*) INTO v_likes FROM public.moment_likes;
  SELECT count(*) INTO v_comments FROM public.moment_comments;
  SELECT count(*) INTO v_media FROM storage.objects WHERE bucket_id='moments';
  IF v_moments <> 1 OR v_likes <> 1 OR v_comments <> 1 OR v_media <> 1 THEN
    RAISE EXCEPTION 'Expiry visibility mismatch: moments %, likes %, comments %, media %',
      v_moments,v_likes,v_comments,v_media;
  END IF;

  BEGIN
    INSERT INTO public.moment_likes(moment_id,user_id)
    VALUES ('50000000-0000-0000-0000-000000000001',auth.uid());
    RAISE EXCEPTION 'Like on expired Moment should be denied';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  BEGIN
    INSERT INTO public.moment_comments(moment_id,user_id,body,moderation_status)
    VALUES ('50000000-0000-0000-0000-000000000001',auth.uid(),'Expired','pending');
    RAISE EXCEPTION 'Comment on expired Moment should be denied';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;

  INSERT INTO public.moment_comments(moment_id,user_id,body,moderation_status)
  VALUES ('50000000-0000-0000-0000-000000000002',auth.uid(),'Active','pending');
END
$member$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- The owner must not regain access to their expired Moment/media.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $owner$
DECLARE v_moments integer; v_media integer;
BEGIN
  SELECT count(*) INTO v_moments FROM public.moments
  WHERE id='50000000-0000-0000-0000-000000000001';
  SELECT count(*) INTO v_media FROM storage.objects
  WHERE bucket_id='moments' AND name='00000000-0000-0000-0000-000000000002/expired.jpg';
  IF v_moments <> 0 OR v_media <> 0 THEN
    RAISE EXCEPTION 'Owner can still read expired Moment/media';
  END IF;
END
$owner$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- The owner retains delete permission for an expired Moment.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DELETE FROM public.moments WHERE id='50000000-0000-0000-0000-000000000001';
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

SELECT 'Moment expiry assertions passed' AS result;
