\set ON_ERROR_STOP on

-- Disposable identities only. The seeded admin is never a production identity.
INSERT INTO public.amora_admins(user_id)
VALUES ('00000000-0000-0000-0000-000000000005')
ON CONFLICT (user_id) DO NOTHING;

-- Mutual likes let the fixture exercise the real match INSERT policy.
INSERT INTO public.profile_likes(from_user_id,to_user_id) VALUES
('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002'),
('00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000001'),
('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000003'),
('00000000-0000-0000-0000-000000000003','00000000-0000-0000-0000-000000000001'),
('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000006'),
('00000000-0000-0000-0000-000000000006','00000000-0000-0000-0000-000000000001'),
('00000000-0000-0000-0000-000000000005','00000000-0000-0000-0000-000000000006'),
('00000000-0000-0000-0000-000000000006','00000000-0000-0000-0000-000000000005');

-- An existing match without a conversation is used to test conversation creation.
INSERT INTO public.matches(id,user_a,user_b)
VALUES ('72000000-0000-0000-0000-000000000003','00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000006');

-- Ordinary direct writes work while the platform and feature switches are on.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);

INSERT INTO public.matches(id,user_a,user_b)
VALUES ('72000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002');
INSERT INTO public.conversations(id,match_id)
VALUES ('73000000-0000-0000-0000-000000000001','72000000-0000-0000-0000-000000000001');

INSERT INTO public.messages(conversation_id,sender_id,body)
VALUES ('71000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','Gate-open message');

INSERT INTO public.profile_passes(from_user_id,to_user_id)
VALUES ('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000006');

INSERT INTO public.moments(user_id,moderation_status,media_path)
VALUES ('00000000-0000-0000-0000-000000000001','pending','00000000-0000-0000-0000-000000000001/gate-open.jpg');

INSERT INTO public.moment_comments(moment_id,user_id,body,moderation_status)
VALUES ('50000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000001','Gate-open comment','pending');

INSERT INTO storage.objects(bucket_id,name,owner_id,owner)
VALUES ('moments','00000000-0000-0000-0000-000000000001/gate-open.jpg','00000000-0000-0000-0000-000000000001',null);

RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Maintenance blocks ordinary messages, passes, Moments activity and media uploads.
UPDATE public.amora_global_settings SET setting_value=true WHERE setting_key='maintenance_mode';
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);

DO $maintenance_gates$
DECLARE v_failed boolean;
BEGIN
  v_failed := false;
  BEGIN
    INSERT INTO public.messages(conversation_id,sender_id,body)
    VALUES ('71000000-0000-0000-0000-000000000001',auth.uid(),'Blocked during maintenance');
  EXCEPTION WHEN insufficient_privilege THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Maintenance must block new messages'; END IF;

  v_failed := false;
  BEGIN
    INSERT INTO public.matches(id,user_a,user_b)
    VALUES ('72000000-0000-0000-0000-000000000002',auth.uid(),'00000000-0000-0000-0000-000000000003');
  EXCEPTION WHEN insufficient_privilege THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Maintenance must block direct match creation'; END IF;

  v_failed := false;
  BEGIN
    INSERT INTO public.conversations(id,match_id)
    VALUES ('73000000-0000-0000-0000-000000000002','72000000-0000-0000-0000-000000000003');
  EXCEPTION WHEN insufficient_privilege THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Maintenance must block new conversation creation'; END IF;

  v_failed := false;
  BEGIN
    INSERT INTO public.profile_passes(from_user_id,to_user_id)
    VALUES (auth.uid(),'00000000-0000-0000-0000-000000000003');
  EXCEPTION WHEN insufficient_privilege THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Maintenance must block new Discover passes'; END IF;

  v_failed := false;
  BEGIN
    INSERT INTO public.moments(user_id,moderation_status,media_path)
    VALUES (auth.uid(),'pending',auth.uid()::text||'/maintenance-blocked.jpg');
  EXCEPTION WHEN insufficient_privilege THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Maintenance must block new Moments'; END IF;

  v_failed := false;
  BEGIN
    INSERT INTO public.moment_comments(moment_id,user_id,body,moderation_status)
    VALUES ('50000000-0000-0000-0000-000000000002',auth.uid(),'Blocked','pending');
  EXCEPTION WHEN insufficient_privilege THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Maintenance must block new Moment comments'; END IF;

  v_failed := false;
  BEGIN
    INSERT INTO public.moment_likes(moment_id,user_id)
    VALUES ('50000000-0000-0000-0000-000000000002',auth.uid());
  EXCEPTION WHEN insufficient_privilege THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Maintenance must block new Moment likes'; END IF;

  v_failed := false;
  BEGIN
    INSERT INTO storage.objects(bucket_id,name,owner_id,owner)
    VALUES ('moments',auth.uid()::text||'/maintenance-blocked.jpg',auth.uid()::text,null);
  EXCEPTION WHEN insufficient_privilege THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Maintenance must block Moment media uploads'; END IF;

  -- Avatar uploads are not part of the gated Moments/chat media paths.
  INSERT INTO storage.objects(bucket_id,name,owner_id,owner)
  VALUES ('avatars',auth.uid()::text||'/maintenance-avatar.jpg',auth.uid()::text,null);
END
$maintenance_gates$;

RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- The verified admin bypass remains available during maintenance.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000005',false);
INSERT INTO public.matches(id,user_a,user_b)
VALUES ('72000000-0000-0000-0000-000000000004','00000000-0000-0000-0000-000000000005','00000000-0000-0000-0000-000000000006');
INSERT INTO public.conversations(id,match_id)
VALUES ('73000000-0000-0000-0000-000000000004','72000000-0000-0000-0000-000000000004');
INSERT INTO public.messages(conversation_id,sender_id,body)
VALUES ('71000000-0000-0000-0000-000000000003','00000000-0000-0000-0000-000000000005','Admin maintenance message');
INSERT INTO public.moments(user_id,moderation_status,media_path)
VALUES ('00000000-0000-0000-0000-000000000005','pending','00000000-0000-0000-0000-000000000005/admin-maintenance.jpg');
INSERT INTO storage.objects(bucket_id,name,owner_id,owner)
VALUES ('moments','00000000-0000-0000-0000-000000000005/admin-maintenance.jpg','00000000-0000-0000-0000-000000000005',null);
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

UPDATE public.amora_global_settings SET setting_value=false WHERE setting_key='maintenance_mode';

-- Turning off Moments blocks Moments writes and media but not messaging.
UPDATE public.amora_global_settings SET setting_value=false WHERE setting_key='moments_enabled';
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
DO $moments_off$
DECLARE v_failed boolean;
BEGIN
  v_failed := false;
  BEGIN
    INSERT INTO public.moments(user_id,moderation_status,media_path)
    VALUES (auth.uid(),'pending',auth.uid()::text||'/moments-off.jpg');
  EXCEPTION WHEN insufficient_privilege THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Moments feature-off must block new Moments'; END IF;

  v_failed := false;
  BEGIN
    INSERT INTO public.moment_comments(moment_id,user_id,body,moderation_status)
    VALUES ('50000000-0000-0000-0000-000000000002',auth.uid(),'Moments off','pending');
  EXCEPTION WHEN insufficient_privilege THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Moments feature-off must block comments'; END IF;

  v_failed := false;
  BEGIN
    INSERT INTO public.moment_likes(moment_id,user_id)
    VALUES ('50000000-0000-0000-0000-000000000002',auth.uid());
  EXCEPTION WHEN insufficient_privilege THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Moments feature-off must block likes'; END IF;

  v_failed := false;
  BEGIN
    INSERT INTO storage.objects(bucket_id,name,owner_id,owner)
    VALUES ('moments',auth.uid()::text||'/moments-off.jpg',auth.uid()::text,null);
  EXCEPTION WHEN insufficient_privilege THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Moments feature-off must block Moment media uploads'; END IF;

  INSERT INTO public.messages(conversation_id,sender_id,body)
  VALUES ('71000000-0000-0000-0000-000000000001',auth.uid(),'Messaging remains available');
END
$moments_off$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
UPDATE public.amora_global_settings SET setting_value=true WHERE setting_key='moments_enabled';

-- Turning off Discover blocks passes without blocking member safety actions.
UPDATE public.amora_global_settings SET setting_value=false WHERE setting_key='discover_enabled';
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
DO $discover_off$
DECLARE v_failed boolean := false;
BEGIN
  BEGIN
    INSERT INTO public.profile_passes(from_user_id,to_user_id)
    VALUES (auth.uid(),'00000000-0000-0000-0000-000000000003');
  EXCEPTION WHEN insufficient_privilege THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Discover feature-off must block new passes'; END IF;

  v_failed := false;
  BEGIN
    INSERT INTO public.matches(id,user_a,user_b)
    VALUES ('72000000-0000-0000-0000-000000000005',auth.uid(),'00000000-0000-0000-0000-000000000003');
  EXCEPTION WHEN insufficient_privilege THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Discover feature-off must block direct match creation'; END IF;

  -- Discover-off must not strand existing matches from starting a conversation.
  INSERT INTO public.conversations(id,match_id)
  VALUES ('73000000-0000-0000-0000-000000000003','72000000-0000-0000-0000-000000000003');
END
$discover_off$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
UPDATE public.amora_global_settings SET setting_value=true WHERE setting_key='discover_enabled';

SELECT 'direct-write feature and maintenance gate assertions passed' AS result;
