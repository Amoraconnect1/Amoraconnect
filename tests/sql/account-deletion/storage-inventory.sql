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

SELECT 'storage inventory assertions passed' AS result;
