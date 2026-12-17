\set ON_ERROR_STOP on

-- Apply the exact candidate Priority Like function extracted by the workflow.
ALTER TABLE public.profile_likes
  ADD COLUMN IF NOT EXISTS is_priority boolean NOT NULL DEFAULT false;
CREATE INDEX IF NOT EXISTS profile_likes_priority_inbox_idx
  ON public.profile_likes(to_user_id,is_priority DESC,created_at DESC);
\i /tmp/amora-priority-like-function.sql
REVOKE ALL ON FUNCTION public.send_amora_priority_like(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.send_amora_priority_like(uuid) TO authenticated;

-- Add enough independent target profiles to exercise the full Premium quota.
INSERT INTO auth.users(id) VALUES
('00000000-0000-0000-0000-000000000007'),
('00000000-0000-0000-0000-000000000008'),
('00000000-0000-0000-0000-000000000009');
INSERT INTO public.profiles(id,username,display_name) VALUES
('00000000-0000-0000-0000-000000000007','priority_target_7','Priority Target 7'),
('00000000-0000-0000-0000-000000000008','priority_target_8','Priority Target 8'),
('00000000-0000-0000-0000-000000000009','priority_target_9','Priority Target 9');

-- Plus has no Priority Like entitlement.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $plus_denied$
DECLARE v_denied boolean := false;
BEGIN
  BEGIN
    PERFORM public.send_amora_priority_like('00000000-0000-0000-0000-000000000006');
  EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE NOT IN ('P0001','55000') THEN RAISE; END IF;
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'Plus must not be able to send Priority Likes'; END IF;
END
$plus_denied$;
RESET ROLE;
RESET request.jwt.claim.sub;

-- VIP receives exactly three Priority Likes per UTC day.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000003',false);
SELECT public.send_amora_priority_like('00000000-0000-0000-0000-000000000001');
SELECT public.send_amora_priority_like('00000000-0000-0000-0000-000000000002');
SELECT public.send_amora_priority_like('00000000-0000-0000-0000-000000000004');
DO $vip_limit$
DECLARE v_denied boolean := false;
BEGIN
  BEGIN
    PERFORM public.send_amora_priority_like('00000000-0000-0000-0000-000000000005');
  EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE NOT IN ('P0001','55000') THEN RAISE; END IF;
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'VIP must be capped at three Priority Likes per day'; END IF;
  IF (SELECT count(*) FROM public.profile_likes
      WHERE from_user_id='00000000-0000-0000-0000-000000000003' AND is_priority) <> 3 THEN
    RAISE EXCEPTION 'VIP Priority Like quota should record exactly three priority rows';
  END IF;
END
$vip_limit$;
RESET ROLE;
RESET request.jwt.claim.sub;

-- Premium receives exactly five Priority Likes per UTC day.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000004',false);
SELECT public.send_amora_priority_like('00000000-0000-0000-0000-000000000001');
SELECT public.send_amora_priority_like('00000000-0000-0000-0000-000000000002');
SELECT public.send_amora_priority_like('00000000-0000-0000-0000-000000000003');
SELECT public.send_amora_priority_like('00000000-0000-0000-0000-000000000005');
SELECT public.send_amora_priority_like('00000000-0000-0000-0000-000000000006');
DO $premium_limit$
DECLARE v_denied boolean := false;
BEGIN
  BEGIN
    PERFORM public.send_amora_priority_like('00000000-0000-0000-0000-000000000007');
  EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE NOT IN ('P0001','55000') THEN RAISE; END IF;
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'Premium must be capped at five Priority Likes per day'; END IF;
  IF (SELECT count(*) FROM public.profile_likes
      WHERE from_user_id='00000000-0000-0000-0000-000000000004' AND is_priority) <> 5 THEN
    RAISE EXCEPTION 'Premium Priority Like quota should record exactly five priority rows';
  END IF;
END
$premium_limit$;
RESET ROLE;
RESET request.jwt.claim.sub;

-- An expired Premium subscription loses Priority Like access immediately.
UPDATE public.membership_subscriptions
SET current_period_end=now()-interval '1 minute'
WHERE user_id='00000000-0000-0000-0000-000000000004';
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000004',false);
DO $expired_premium$
DECLARE v_denied boolean := false;
BEGIN
  BEGIN
    PERFORM public.send_amora_priority_like('00000000-0000-0000-0000-000000000008');
  EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE NOT IN ('P0001','55000') THEN RAISE; END IF;
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'Expired Premium must not retain Priority Like access'; END IF;
END
$expired_premium$;
RESET ROLE;
RESET request.jwt.claim.sub;

-- Incognito profiles and blocked pairs are not valid Priority Like targets.
UPDATE public.profiles SET incognito_enabled=true
WHERE id='00000000-0000-0000-0000-000000000006';
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $incognito_target$
DECLARE v_denied boolean := false;
BEGIN
  BEGIN
    PERFORM public.send_amora_priority_like('00000000-0000-0000-0000-000000000006');
  EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE NOT IN ('P0001','55000') THEN RAISE; END IF;
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'Incognito profile must not accept Priority Like from an unrelated member'; END IF;
END
$incognito_target$;
RESET ROLE;
RESET request.jwt.claim.sub;
UPDATE public.profiles SET incognito_enabled=false
WHERE id='00000000-0000-0000-0000-000000000006';

INSERT INTO public.user_blocks(blocker_id,blocked_user_id)
VALUES ('00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000007');
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $blocked_target$
DECLARE v_denied boolean := false;
BEGIN
  BEGIN
    PERFORM public.send_amora_priority_like('00000000-0000-0000-0000-000000000007');
  EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE NOT IN ('P0001','55000') THEN RAISE; END IF;
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'Blocked pair must not send Priority Likes'; END IF;
END
$blocked_target$;
RESET ROLE;
RESET request.jwt.claim.sub;

DO $priority_acl$
DECLARE v_definer boolean; v_config text[];
BEGIN
  SELECT prosecdef,proconfig INTO v_definer,v_config
  FROM pg_proc WHERE oid='public.send_amora_priority_like(uuid)'::regprocedure;
  IF NOT v_definer OR NOT (v_config @> ARRAY['search_path=""']::text[]) THEN
    RAISE EXCEPTION 'Priority Like RPC must be SECURITY DEFINER with an empty search_path';
  END IF;
  IF has_function_privilege('anon','public.send_amora_priority_like(uuid)','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.send_amora_priority_like(uuid)','EXECUTE') THEN
    RAISE EXCEPTION 'Priority Like RPC execute grants are not restricted to authenticated members';
  END IF;
  IF pg_get_functiondef('public.send_amora_priority_like(uuid)'::regprocedure) NOT LIKE '%pg_advisory_xact_lock%' THEN
    RAISE EXCEPTION 'Priority Like quota must serialize concurrent requests per member';
  END IF;
END
$priority_acl$;

SELECT 'Priority Like entitlement, quota, privacy and ACL assertions passed' AS result;
