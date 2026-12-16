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
     OR NOT has_function_privilege('service_role','public.amora_begin_account_deletion(uuid,uuid)','EXECUTE')
     OR NOT has_function_privilege('service_role','public.amora_cancel_account_deletion(uuid,uuid)','EXECUTE') THEN
    RAISE EXCEPTION 'Only service_role may begin or cancel account deletion';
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

-- A failed deletion can safely cancel the lock and restore uploads.
SET ROLE service_role;
SELECT set_config('request.jwt.claim.role','service_role',false);
SELECT public.amora_cancel_account_deletion('30000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001');
RESET ROLE;
RESET request.jwt.claim.role;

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
