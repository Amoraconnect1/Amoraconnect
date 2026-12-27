\set ON_ERROR_STOP on

-- User A sends a media message and uploads into their own conversation folder.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
INSERT INTO public.messages(id,conversation_id,sender_id,body,message_type,media_path,media_mime_type)
VALUES ('a0000000-0000-0000-0000-000000000001','90000000-0000-0000-0000-000000000001',
        '00000000-0000-0000-0000-000000000001','Photo','image',
        '90000000-0000-0000-0000-000000000001/00000000-0000-0000-0000-000000000001/photo.jpg','image/jpeg');
INSERT INTO storage.objects(bucket_id,name,owner_id,owner)
VALUES ('chat-media','90000000-0000-0000-0000-000000000001/00000000-0000-0000-0000-000000000001/photo.jpg',
        '00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001');
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- User B can read, react and mark A's message as seen, but cannot delete A's upload.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $member_b$
DECLARE v_rows integer;
BEGIN
  IF (SELECT count(*) FROM public.messages WHERE id='a0000000-0000-0000-0000-000000000001') <> 1 THEN
    RAISE EXCEPTION 'Matched member cannot read conversation message';
  END IF;
  INSERT INTO public.message_reactions(message_id,user_id,emoji)
  VALUES ('a0000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002','❤️');
  IF (SELECT count(*) FROM storage.objects WHERE bucket_id='chat-media') <> 1 THEN
    RAISE EXCEPTION 'Matched member cannot access private chat media';
  END IF;
  DELETE FROM storage.objects WHERE bucket_id='chat-media';
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  IF v_rows <> 0 THEN RAISE EXCEPTION 'Other member deleted sender upload'; END IF;
END
$member_b$;
SELECT public.mark_amora_conversation_read('90000000-0000-0000-0000-000000000001');
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- The sender sees the read receipt, and a non-participant sees nothing.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
DO $sender$
BEGIN
  IF (SELECT read_at IS NULL FROM public.messages WHERE id='a0000000-0000-0000-0000-000000000001') THEN
    RAISE EXCEPTION 'Read receipt was not recorded';
  END IF;
END
$sender$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000003',false);
DO $outsider$
DECLARE v_rows integer;
BEGIN
  IF (SELECT count(*) FROM public.messages) <> 0
     OR (SELECT count(*) FROM public.message_reactions) <> 0
     OR (SELECT count(*) FROM storage.objects WHERE bucket_id='chat-media') <> 0 THEN
    RAISE EXCEPTION 'Non-participant accessed chat content';
  END IF;
  BEGIN
    INSERT INTO public.message_reactions(message_id,user_id,emoji)
    VALUES ('a0000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000003','😂');
    RAISE EXCEPTION 'Non-participant created a reaction';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  PERFORM public.mark_amora_conversation_read('90000000-0000-0000-0000-000000000001');
  RAISE EXCEPTION 'Non-participant marked conversation as read';
EXCEPTION WHEN insufficient_privilege THEN NULL;
END
$outsider$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Blocking either member revokes further access to messages, reactions and media.
INSERT INTO public.user_blocks(blocker_id,blocked_user_id)
VALUES ('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002');
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $blocked$
BEGIN
  IF (SELECT count(*) FROM public.messages) <> 0
     OR (SELECT count(*) FROM public.message_reactions) <> 0
     OR (SELECT count(*) FROM storage.objects WHERE bucket_id='chat-media') <> 0 THEN
    RAISE EXCEPTION 'Blocked member retained chat access';
  END IF;
  BEGIN
    PERFORM public.mark_amora_conversation_read('90000000-0000-0000-0000-000000000001');
    RAISE EXCEPTION 'Blocked member marked conversation as read';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END
$blocked$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

SELECT 'Chat media, reaction, read receipt, participant and block assertions passed' AS result;
