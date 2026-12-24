\set ON_ERROR_STOP on

-- Seed one admin in this disposable fixture only.
INSERT INTO public.amora_admins(user_id)
VALUES ('00000000-0000-0000-0000-000000000005')
ON CONFLICT (user_id) DO NOTHING;

-- The helper foundation must not replace or weaken existing public settings objects.
DO $existing_settings_contract$
DECLARE v_view_options text[]; v_rpc_security_definer boolean; v_rpc_config text[];
BEGIN
  SELECT reloptions INTO v_view_options
  FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname='public' AND c.relname='amora_public_feature_flags';
  IF NOT (coalesce(v_view_options,'{}') @> ARRAY['security_invoker=true']) THEN
    RAISE EXCEPTION 'Existing public feature view must remain invoker-secure';
  END IF;
  SELECT prosecdef,proconfig INTO v_rpc_security_definer,v_rpc_config
  FROM pg_proc WHERE oid='public.get_amora_public_settings()'::regprocedure;
  IF v_rpc_security_definer IS DISTINCT FROM false
     OR NOT (coalesce(v_rpc_config,'{}') @> ARRAY['search_path=""']) THEN
    RAISE EXCEPTION 'Existing public settings RPC must remain SECURITY INVOKER with empty search_path';
  END IF;
  IF NOT has_table_privilege('anon','public.amora_public_feature_flags','SELECT')
     OR NOT has_function_privilege('anon','public.get_amora_public_settings()','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.get_amora_public_settings()','EXECUTE')
     OR NOT has_function_privilege('service_role','public.get_amora_public_settings()','EXECUTE') THEN
    RAISE EXCEPTION 'Existing public settings view/RPC grants were changed';
  END IF;
END
$existing_settings_contract$;

-- New security-definer helpers have a locked search_path and least-privilege ACLs.
DO $helper_security_contract$
DECLARE item record;
BEGIN
  IF NOT EXISTS (
       SELECT 1 FROM pg_class
       WHERE oid='public.amora_admins'::regclass AND relrowsecurity=true
     )
     OR has_table_privilege('anon','public.amora_admins','SELECT')
     OR has_table_privilege('authenticated','public.amora_admins','SELECT')
     OR NOT has_table_privilege('service_role','public.amora_admins','SELECT') THEN
    RAISE EXCEPTION 'Admin registry RLS/grants are not least-privilege';
  END IF;
  FOR item IN
    SELECT p.proname,p.prosecdef,p.proconfig,p.oid::regprocedure AS signature
    FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname='public' AND p.proname IN ('is_amora_admin','is_amora_feature_enabled','is_amora_app_available')
  LOOP
    IF item.prosecdef IS DISTINCT FROM true
       OR NOT (coalesce(item.proconfig,'{}') @> ARRAY['search_path=""']) THEN
      RAISE EXCEPTION 'Helper % must be SECURITY DEFINER with empty search_path',item.signature;
    END IF;
  END LOOP;
  IF has_function_privilege('anon','public.is_amora_admin()','EXECUTE')
     OR has_function_privilege('anon','public.is_amora_feature_enabled(text)','EXECUTE')
     OR has_function_privilege('anon','public.is_amora_app_available()','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.is_amora_admin()','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.is_amora_feature_enabled(text)','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.is_amora_app_available()','EXECUTE')
     OR NOT has_function_privilege('service_role','public.is_amora_admin()','EXECUTE')
     OR NOT has_function_privilege('service_role','public.is_amora_feature_enabled(text)','EXECUTE')
     OR NOT has_function_privilege('service_role','public.is_amora_app_available()','EXECUTE') THEN
    RAISE EXCEPTION 'Admin/feature helper function ACLs are incorrect';
  END IF;
END
$helper_security_contract$;

-- Public settings view is invoker-safe and exposes only the allowlisted fields.
SET ROLE anon;
DO $anon$
DECLARE
  v_count integer;
  v_settings jsonb;
  v_denied boolean := false;
BEGIN
  SELECT count(*) INTO v_count FROM public.amora_public_feature_flags;
  IF v_count <> 8 THEN
    RAISE EXCEPTION 'Anonymous feature flag view should expose 8 rows, got %',v_count;
  END IF;

  SELECT public.get_amora_public_settings() INTO v_settings;
  IF (SELECT count(*) FROM jsonb_object_keys(v_settings)) <> 8 THEN
    RAISE EXCEPTION 'Public settings RPC should return exactly 8 flags';
  END IF;

  BEGIN
    PERFORM updated_by FROM public.amora_global_settings;
    RAISE EXCEPTION 'Anonymous role must not read updated_by';
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'Expected direct updated_by access to be denied';
  END IF;
END
$anon$;
RESET ROLE;

-- Feature helper allowlist, NULL handling and maintenance/admin bypass.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
DO $feature$
BEGIN
  IF public.is_amora_feature_enabled(NULL) IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'NULL feature key must fail closed';
  END IF;
  IF public.is_amora_feature_enabled('not_a_real_feature') IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'Unknown feature key must fail closed';
  END IF;
  IF public.is_amora_app_available() IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Application should be available when maintenance is disabled';
  END IF;
  IF public.is_amora_admin() IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'Ordinary member must not be an admin';
  END IF;
END
$feature$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

UPDATE public.amora_global_settings SET setting_value=true WHERE setting_key='maintenance_mode';
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
DO $maintenance$
BEGIN
  IF public.is_amora_app_available() IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'Maintenance mode must block an ordinary member';
  END IF;
END
$maintenance$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000005',false);
DO $admin$
BEGIN
  IF public.is_amora_admin() IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Seeded admin must be recognized';
  END IF;
  IF public.is_amora_app_available() IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Admin must retain app access during maintenance';
  END IF;
END
$admin$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
UPDATE public.amora_global_settings SET setting_value=false WHERE setting_key='maintenance_mode';

-- Verification state is server-controlled; members cannot set it directly.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
DO $verification$
DECLARE
  v_denied boolean := false;
BEGIN
  BEGIN
    UPDATE public.profiles SET is_verified=true
    WHERE id='00000000-0000-0000-0000-000000000001';
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'Member must not be able to set is_verified';
  END IF;
END
$verification$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000005',false);
UPDATE public.profiles SET is_verified=true
WHERE id='00000000-0000-0000-0000-000000000005';
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

DO $columns$
BEGIN
  IF EXISTS (SELECT 1 FROM public.profiles WHERE incognito_enabled IS DISTINCT FROM false) THEN
    RAISE EXCEPTION 'Incognito must default off for existing profiles';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='messages' AND column_name='read_at'
  ) THEN
    RAISE EXCEPTION 'messages.read_at column is missing';
  END IF;
  -- Priority Like schema and RPC are installed together in the dedicated quota suite, which runs after baseline profile/Discover assertions.
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='member_reports' AND column_name='reviewed_by'
  ) OR NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema='public' AND table_name='member_reports' AND column_name='review_note'
  ) THEN
    RAISE EXCEPTION 'Member report review metadata columns are missing';
  END IF;
END
$columns$;

-- Legacy Moment expiry is backfilled from created_at + 24 hours.
DO $expiry$
DECLARE
  v_expired timestamptz;
BEGIN
  SELECT expires_at INTO v_expired
  FROM public.moments
  WHERE id='50000000-0000-0000-0000-000000000001';
  IF v_expired IS DISTINCT FROM (
    SELECT created_at + interval '24 hours' FROM public.moments
    WHERE id='50000000-0000-0000-0000-000000000001'
  ) THEN
    RAISE EXCEPTION 'Legacy Moment expiry backfill is incorrect';
  END IF;
  IF v_expired >= now() THEN
    RAISE EXCEPTION 'The 48-hour-old Moment should be expired';
  END IF;
END
$expiry$;

-- Expired Moments, likes, comments and media are hidden from non-owners.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
DO $moment_visibility$
DECLARE
  v_moments integer;
  v_likes integer;
  v_comments integer;
  v_media integer;
BEGIN
  SELECT count(*) INTO v_moments FROM public.moments
  WHERE id IN ('50000000-0000-0000-0000-000000000001','50000000-0000-0000-0000-000000000002');
  SELECT count(*) INTO v_likes FROM public.moment_likes;
  SELECT count(*) INTO v_comments FROM public.moment_comments;
  SELECT count(*) INTO v_media FROM storage.objects WHERE bucket_id='moments';

  IF v_moments <> 1 OR v_likes <> 1 OR v_comments <> 1 OR v_media <> 1 THEN
    RAISE EXCEPTION 'Expiry boundary mismatch: moments %, likes %, comments %, media %',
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
$moment_visibility$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $owner_expired$
DECLARE
  v_count integer;
BEGIN
  SELECT count(*) INTO v_count FROM public.moments
  WHERE id='50000000-0000-0000-0000-000000000001';
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'Owner must not see their expired Moment';
  END IF;
END
$owner_expired$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Message metadata constraints.
INSERT INTO public.messages(conversation_id,sender_id,body)
VALUES ('60000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','Text');
INSERT INTO public.messages(conversation_id,sender_id,message_type,media_path,media_mime_type)
VALUES ('60000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','image','00000000-0000-0000-0000-000000000001/photo.jpg','image/jpeg');
INSERT INTO public.messages(conversation_id,sender_id,message_type)
VALUES ('60000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','sticker');
INSERT INTO public.messages(conversation_id,sender_id,message_type,media_path,media_mime_type,duration_seconds)
VALUES ('60000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','voice','voice/valid.webm','audio/webm',60);

DO $message_checks$
DECLARE
  v_failed boolean;
BEGIN
  v_failed := false;
  BEGIN
    INSERT INTO public.messages(conversation_id,sender_id,message_type,media_path)
    VALUES ('60000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','text','invalid/path');
  EXCEPTION WHEN check_violation THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Text message must not carry media_path'; END IF;

  v_failed := false;
  BEGIN
    INSERT INTO public.messages(conversation_id,sender_id,message_type)
    VALUES ('60000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','image');
  EXCEPTION WHEN check_violation THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Image message must require media_path'; END IF;

  v_failed := false;
  BEGIN
    INSERT INTO public.messages(conversation_id,sender_id,message_type,media_path,media_mime_type,duration_seconds)
    VALUES ('60000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','voice','voice/path','audio/webm',121);
  EXCEPTION WHEN check_violation THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Voice duration above 120 seconds must fail'; END IF;

  v_failed := false;
  BEGIN
    INSERT INTO public.messages(conversation_id,sender_id,message_type,media_path,media_mime_type,duration_seconds)
    VALUES ('60000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','image','image/path','image/jpeg',10);
  EXCEPTION WHEN check_violation THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Image message must not carry duration_seconds'; END IF;

  v_failed := false;
  BEGIN
    INSERT INTO public.messages(conversation_id,sender_id,message_type,media_path,media_mime_type)
    VALUES ('60000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','video','video/path','image/jpeg');
  EXCEPTION WHEN check_violation THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Video message must require a video MIME type'; END IF;

  v_failed := false;
  BEGIN
    INSERT INTO public.messages(conversation_id,sender_id,message_type,media_path,media_mime_type)
    VALUES ('60000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','text',null,'text/plain');
  EXCEPTION WHEN check_violation THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Text message must not carry a media MIME type'; END IF;
END
$message_checks$;

SELECT 'release foundation P00/P10 assertions passed' AS result;
