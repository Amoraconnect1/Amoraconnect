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

INSERT INTO public.amora_profile_boosts(user_id,starts_at,ends_at,created_at)
VALUES ('00000000-0000-0000-0000-000000000004',now()-interval '5 minutes',now()+interval '25 minutes',now()-interval '5 minutes');

UPDATE public.moments
SET media_path='00000000-0000-0000-0000-000000000002/approved-moment.jpg'
WHERE id='50000000-0000-0000-0000-000000000002';
INSERT INTO storage.objects(bucket_id,name,owner_id,owner)
VALUES ('moments','00000000-0000-0000-0000-000000000002/approved-moment.jpg','00000000-0000-0000-0000-000000000002',null);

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
INSERT INTO public.moments(id,user_id,media_path,moderation_status,expires_at)
VALUES ('50000000-0000-0000-0000-000000000003','00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001/approved-own.jpg','approved',now()+interval '24 hours');
INSERT INTO storage.objects(bucket_id,name,owner_id,owner)
VALUES ('moments','00000000-0000-0000-0000-000000000001/approved-own.jpg','00000000-0000-0000-0000-000000000001',null);
INSERT INTO public.moment_comments(moment_id,user_id,body,moderation_status)
VALUES ('50000000-0000-0000-0000-000000000003','00000000-0000-0000-0000-000000000001','Own approved Moment comment','pending');

-- SECURITY DEFINER like/boost RPCs must enforce incognito and Discover privacy.
-- Temporarily disable shared contexts so the incognito test is isolated.
UPDATE public.amora_global_settings SET setting_value=false
WHERE setting_key IN ('communities_enabled','group_dates_enabled','events_enabled');
UPDATE public.profiles SET incognito_enabled=true WHERE id IN ('00000000-0000-0000-0000-000000000004','00000000-0000-0000-0000-000000000005');
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
DO $incognito_guards$
DECLARE
  v_failed boolean := false;
  v_count integer;
BEGIN
  BEGIN
    PERFORM public.send_amora_like('00000000-0000-0000-0000-000000000004');
  EXCEPTION WHEN raise_exception THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Normal Like RPC must not expose or like an incognito profile'; END IF;

  SELECT count(*) INTO v_count FROM public.get_amora_boosted_profile_ids();
  IF v_count <> 0 THEN RAISE EXCEPTION 'Boosted profile RPC must hide incognito profiles'; END IF;

  SELECT count(*) INTO v_count FROM public.profiles WHERE id='00000000-0000-0000-0000-000000000004';
  IF v_count <> 0 THEN RAISE EXCEPTION 'Direct profile reads must hide incognito profiles'; END IF;

  SELECT count(*) INTO v_count FROM public.profiles WHERE id='00000000-0000-0000-0000-000000000005';
  IF v_count <> 0 THEN RAISE EXCEPTION 'Direct profile reads must hide unrelated incognito admin profiles'; END IF;

  v_failed := false;
  BEGIN
    PERFORM public.send_amora_super_like('00000000-0000-0000-0000-000000000005');
  EXCEPTION WHEN raise_exception THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Super Like RPC must not expose or like an incognito profile'; END IF;
END
$incognito_guards$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
UPDATE public.profiles SET incognito_enabled=false WHERE id IN ('00000000-0000-0000-0000-000000000004','00000000-0000-0000-0000-000000000005');
UPDATE public.amora_global_settings SET setting_value=true
WHERE setting_key IN ('communities_enabled','group_dates_enabled','events_enabled');

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
DO $normal_like_rpc$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count FROM public.get_amora_boosted_profile_ids();
  IF v_count <> 1 THEN RAISE EXCEPTION 'Visible boosted Premium profile should appear in Discover'; END IF;
  IF public.send_amora_like('00000000-0000-0000-0000-000000000004') IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Normal Like RPC should work when Discover is enabled';
  END IF;
  IF public.send_amora_super_like('00000000-0000-0000-0000-000000000005') IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Super Like RPC should work when Discover is enabled';
  END IF;
  SELECT count(*) INTO v_count FROM public.get_amora_boosted_profile_ids();
  IF v_count <> 0 THEN RAISE EXCEPTION 'Already-liked boosted profile must not remain in Discover boost results'; END IF;
  SELECT count(*) INTO v_count FROM public.profiles WHERE id='00000000-0000-0000-0000-000000000004';
  IF v_count <> 1 THEN RAISE EXCEPTION 'Visible public profile should be readable while Discover is enabled'; END IF;
END
$normal_like_rpc$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Maintenance blocks ordinary direct writes and privileged Discover RPCs.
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
    PERFORM public.send_amora_like('00000000-0000-0000-0000-000000000002');
  EXCEPTION WHEN raise_exception THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Maintenance must block SECURITY DEFINER Like RPC'; END IF;

  v_failed := false;
  BEGIN
    PERFORM public.send_amora_super_like('00000000-0000-0000-0000-000000000003');
  EXCEPTION WHEN raise_exception THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Maintenance must block SECURITY DEFINER Super Like RPC'; END IF;

  v_failed := false;
  BEGIN
    PERFORM public.undo_last_amora_pass();
  EXCEPTION WHEN raise_exception THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Maintenance must block SECURITY DEFINER Undo Pass RPC'; END IF;

  IF (SELECT count(*) FROM public.get_amora_boosted_profile_ids()) <> 0 THEN
    RAISE EXCEPTION 'Maintenance must hide boosted profiles from Discover';
  END IF;

  IF (SELECT count(*) FROM public.profiles WHERE id='00000000-0000-0000-0000-000000000002') <> 0 THEN
    RAISE EXCEPTION 'Maintenance must hide other member profiles, including existing matches';
  END IF;
  IF (SELECT count(*) FROM public.profiles WHERE id=auth.uid()) <> 1 THEN
    RAISE EXCEPTION 'Maintenance must preserve access to the member own profile';
  END IF;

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

-- Premium boost activation is also blocked while maintenance is active.
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000004',false);
DO $boost_maintenance$
DECLARE v_failed boolean := false;
BEGIN
  BEGIN
    PERFORM public.activate_amora_profile_boost();
  EXCEPTION WHEN raise_exception THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Maintenance must block Profile Boost activation'; END IF;
END
$boost_maintenance$;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);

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
DO $admin_like_bypass$
BEGIN
  IF public.send_amora_like('00000000-0000-0000-0000-000000000003') IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Admin should retain the Discover Like RPC during maintenance';
  END IF;
END
$admin_like_bypass$;
INSERT INTO public.moments(user_id,moderation_status,media_path)
VALUES ('00000000-0000-0000-0000-000000000005','pending','00000000-0000-0000-0000-000000000005/admin-maintenance.jpg');
INSERT INTO storage.objects(bucket_id,name,owner_id,owner)
VALUES ('moments','00000000-0000-0000-0000-000000000005/admin-maintenance.jpg','00000000-0000-0000-0000-000000000005',null);
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

UPDATE public.amora_global_settings SET setting_value=false WHERE setting_key='maintenance_mode';

-- Turning off Moments blocks Moments writes and media but not messaging.
UPDATE public.amora_global_settings SET setting_value=false WHERE setting_key IN ('moments_enabled','music_enabled');
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
DO $moments_off$
DECLARE
  v_failed boolean;
  v_count integer;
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

  SELECT count(*) INTO v_count FROM public.moments WHERE user_id='00000000-0000-0000-0000-000000000002';
  IF v_count <> 0 THEN RAISE EXCEPTION 'Moments-off must hide other members approved Moments'; END IF;
  SELECT count(*) INTO v_count FROM public.moments WHERE id='50000000-0000-0000-0000-000000000003';
  IF v_count <> 1 THEN RAISE EXCEPTION 'Members should retain access to their own approved Moments while Moments is off'; END IF;

  SELECT count(*) INTO v_count FROM public.moment_comments WHERE user_id='00000000-0000-0000-0000-000000000002';
  IF v_count <> 0 THEN RAISE EXCEPTION 'Moments-off must hide other members comments'; END IF;
  SELECT count(*) INTO v_count FROM public.moment_comments
  WHERE user_id=auth.uid() AND moment_id='50000000-0000-0000-0000-000000000003';
  IF v_count <> 1 THEN RAISE EXCEPTION 'Members should retain access to their own comments on approved Moments while Moments is off'; END IF;

  SELECT count(*) INTO v_count FROM public.moment_likes WHERE user_id='00000000-0000-0000-0000-000000000002';
  IF v_count <> 0 THEN RAISE EXCEPTION 'Moments-off must hide other members likes'; END IF;

  SELECT count(*) INTO v_count FROM public.amora_music_shares WHERE user_id='00000000-0000-0000-0000-000000000002';
  IF v_count <> 0 THEN RAISE EXCEPTION 'Music-off must hide other members music shares'; END IF;
  SELECT count(*) INTO v_count FROM public.amora_music_shares WHERE user_id=auth.uid();
  IF v_count <> 1 THEN RAISE EXCEPTION 'Members should retain access to their own music shares while Music is off'; END IF;

  SELECT count(*) INTO v_count FROM storage.objects
  WHERE bucket_id='moments' AND name like '00000000-0000-0000-0000-000000000002/%';
  IF v_count <> 0 THEN RAISE EXCEPTION 'Moments-off must hide other members Moment media'; END IF;
  SELECT count(*) INTO v_count FROM storage.objects
  WHERE bucket_id='moments' AND name like auth.uid()::text||'/%';
  IF v_count <> 2 THEN RAISE EXCEPTION 'Members should retain access to their own Moment media while Moments is off'; END IF;

  INSERT INTO public.messages(conversation_id,sender_id,body)
  VALUES ('71000000-0000-0000-0000-000000000001',auth.uid(),'Messaging remains available');
END
$moments_off$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
UPDATE public.amora_global_settings SET setting_value=true WHERE setting_key IN ('moments_enabled','music_enabled');

-- Turning off Discover blocks public discovery reads, while preserving existing matches
-- and active Speed Date sessions.
INSERT INTO public.amora_speed_date_sessions(id,participant_a,participant_b,status,starts_at,ends_at)
VALUES ('74000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000004','active',now()-interval '1 minute',now()+interval '10 minutes');
UPDATE public.amora_global_settings SET setting_value=false WHERE setting_key='discover_enabled';
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
DO $discover_off$
DECLARE
  v_failed boolean := false;
  v_count integer;
BEGIN
  BEGIN
    INSERT INTO public.profile_passes(from_user_id,to_user_id)
    VALUES (auth.uid(),'00000000-0000-0000-0000-000000000003');
  EXCEPTION WHEN insufficient_privilege THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Discover feature-off must block new passes'; END IF;

  v_failed := false;
  BEGIN
    PERFORM public.send_amora_like('00000000-0000-0000-0000-000000000004');
  EXCEPTION WHEN raise_exception THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Discover feature-off must block SECURITY DEFINER Like RPC'; END IF;

  v_failed := false;
  BEGIN
    PERFORM public.send_amora_super_like('00000000-0000-0000-0000-000000000005');
  EXCEPTION WHEN raise_exception THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Discover feature-off must block SECURITY DEFINER Super Like RPC'; END IF;

  v_failed := false;
  BEGIN
    PERFORM public.undo_last_amora_pass();
  EXCEPTION WHEN raise_exception THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Discover feature-off must block SECURITY DEFINER Undo Pass RPC'; END IF;

  IF (SELECT count(*) FROM public.get_amora_boosted_profile_ids()) <> 0 THEN
    RAISE EXCEPTION 'Discover feature-off must hide boosted profiles';
  END IF;

  v_failed := false;
  BEGIN
    INSERT INTO public.matches(id,user_a,user_b)
    VALUES ('72000000-0000-0000-0000-000000000005',auth.uid(),'00000000-0000-0000-0000-000000000003');
  EXCEPTION WHEN insufficient_privilege THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Discover feature-off must block direct match creation'; END IF;

  SELECT count(*) INTO v_count FROM public.profiles WHERE id='00000000-0000-0000-0000-000000000005';
  IF v_count <> 0 THEN RAISE EXCEPTION 'Discover-off must hide unrelated public profiles'; END IF;

  SELECT count(*) INTO v_count FROM public.profiles WHERE id='00000000-0000-0000-0000-000000000002';
  IF v_count <> 1 THEN RAISE EXCEPTION 'Existing matches must remain visible when Discover is off'; END IF;

  SELECT count(*) INTO v_count FROM public.profiles WHERE id='00000000-0000-0000-0000-000000000004';
  IF v_count <> 1 THEN RAISE EXCEPTION 'Active Speed Date peers must remain visible when Discover is off'; END IF;

  -- Discover-off must not strand existing matches from starting a conversation.
  INSERT INTO public.conversations(id,match_id)
  VALUES ('73000000-0000-0000-0000-000000000003','72000000-0000-0000-0000-000000000003');
END
$discover_off$;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000004',false);
DO $boost_discover_off$
DECLARE v_failed boolean := false;
BEGIN
  BEGIN
    PERFORM public.activate_amora_profile_boost();
  EXCEPTION WHEN raise_exception THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Discover feature-off must block Profile Boost activation'; END IF;
END
$boost_discover_off$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Shared social contexts continue to expose member cards while Discover is off.
DELETE FROM public.amora_speed_date_sessions
WHERE id='74000000-0000-0000-0000-000000000001';
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
DO $shared_contexts$
DECLARE
  v_count integer;
  v_plan text;
BEGIN
  SELECT count(*) INTO v_count FROM public.profiles WHERE id='00000000-0000-0000-0000-000000000004';
  IF v_count <> 1 THEN RAISE EXCEPTION 'Shared community/group date/event members should remain visible when Discover is off'; END IF;
  SELECT plan INTO v_plan
  FROM public.get_amora_visible_profile_memberships(ARRAY['00000000-0000-0000-0000-000000000004'::uuid]);
  IF v_plan IS DISTINCT FROM 'premium' THEN RAISE EXCEPTION 'Shared social context should preserve visible membership labels'; END IF;
  IF (SELECT count(*) FROM public.amora_communities WHERE id='75000000-0000-0000-0000-000000000001') <> 1 THEN RAISE EXCEPTION 'Enabled community should remain readable'; END IF;
  IF (SELECT count(*) FROM public.amora_community_posts WHERE community_id='75000000-0000-0000-0000-000000000001') <> 1 THEN RAISE EXCEPTION 'Enabled community posts should remain readable to members'; END IF;
  IF (SELECT count(*) FROM public.amora_group_dates WHERE id='76000000-0000-0000-0000-000000000001') <> 1 THEN RAISE EXCEPTION 'Enabled group dates should remain readable to members'; END IF;
  IF (SELECT count(*) FROM public.amora_events WHERE id='77000000-0000-0000-0000-000000000001') <> 1 THEN RAISE EXCEPTION 'Enabled events should remain readable'; END IF;
END
$shared_contexts$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

UPDATE public.amora_global_settings SET setting_value=false
WHERE setting_key IN ('communities_enabled','group_dates_enabled','events_enabled');
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
DO $shared_contexts_off$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count FROM public.profiles WHERE id='00000000-0000-0000-0000-000000000004';
  IF v_count <> 0 THEN RAISE EXCEPTION 'Disabled shared features must not keep unrelated member profiles visible'; END IF;
  SELECT count(*) INTO v_count
  FROM public.get_amora_visible_profile_memberships(ARRAY['00000000-0000-0000-0000-000000000004'::uuid]);
  IF v_count <> 0 THEN RAISE EXCEPTION 'Disabled shared features must not expose membership labels'; END IF;
  IF (SELECT count(*) FROM public.amora_communities WHERE id='75000000-0000-0000-0000-000000000001') <> 0 THEN RAISE EXCEPTION 'Communities-off must hide community listings'; END IF;
  IF (SELECT count(*) FROM public.amora_community_posts WHERE community_id='75000000-0000-0000-0000-000000000001') <> 0 THEN RAISE EXCEPTION 'Communities-off must hide community posts'; END IF;
  IF (SELECT count(*) FROM public.amora_group_dates WHERE id='76000000-0000-0000-0000-000000000001') <> 0 THEN RAISE EXCEPTION 'Group-dates-off must hide group dates'; END IF;
  IF (SELECT count(*) FROM public.amora_events WHERE id='77000000-0000-0000-0000-000000000001') <> 0 THEN RAISE EXCEPTION 'Events-off must hide event listings'; END IF;
  IF (SELECT count(*) FROM public.amora_community_members WHERE user_id=auth.uid()) <> 1 THEN RAISE EXCEPTION 'Members retain access to their own community membership row'; END IF;
  IF (SELECT count(*) FROM public.amora_group_date_members WHERE user_id=auth.uid()) <> 1 THEN RAISE EXCEPTION 'Members retain access to their own group-date membership row'; END IF;
  IF (SELECT count(*) FROM public.amora_event_rsvps WHERE user_id=auth.uid()) <> 1 THEN RAISE EXCEPTION 'Members retain access to their own event RSVP row'; END IF;
END
$shared_contexts_off$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
UPDATE public.amora_global_settings SET setting_value=true
WHERE setting_key IN ('communities_enabled','group_dates_enabled','events_enabled');

INSERT INTO public.amora_speed_date_sessions(id,participant_a,participant_b,status,starts_at,ends_at)
VALUES ('74000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000004','active',now()-interval '1 minute',now()+interval '10 minutes');

-- A block overrides both the active Speed Date exception and Discover visibility.
INSERT INTO public.user_blocks(blocker_id,blocked_user_id)
VALUES ('00000000-0000-0000-0000-000000000004','00000000-0000-0000-0000-000000000001');
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
DO $blocked_profile$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count FROM public.profiles WHERE id='00000000-0000-0000-0000-000000000004';
  IF v_count <> 0 THEN RAISE EXCEPTION 'Blocked profile must remain hidden even during an active Speed Date'; END IF;
END
$blocked_profile$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
DELETE FROM public.user_blocks
WHERE blocker_id='00000000-0000-0000-0000-000000000004'
  AND blocked_user_id='00000000-0000-0000-0000-000000000001';
DELETE FROM public.amora_speed_date_sessions
WHERE id='74000000-0000-0000-0000-000000000001';

UPDATE public.amora_global_settings SET setting_value=true WHERE setting_key='discover_enabled';

SELECT 'direct-write feature and maintenance gate assertions passed' AS result;
