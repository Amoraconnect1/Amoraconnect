\set ON_ERROR_STOP on

-- The source trigger must guard direct table writes as well as the selection RPC.
CREATE TRIGGER profile_skin_membership_guard
BEFORE INSERT OR UPDATE OF skin_id ON public.profile_skin_selections
FOR EACH ROW EXECUTE FUNCTION public.enforce_profile_skin_membership();

DO $acl$
BEGIN
  IF has_table_privilege('authenticated','public.profile_skin_selections','INSERT')
     OR has_table_privilege('authenticated','public.profile_skin_selections','UPDATE') THEN
    RAISE EXCEPTION 'Members must use the guarded skin-selection RPC, not direct table writes';
  END IF;
END
$acl$;

-- The trigger independently rejects an out-of-tier write even when exercised
-- by a privileged test runner, proving the table guard is not only client-side.
DO $trigger_guard$
DECLARE v_failed boolean := false;
BEGIN
  BEGIN
    INSERT INTO public.profile_skin_selections(user_id,skin_id)
    VALUES ('00000000-0000-0000-0000-000000000002','royal-gold');
  EXCEPTION WHEN raise_exception THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Plus member must be blocked from direct VIP skin write'; END IF;
END
$trigger_guard$;

-- Free member: free skin succeeds.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
SELECT public.select_amora_profile_skin('classic-crown');
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Plus member: Plus skin succeeds, VIP skin is rejected.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
SELECT public.select_amora_profile_skin('pink-hearts');
DO $plus$
DECLARE v_failed boolean := false;
BEGIN
  BEGIN
    PERFORM public.select_amora_profile_skin('royal-gold');
  EXCEPTION WHEN others THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Plus member must not select a VIP skin'; END IF;
END
$plus$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- VIP member: VIP skin succeeds, Premium Obsidian is rejected without a purchase.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000003',false);
SELECT public.select_amora_profile_skin('royal-gold');
DO $vip$
DECLARE v_failed boolean := false;
BEGIN
  BEGIN
    PERFORM public.select_amora_profile_skin('obsidian-diamond');
  EXCEPTION WHEN others THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'VIP member must not select a Premium skin'; END IF;
END
$vip$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Premium member can select Obsidian Diamond without any paid-skin purchase row.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000004',false);
SELECT public.select_amora_profile_skin('obsidian-diamond');
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Other members can see Obsidian only while the owner has an active Premium plan.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
DO $visible$
DECLARE v_skin text;
BEGIN
  SELECT skin_id INTO v_skin
  FROM public.get_amora_visible_profile_skin_selections(
    ARRAY['00000000-0000-0000-0000-000000000004'::uuid]
  );
  IF v_skin IS DISTINCT FROM 'obsidian-diamond' THEN
    RAISE EXCEPTION 'Active Premium Obsidian skin should be visible';
  END IF;
END
$visible$;
DO $visible_membership$
DECLARE v_plan text;
BEGIN
  SELECT plan INTO v_plan
  FROM public.get_amora_visible_profile_memberships(
    ARRAY['00000000-0000-0000-0000-000000000004'::uuid]
  );
  IF v_plan IS DISTINCT FROM 'premium' THEN
    RAISE EXCEPTION 'A visible Premium member should expose their Premium membership tier';
  END IF;
END
$visible_membership$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
UPDATE public.amora_global_settings SET setting_value=false WHERE setting_key='discover_enabled';
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
DO $shared_skin_context$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count
  FROM public.get_amora_visible_profile_skin_selections(
    ARRAY['00000000-0000-0000-0000-000000000004'::uuid]
  )
  WHERE skin_id='obsidian-diamond';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'Shared community/group date/event member should retain visible skin when Discover is off';
  END IF;
END
$shared_skin_context$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
UPDATE public.amora_global_settings SET setting_value=false
WHERE setting_key IN ('communities_enabled','group_dates_enabled','events_enabled');
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
DO $shared_skin_disabled$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count
  FROM public.get_amora_visible_profile_skin_selections(
    ARRAY['00000000-0000-0000-0000-000000000004'::uuid]
  );
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'Disabled shared features must not expose member skin data';
  END IF;
END
$shared_skin_disabled$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
UPDATE public.amora_global_settings SET setting_value=true
WHERE setting_key IN ('communities_enabled','group_dates_enabled','events_enabled');
UPDATE public.amora_global_settings SET setting_value=true WHERE setting_key='discover_enabled';
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
UPDATE public.amora_global_settings SET setting_value=false
WHERE setting_key IN ('communities_enabled','group_dates_enabled','events_enabled');
UPDATE public.profiles SET incognito_enabled=true WHERE id='00000000-0000-0000-0000-000000000004';
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
DO $incognito_membership$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count
  FROM public.get_amora_visible_profile_memberships(
    ARRAY['00000000-0000-0000-0000-000000000004'::uuid]
  );
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'Incognito member tier must remain hidden from unrelated viewers';
  END IF;
  SELECT count(*) INTO v_count
  FROM public.get_amora_visible_profile_skin_selections(
    ARRAY['00000000-0000-0000-0000-000000000004'::uuid]
  );
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'Incognito member skin must remain hidden from unrelated viewers';
  END IF;
END
$incognito_membership$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
UPDATE public.profiles SET incognito_enabled=false WHERE id='00000000-0000-0000-0000-000000000004';
UPDATE public.amora_global_settings SET setting_value=true
WHERE setting_key IN ('communities_enabled','group_dates_enabled','events_enabled');

-- A mutual block must hide the profile skin even if the profile is otherwise public.
INSERT INTO public.user_blocks(blocker_id,blocked_user_id)
VALUES ('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000004');
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
DO $blocked_skin$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count
  FROM public.get_amora_visible_profile_skin_selections(
    ARRAY['00000000-0000-0000-0000-000000000004'::uuid]
  );
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'Blocked profile skin must not be visible';
  END IF;
  SELECT count(*) INTO v_count
  FROM public.get_amora_visible_profile_memberships(
    ARRAY['00000000-0000-0000-0000-000000000004'::uuid]
  );
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'Blocked profile membership tier must not be visible';
  END IF;
END
$blocked_skin$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
DELETE FROM public.user_blocks
WHERE blocker_id='00000000-0000-0000-0000-000000000001'
  AND blocked_user_id='00000000-0000-0000-0000-000000000004';

-- Expired Premium entitlement removes selection access and public skin visibility.
UPDATE public.membership_subscriptions
SET current_period_end=now()-interval '1 minute'
WHERE user_id='00000000-0000-0000-0000-000000000004';

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000004',false);
DO $expired$
DECLARE v_failed boolean := false;
BEGIN
  BEGIN
    PERFORM public.select_amora_profile_skin('obsidian-diamond');
  EXCEPTION WHEN others THEN v_failed := true;
  END;
  IF NOT v_failed THEN RAISE EXCEPTION 'Expired Premium member must lose Obsidian access'; END IF;
END
$expired$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
DO $hidden$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count
  FROM public.get_amora_visible_profile_skin_selections(
    ARRAY['00000000-0000-0000-0000-000000000004'::uuid]
  );
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'Expired Premium skin must not be visible';
  END IF;
END
$hidden$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Restore the fixture subscription after the expiry assertions so later
-- release tests can independently exercise the active Premium tier.
UPDATE public.membership_subscriptions
SET current_period_end=now()+interval '30 days'
WHERE user_id='00000000-0000-0000-0000-000000000004';

SELECT 'tier-based skin entitlement assertions passed' AS result;
