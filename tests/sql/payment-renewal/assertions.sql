\set ON_ERROR_STOP on
DO $$
DECLARE
 v_paid timestamptz := now();
 v_old_end timestamptz;
 v_new_end timestamptz;
 v_old_id uuid;
 v_linked uuid;
 v_active_count integer;
BEGIN
 SELECT id,current_period_end INTO v_old_id,v_old_end
 FROM public.membership_subscriptions
 WHERE user_id='00000000-0000-0000-0000-000000000001'
 ORDER BY current_period_end DESC LIMIT 1;
 PERFORM public.process_amora_membership_payment('renewal-early',v_paid);
 SELECT current_period_end INTO v_new_end FROM public.membership_subscriptions WHERE id=v_old_id;
 IF v_new_end < v_old_end + interval '29 days 23 hours' THEN
   RAISE EXCEPTION 'Early renewal discarded existing time';
 END IF;

 -- A duplicate provider delivery must be idempotent: replaying the same
 -- successful reference must not add another 30-day period.
 PERFORM public.process_amora_membership_payment('renewal-early',v_paid);
 IF (SELECT current_period_end FROM public.membership_subscriptions WHERE id=v_old_id)
      IS DISTINCT FROM v_new_end THEN
   RAISE EXCEPTION 'Duplicate payment replay extended membership more than once';
 END IF;
 IF (SELECT plan FROM public.membership_subscriptions WHERE id=v_old_id) <> 'premium' THEN
   RAISE EXCEPTION 'Plan change to Premium was not applied';
 END IF;
 SELECT subscription_id INTO v_linked FROM public.membership_payments WHERE reference='renewal-early';
 IF v_linked IS DISTINCT FROM v_old_id THEN RAISE EXCEPTION 'Payment subscription_id link missing'; END IF;
 SELECT count(*) INTO v_active_count FROM public.membership_subscriptions
 WHERE user_id='00000000-0000-0000-0000-000000000001' AND status='active';
 IF v_active_count <> 1 THEN RAISE EXCEPTION 'Duplicate active subscriptions were not normalized'; END IF;

 PERFORM public.process_amora_membership_payment('renewal-expiry',v_paid);
 IF NOT EXISTS (SELECT 1 FROM public.membership_subscriptions
   WHERE user_id='00000000-0000-0000-0000-000000000002' AND status='expired') THEN
   RAISE EXCEPTION 'Exact-expiry subscription was not expired';
 END IF;
 IF (SELECT count(*) FROM public.membership_subscriptions
   WHERE user_id='00000000-0000-0000-0000-000000000002' AND status='active') <> 1 THEN
   RAISE EXCEPTION 'Exact expiry did not create one fresh active subscription';
 END IF;

 PERFORM public.process_amora_membership_payment('renewal-expired',v_paid);
 IF (SELECT count(*) FROM public.membership_subscriptions
   WHERE user_id='00000000-0000-0000-0000-000000000003' AND status='active') <> 1 THEN
   RAISE EXCEPTION 'Expired subscription did not create a fresh active subscription';
 END IF;

 -- A retained payment with a NULL owner link must never create a subscription.
 BEGIN
  PERFORM public.process_amora_membership_payment('renewal-deleted-account',v_paid);
  RAISE EXCEPTION 'Deleted-account payment unexpectedly created membership';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM = 'Deleted-account payment unexpectedly created membership' THEN RAISE; END IF;
 END;
 IF EXISTS (SELECT 1 FROM public.membership_subscriptions WHERE user_id IS NULL) THEN
  RAISE EXCEPTION 'Deleted-account payment created an ownerless subscription';
 END IF;
END $$;

CREATE TRIGGER profile_skin_membership_guard
BEFORE INSERT OR UPDATE ON public.profile_skin_selections
FOR EACH ROW EXECUTE FUNCTION public.enforce_profile_skin_membership();

-- Premium includes Obsidian; Free/Plus/VIP do not.
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
INSERT INTO public.profile_skin_selections(user_id,skin_id)
VALUES ('00000000-0000-0000-0000-000000000001','obsidian-diamond');
SELECT public.select_amora_profile_skin('obsidian-diamond');
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000004',false);
DO $$
BEGIN
 BEGIN
  INSERT INTO public.profile_skin_selections(user_id,skin_id)
  VALUES ('00000000-0000-0000-0000-000000000004','obsidian-diamond');
  RAISE EXCEPTION 'Free user unexpectedly selected Obsidian';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM = 'Free user unexpectedly selected Obsidian' THEN RAISE; END IF;
 END;
 BEGIN
  PERFORM public.select_amora_profile_skin('obsidian-diamond');
  RAISE EXCEPTION 'Free user unexpectedly selected Obsidian through RPC';
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM = 'Free user unexpectedly selected Obsidian through RPC' THEN RAISE; END IF;
 END;
END $$;
INSERT INTO public.profile_skin_purchases(user_id,skin_id,status)
VALUES ('00000000-0000-0000-0000-000000000004','obsidian-diamond','successful');
INSERT INTO public.profile_skin_selections(user_id,skin_id)
VALUES ('00000000-0000-0000-0000-000000000004','obsidian-diamond');
SELECT public.select_amora_profile_skin('obsidian-diamond');
DO $$
BEGIN
 IF (SELECT count(*) FROM public.get_amora_visible_profile_skins(ARRAY[
   '00000000-0000-0000-0000-000000000001'::uuid,
   '00000000-0000-0000-0000-000000000004'::uuid
 ])) <> 2 THEN
   RAISE EXCEPTION 'Premium and grandfathered Obsidian selections must be visible';
 END IF;
END $$;

SELECT 'renewal and Premium Obsidian assertions passed' AS result;
