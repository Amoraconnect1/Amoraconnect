\set ON_ERROR_STOP on

-- Owner A creates private profile details and a gallery entry.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
INSERT INTO public.member_profile_public_details(user_id,favorite_music,voice_intro_path)
VALUES ('00000000-0000-0000-0000-000000000001','Afrobeats','00000000-0000-0000-0000-000000000001/voice/intro.webm');
INSERT INTO public.member_profile_gallery(user_id,storage_path,public_url,caption,position)
VALUES ('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001/gallery/photo-12.jpg','https://example.invalid/photo-12.jpg','Photo 12',11);
DO $owner_a$
BEGIN
  IF (SELECT count(*) FROM public.member_profile_public_details) <> 1
     OR (SELECT count(*) FROM public.member_profile_gallery) <> 1 THEN
    RAISE EXCEPTION 'Owner A cannot read their own profile media metadata';
  END IF;
END
$owner_a$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Member B must not see A's private profile media or alter A's rows.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $member_b$
DECLARE v_details integer; v_gallery integer; v_rows integer;
BEGIN
  SELECT count(*) INTO v_details FROM public.member_profile_public_details;
  SELECT count(*) INTO v_gallery FROM public.member_profile_gallery;
  IF v_details <> 0 OR v_gallery <> 0 THEN
    RAISE EXCEPTION 'Member B can see private profile media metadata';
  END IF;
  UPDATE public.member_profile_public_details SET favorite_music='Changed';
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  IF v_rows <> 0 THEN RAISE EXCEPTION 'Member B changed Member A profile details'; END IF;
  DELETE FROM public.member_profile_gallery;
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  IF v_rows <> 0 THEN RAISE EXCEPTION 'Member B deleted Member A gallery media'; END IF;
END
$member_b$;
DO $cross_insert$
BEGIN
  BEGIN
    INSERT INTO public.member_profile_gallery(user_id,storage_path,public_url,position)
    VALUES ('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001/gallery/intruder.jpg','https://example.invalid/intruder.jpg',0);
    RAISE EXCEPTION 'Cross-user gallery insert was allowed';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    INSERT INTO public.member_profile_public_details(user_id,favorite_music)
    VALUES ('00000000-0000-0000-0000-000000000001','Intruder');
    RAISE EXCEPTION 'Cross-user profile details insert was allowed';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END
$cross_insert$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Gallery positions must be unique per member.
DO $unique_position$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE schemaname='public' AND indexname='member_profile_gallery_user_position_uidx'
  ) THEN
    RAISE EXCEPTION 'Unique gallery position index missing';
  END IF;
END
$unique_position$;

-- The database enforces a hard 12-photo cap even if a client bypasses its UI.
INSERT INTO public.member_profile_gallery(user_id,storage_path,public_url,position)
SELECT '00000000-0000-0000-0000-000000000001',
       '00000000-0000-0000-0000-000000000001/gallery/extra-'||g||'.jpg',
       'https://example.invalid/extra-'||g||'.jpg', (g-1)
FROM generate_series(1,11) AS g;
DO $gallery_limit$
BEGIN
  BEGIN
    INSERT INTO public.member_profile_gallery(user_id,storage_path,public_url,position)
    VALUES ('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001/gallery/photo-13.jpg','https://example.invalid/photo-13.jpg',0);
    RAISE EXCEPTION 'Gallery accepted a 13th photo';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
END
$gallery_limit$;

-- Position 11 (the twelfth slot) is valid; position 12 is rejected.
DO $position$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='member_profile_gallery_position_limit') THEN
    RAISE EXCEPTION 'Gallery position constraint missing';
  END IF;
  BEGIN
    INSERT INTO public.member_profile_gallery(user_id,storage_path,public_url,position)
    VALUES ('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001/gallery/photo-14.jpg','https://example.invalid/photo-14.jpg',12);
    RAISE EXCEPTION 'Gallery accepted position 12';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
END
$position$;

DO $bucket$
DECLARE v_public boolean; v_limit bigint; v_mimes text[];
BEGIN
  SELECT public,file_size_limit,allowed_mime_types
  INTO v_public,v_limit,v_mimes FROM storage.buckets WHERE id='profile-media';
  IF v_public IS DISTINCT FROM true OR v_limit <> 10485760
     OR NOT ('audio/webm'=ANY(v_mimes)) OR NOT ('image/jpeg'=ANY(v_mimes)) THEN
    RAISE EXCEPTION 'Profile media bucket configuration incorrect';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='storage' AND tablename='objects' AND policyname='Amora profile media upload own folder' AND cmd='INSERT')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='storage' AND tablename='objects' AND policyname='Amora profile media delete own folder' AND cmd='DELETE') THEN
    RAISE EXCEPTION 'Profile media Storage owner policies missing';
  END IF;
END
$bucket$;

SELECT 'Profile media owner isolation, 12-photo bound and bucket assertions passed' AS result;
