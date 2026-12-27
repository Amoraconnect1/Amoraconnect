\set ON_ERROR_STOP on

-- Apply the exact candidate Super Like RPC extracted by the workflow.
\i /tmp/amora-super-like-function.sql
REVOKE ALL ON FUNCTION public.send_amora_super_like(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.send_amora_super_like(uuid) TO authenticated;

-- Add isolated target profiles for every tier quota and privacy assertion.
INSERT INTO auth.users(id) VALUES
('00000000-0000-0000-0000-000000000007'),
('00000000-0000-0000-0000-000000000008'),
('00000000-0000-0000-0000-000000000009'),
('00000000-0000-0000-0000-000000000010'),
('00000000-0000-0000-0000-000000000011'),
('00000000-0000-0000-0000-000000000012'),
('00000000-0000-0000-0000-000000000013'),
('00000000-0000-0000-0000-000000000014'),
('00000000-0000-0000-0000-000000000015'),
('00000000-0000-0000-0000-000000000016'),
('00000000-0000-0000-0000-000000000017'),
('00000000-0000-0000-0000-000000000018'),
('00000000-0000-0000-0000-000000000019'),
('00000000-0000-0000-0000-000000000020'),
('00000000-0000-0000-0000-000000000021'),
('00000000-0000-0000-0000-000000000022'),
('00000000-0000-0000-0000-000000000023'),
('00000000-0000-0000-0000-000000000024'),
('00000000-0000-0000-0000-000000000025'),
('00000000-0000-0000-0000-000000000026'),
('00000000-0000-0000-0000-000000000027'),
('00000000-0000-0000-0000-000000000028'),
('00000000-0000-0000-0000-000000000029'),
('00000000-0000-0000-0000-000000000030'),
('00000000-0000-0000-0000-000000000031');
-- Use fresh actor accounts: earlier fixture tests may have already consumed likes for IDs 1–4.
INSERT INTO auth.users(id) VALUES
('00000000-0000-0000-0000-000000000032'),
('00000000-0000-0000-0000-000000000033'),
('00000000-0000-0000-0000-000000000034'),
('00000000-0000-0000-0000-000000000035');
INSERT INTO public.profiles(id,username,display_name) VALUES
('00000000-0000-0000-0000-000000000032','super_actor_free','Super Actor Free'),
('00000000-0000-0000-0000-000000000033','super_actor_plus','Super Actor Plus'),
('00000000-0000-0000-0000-000000000034','super_actor_vip','Super Actor VIP'),
('00000000-0000-0000-0000-000000000035','super_actor_premium','Super Actor Premium');
INSERT INTO public.membership_subscriptions(user_id,plan,status,current_period_start,current_period_end)
VALUES
('00000000-0000-0000-0000-000000000033','plus','active',now()-interval '1 day',now()+interval '30 days'),
('00000000-0000-0000-0000-000000000034','vip','active',now()-interval '1 day',now()+interval '30 days'),
('00000000-0000-0000-0000-000000000035','premium','active',now()-interval '1 day',now()+interval '30 days');

INSERT INTO public.profiles(id,username,display_name) VALUES
('00000000-0000-0000-0000-000000000007','super_target_7','Super Target 7'),
('00000000-0000-0000-0000-000000000008','super_target_8','Super Target 8'),
('00000000-0000-0000-0000-000000000009','super_target_9','Super Target 9'),
('00000000-0000-0000-0000-000000000010','super_target_10','Super Target 10'),
('00000000-0000-0000-0000-000000000011','super_target_11','Super Target 11'),
('00000000-0000-0000-0000-000000000012','super_target_12','Super Target 12'),
('00000000-0000-0000-0000-000000000013','super_target_13','Super Target 13'),
('00000000-0000-0000-0000-000000000014','super_target_14','Super Target 14'),
('00000000-0000-0000-0000-000000000015','super_target_15','Super Target 15'),
('00000000-0000-0000-0000-000000000016','super_target_16','Super Target 16'),
('00000000-0000-0000-0000-000000000017','super_target_17','Super Target 17'),
('00000000-0000-0000-0000-000000000018','super_target_18','Super Target 18'),
('00000000-0000-0000-0000-000000000019','super_target_19','Super Target 19'),
('00000000-0000-0000-0000-000000000020','super_target_20','Super Target 20'),
('00000000-0000-0000-0000-000000000021','super_target_21','Super Target 21'),
('00000000-0000-0000-0000-000000000022','super_target_22','Super Target 22'),
('00000000-0000-0000-0000-000000000023','super_target_23','Super Target 23'),
('00000000-0000-0000-0000-000000000024','super_target_24','Super Target 24'),
('00000000-0000-0000-0000-000000000025','super_target_25','Super Target 25'),
('00000000-0000-0000-0000-000000000026','super_target_26','Super Target 26'),
('00000000-0000-0000-0000-000000000027','super_target_27','Super Target 27'),
('00000000-0000-0000-0000-000000000028','super_target_28','Super Target 28'),
('00000000-0000-0000-0000-000000000029','super_target_29','Super Target 29'),
('00000000-0000-0000-0000-000000000030','super_target_30','Super Target 30'),
('00000000-0000-0000-0000-000000000031','super_target_31','Super Target 31');

-- Free receives one Super Like per UTC day.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000032',false);
SELECT public.send_amora_super_like('00000000-0000-0000-0000-000000000007');
DO $free_limit$
DECLARE v_denied boolean := false;
BEGIN
  BEGIN
    PERFORM public.send_amora_super_like('00000000-0000-0000-0000-000000000008');
  EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE NOT IN ('P0001','55000') THEN RAISE; END IF;
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'Free must be capped at one Super Like per day'; END IF;
  IF (SELECT count(*) FROM public.profile_super_likes WHERE from_user_id=auth.uid()) <> 1 THEN
    RAISE EXCEPTION 'Free Super Like quota should record exactly one Super Like';
  END IF;
END
$free_limit$;
RESET ROLE;
RESET request.jwt.claim.sub;

-- Plus receives three Super Likes per UTC day.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000033',false);
SELECT public.send_amora_super_like('00000000-0000-0000-0000-000000000009');
SELECT public.send_amora_super_like('00000000-0000-0000-0000-000000000010');
SELECT public.send_amora_super_like('00000000-0000-0000-0000-000000000011');
DO $plus_limit$
DECLARE v_denied boolean := false;
BEGIN
  BEGIN
    PERFORM public.send_amora_super_like('00000000-0000-0000-0000-000000000012');
  EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE NOT IN ('P0001','55000') THEN RAISE; END IF;
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'Plus must be capped at three Super Likes per day'; END IF;
  IF (SELECT count(*) FROM public.profile_super_likes WHERE from_user_id=auth.uid()) <> 3 THEN
    RAISE EXCEPTION 'Plus Super Like quota should record exactly three Super Likes';
  END IF;
END
$plus_limit$;
RESET ROLE;
RESET request.jwt.claim.sub;

-- VIP receives five Super Likes per UTC day.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000034',false);
SELECT public.send_amora_super_like('00000000-0000-0000-0000-000000000013');
SELECT public.send_amora_super_like('00000000-0000-0000-0000-000000000014');
SELECT public.send_amora_super_like('00000000-0000-0000-0000-000000000015');
SELECT public.send_amora_super_like('00000000-0000-0000-0000-000000000016');
SELECT public.send_amora_super_like('00000000-0000-0000-0000-000000000017');
DO $vip_limit$
DECLARE v_denied boolean := false;
BEGIN
  BEGIN
    PERFORM public.send_amora_super_like('00000000-0000-0000-0000-000000000018');
  EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE NOT IN ('P0001','55000') THEN RAISE; END IF;
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'VIP must be capped at five Super Likes per day'; END IF;
  IF (SELECT count(*) FROM public.profile_super_likes WHERE from_user_id=auth.uid()) <> 5 THEN
    RAISE EXCEPTION 'VIP Super Like quota should record exactly five Super Likes';
  END IF;
END
$vip_limit$;
RESET ROLE;
RESET request.jwt.claim.sub;

-- Premium receives ten Super Likes per UTC day.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000035',false);
SELECT public.send_amora_super_like('00000000-0000-0000-0000-000000000019');
SELECT public.send_amora_super_like('00000000-0000-0000-0000-000000000020');
SELECT public.send_amora_super_like('00000000-0000-0000-0000-000000000021');
SELECT public.send_amora_super_like('00000000-0000-0000-0000-000000000022');
SELECT public.send_amora_super_like('00000000-0000-0000-0000-000000000023');
SELECT public.send_amora_super_like('00000000-0000-0000-0000-000000000024');
SELECT public.send_amora_super_like('00000000-0000-0000-0000-000000000025');
SELECT public.send_amora_super_like('00000000-0000-0000-0000-000000000026');
SELECT public.send_amora_super_like('00000000-0000-0000-0000-000000000027');
SELECT public.send_amora_super_like('00000000-0000-0000-0000-000000000028');
DO $premium_limit$
DECLARE v_denied boolean := false;
BEGIN
  BEGIN
    PERFORM public.send_amora_super_like('00000000-0000-0000-0000-000000000029');
  EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE NOT IN ('P0001','55000') THEN RAISE; END IF;
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'Premium must be capped at ten Super Likes per day'; END IF;
  IF (SELECT count(*) FROM public.profile_super_likes WHERE from_user_id=auth.uid()) <> 10 THEN
    RAISE EXCEPTION 'Premium Super Like quota should record exactly ten Super Likes';
  END IF;
END
$premium_limit$;
RESET ROLE;
RESET request.jwt.claim.sub;

-- Incognito profiles and blocked pairs cannot receive Super Likes.
UPDATE public.profiles SET incognito_enabled=true
WHERE id='00000000-0000-0000-0000-000000000030';
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000033',false);
DO $incognito_target$
DECLARE v_denied boolean := false;
BEGIN
  BEGIN
    PERFORM public.send_amora_super_like('00000000-0000-0000-0000-000000000030');
  EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE NOT IN ('P0001','55000') THEN RAISE; END IF;
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'Incognito profile must not receive Super Likes from unrelated members'; END IF;
END
$incognito_target$;
RESET ROLE;
RESET request.jwt.claim.sub;
UPDATE public.profiles SET incognito_enabled=false
WHERE id='00000000-0000-0000-0000-000000000030';

INSERT INTO public.user_blocks(blocker_id,blocked_user_id)
VALUES ('00000000-0000-0000-0000-000000000033','00000000-0000-0000-0000-000000000031');
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000033',false);
DO $blocked_target$
DECLARE v_denied boolean := false;
BEGIN
  BEGIN
    PERFORM public.send_amora_super_like('00000000-0000-0000-0000-000000000031');
  EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE NOT IN ('P0001','55000') THEN RAISE; END IF;
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'Blocked pair must not send Super Likes'; END IF;
END
$blocked_target$;
RESET ROLE;
RESET request.jwt.claim.sub;

DO $super_acl$
DECLARE v_definer boolean; v_config text[];
BEGIN
  SELECT prosecdef,proconfig INTO v_definer,v_config
  FROM pg_proc WHERE oid='public.send_amora_super_like(uuid)'::regprocedure;
  IF NOT v_definer OR NOT (v_config @> ARRAY['search_path=""']::text[]) THEN
    RAISE EXCEPTION 'Super Like RPC must be SECURITY DEFINER with an empty search_path';
  END IF;
  IF has_function_privilege('anon','public.send_amora_super_like(uuid)','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.send_amora_super_like(uuid)','EXECUTE') THEN
    RAISE EXCEPTION 'Super Like RPC execute grants are not restricted to authenticated members';
  END IF;
  IF pg_get_functiondef('public.send_amora_super_like(uuid)'::regprocedure) NOT LIKE '%pg_advisory_xact_lock%' THEN
    RAISE EXCEPTION 'Super Like quota must serialize concurrent requests per member';
  END IF;
END
$super_acl$;

SELECT 'Super Like tier quotas, privacy and ACL assertions passed' AS result;
