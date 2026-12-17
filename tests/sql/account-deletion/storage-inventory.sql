-- Storage inventory assertions for the account deletion RPC.
\set ON_ERROR_STOP on

INSERT INTO auth.users (id) VALUES
  ('30000000-0000-0000-0000-000000000001'),
  ('30000000-0000-0000-0000-000000000002');

INSERT INTO storage.objects (bucket_id,name,owner_id,owner) VALUES
  -- Owner metadata is authoritative, even when path layout is not user-prefixed.
  ('avatars','legacy/avatar-owned-by-user-1.jpg','30000000-0000-0000-0000-000000000001',null),
  ('chat-media','conversation-x/legacy-message.jpg',null,'30000000-0000-0000-0000-000000000001'),
  -- Known path conventions cover service-created objects with no owner metadata.
  ('avatars','30000000-0000-0000-0000-000000000001/avatar.jpg',null,null),
  ('moments','30000000-0000-0000-0000-000000000001/moment.mp4',null,null),
  ('profile-media','30000000-0000-0000-0000-000000000001/gallery.jpg',null,null),
  ('verification-selfies','30000000-0000-0000-0000-000000000001/selfie.jpg',null,null),
  ('chat-media','conversation-y/30000000-0000-0000-0000-000000000001/message.jpg',null,null),
  -- Never use a path fallback when metadata identifies a different owner.
  ('avatars','30000000-0000-0000-0000-000000000001/not-user-1.jpg','30000000-0000-0000-0000-000000000002',null),
  ('moments','30000000-0000-0000-0000-000000000002/moment.mp4',null,null),
  ('chat-media','conversation-z/30000000-0000-0000-0000-000000000002/message.jpg',null,null),
  ('chat-media','30000000-0000-0000-0000-000000000001/conversation/message.jpg',null,null),
  ('unrelated-bucket','30000000-0000-0000-0000-000000000001/file.bin',null,null);

DO $assert$
DECLARE
  v_count integer;
  v_names text[];
BEGIN
  IF has_function_privilege('anon','public.amora_list_owned_storage_objects(uuid)','EXECUTE')
     OR has_function_privilege('authenticated','public.amora_list_owned_storage_objects(uuid)','EXECUTE') THEN
    RAISE EXCEPTION 'Storage inventory RPC must not be executable by public or authenticated roles';
  END IF;
  IF NOT has_function_privilege('service_role','public.amora_list_owned_storage_objects(uuid)','EXECUTE') THEN
    RAISE EXCEPTION 'service_role must be able to call the storage inventory RPC';
  END IF;
END
$assert$;

SET ROLE service_role;
SELECT set_config('request.jwt.claim.role','service_role',false);
DO $service$
DECLARE
  v_names text[];
BEGIN
  SELECT array_agg(bucket_id || ':' || name ORDER BY bucket_id,name)
    INTO v_names
  FROM public.amora_list_owned_storage_objects('30000000-0000-0000-0000-000000000001');

  IF cardinality(v_names) <> 7 THEN
    RAISE EXCEPTION 'Expected 7 owned objects, got %: %', cardinality(v_names), v_names;
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.amora_list_owned_storage_objects('30000000-0000-0000-0000-000000000001')
    WHERE name like '%30000000000000000000000000000002%'
       OR name='30000000-0000-0000-0000-000000000001/not-user-1.jpg'
  ) THEN
    RAISE EXCEPTION 'Storage inventory included another user’s object';
  END IF;
END
$service$;
RESET ROLE;
RESET request.jwt.claim.role;


-- Uploads are allowed before deletion starts.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','30000000-0000-0000-0000-000000000001',false);
INSERT INTO storage.objects (bucket_id,name) VALUES
  ('avatars','30000000-0000-0000-0000-000000000001/pre-lock-avatar.jpg');
INSERT INTO public.moments (user_id,moderation_status)
VALUES (auth.uid(),'pending');
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- The service role obtains a single-flight deletion lock. A concurrent attempt is rejected.
SET ROLE service_role;
SELECT set_config('request.jwt.claim.role','service_role',false);
DO $lock$
DECLARE
  v_started boolean;
BEGIN
  SELECT public.amora_begin_account_deletion('30000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001') INTO v_started;
  IF v_started IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'First account deletion lock should be acquired';
  END IF;

  SELECT public.amora_begin_account_deletion('30000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000002') INTO v_started;
  IF v_started IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'Concurrent account deletion attempt should be rejected';
  END IF;
END
$lock$;
RESET ROLE;
RESET request.jwt.claim.role;

DO $lock_privileges$
BEGIN
  IF has_table_privilege('authenticated','public.account_deletion_locks','SELECT')
     OR has_table_privilege('anon','public.account_deletion_locks','SELECT') THEN
    RAISE EXCEPTION 'Members and anonymous callers must not read deletion lock records';
  END IF;
  IF has_function_privilege('authenticated','public.amora_begin_account_deletion(uuid,uuid)','EXECUTE')
     OR has_function_privilege('authenticated','public.amora_cancel_account_deletion(uuid,uuid)','EXECUTE')
     OR has_function_privilege('authenticated','public.amora_renew_account_deletion(uuid,uuid)','EXECUTE')
     OR NOT has_function_privilege('service_role','public.amora_begin_account_deletion(uuid,uuid)','EXECUTE')
     OR NOT has_function_privilege('service_role','public.amora_cancel_account_deletion(uuid,uuid)','EXECUTE')
     OR NOT has_function_privilege('service_role','public.amora_renew_account_deletion(uuid,uuid)','EXECUTE') THEN
    RAISE EXCEPTION 'Only service_role may begin, renew or cancel account deletion';
  END IF;
  IF NOT has_function_privilege('authenticated','public.amora_member_media_upload_allowed()','EXECUTE')
     OR has_function_privilege('anon','public.amora_member_media_upload_allowed()','EXECUTE') THEN
    RAISE EXCEPTION 'Upload gate must be callable by authenticated members only';
  END IF;
END
$lock_privileges$;

-- While locked, the authenticated member cannot upload an avatar or create a Moment.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','30000000-0000-0000-0000-000000000001',false);
DO $blocked$
BEGIN
  IF public.amora_member_media_upload_allowed() IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'Upload gate should deny a member while deletion is locked';
  END IF;

  BEGIN
    INSERT INTO storage.objects (bucket_id,name)
    VALUES ('avatars','30000000-0000-0000-0000-000000000001/blocked-avatar.jpg');
    RAISE EXCEPTION 'Expected avatar upload to be blocked during deletion';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  BEGIN
    INSERT INTO public.moments (user_id,moderation_status)
    VALUES (auth.uid(),'pending');
    RAISE EXCEPTION 'Expected Moment creation to be blocked during deletion';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END
$blocked$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Renewal extends a live lease; expired locks no longer block uploads.
SET ROLE service_role;
SELECT set_config('request.jwt.claim.role','service_role',false);
UPDATE public.account_deletion_locks
SET expires_at = now() + interval '1 minute'
WHERE user_id = '30000000-0000-0000-0000-000000000001'
  AND request_id = '40000000-0000-0000-0000-000000000001';
DO $renew$
DECLARE
  v_renewed boolean;
  v_expiry timestamptz;
BEGIN
  SELECT public.amora_renew_account_deletion('30000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001') INTO v_renewed;
  SELECT expires_at INTO v_expiry FROM public.account_deletion_locks
  WHERE user_id = '30000000-0000-0000-0000-000000000001';
  IF v_renewed IS DISTINCT FROM true OR v_expiry <= now() + interval '29 minutes' THEN
    RAISE EXCEPTION 'Renewal should extend a live deletion lease by 30 minutes';
  END IF;
END
$renew$;
UPDATE public.account_deletion_locks
SET expires_at = now() - interval '1 second'
WHERE user_id = '30000000-0000-0000-0000-000000000001'
  AND request_id = '40000000-0000-0000-0000-000000000001';
RESET ROLE;
RESET request.jwt.claim.role;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','30000000-0000-0000-0000-000000000001',false);
DO $expired$
BEGIN
  IF public.amora_member_media_upload_allowed() IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Expired deletion lease must not block uploads indefinitely';
  END IF;
END
$expired$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- A new deletion request can replace an expired lease, renew it, and cancel only
-- its own request ID. The old request ID must not cancel the new lock.
SET ROLE service_role;
SELECT set_config('request.jwt.claim.role','service_role',false);
DO $replacement_lock$
DECLARE
  v_started boolean;
  v_renewed boolean;
BEGIN
  SELECT public.amora_begin_account_deletion('30000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000003') INTO v_started;
  IF v_started IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'New request should replace an expired deletion lease';
  END IF;
  SELECT public.amora_renew_account_deletion('30000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000003') INTO v_renewed;
  IF v_renewed IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'New deletion lease should renew';
  END IF;
END
$replacement_lock$;
SELECT public.amora_cancel_account_deletion('30000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001');
DO $active$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.account_deletion_locks
    WHERE user_id='30000000-0000-0000-0000-000000000001'
      AND request_id='40000000-0000-0000-0000-000000000003'
  ) THEN
    RAISE EXCEPTION 'Old request cancellation must not remove the newer lock';
  END IF;
END
$active$;
SELECT public.amora_cancel_account_deletion('30000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000003');
RESET ROLE;
RESET request.jwt.claim.role;

-- A failed deletion can safely cancel the lock and restore uploads.


SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','30000000-0000-0000-0000-000000000001',false);
DO $unlocked$
BEGIN
  IF public.amora_member_media_upload_allowed() IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Upload gate should allow the member after cancellation';
  END IF;

  INSERT INTO storage.objects (bucket_id,name)
  VALUES ('avatars','30000000-0000-0000-0000-000000000001/after-cancel-avatar.jpg');
END
$unlocked$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

SELECT 'storage inventory and deletion-lock assertions passed' AS result;
