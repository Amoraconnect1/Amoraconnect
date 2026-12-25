\set ON_ERROR_STOP on

-- Non-admins cannot read analytics or activity records.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $non_admin_analytics$
BEGIN
  BEGIN
    PERFORM public.admin_get_amora_analytics(30);
    RAISE EXCEPTION 'Non-admin must not read analytics';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    PERFORM count(*) FROM public.amora_member_activity;
    RAISE EXCEPTION 'Members must not read activity registry directly';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  PERFORM public.record_amora_member_activity();
END
$non_admin_analytics$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Seed synthetic subscription/payment/match data only in this disposable fixture.
INSERT INTO public.membership_subscriptions(user_id,plan,status,current_period_start,current_period_end)
VALUES
 ('00000000-0000-0000-0000-000000000002','plus','active',now()-interval '1 day',now()+interval '29 days'),
 ('00000000-0000-0000-0000-000000000005','vip','active',now()-interval '1 day',now()+interval '29 days');
INSERT INTO public.membership_payments(user_id,plan,amount_kes,currency,provider,reference,status,paid_at)
VALUES
 ('00000000-0000-0000-0000-000000000002','plus',299,'KES','paystack','analytics-fixture-plus','successful',now()),
 ('00000000-0000-0000-0000-000000000005','vip',499,'KES','paystack','analytics-fixture-vip','successful',now()),
 ('00000000-0000-0000-0000-000000000005','premium',799,'KES','paystack','analytics-fixture-failed','failed',now());
INSERT INTO public.matches(user_a,user_b,created_at)
VALUES ('00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000005',now());

-- Owner activity heartbeat and aggregate checks.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000005',false);
SELECT public.record_amora_member_activity();
DO $owner_analytics$
DECLARE v jsonb;
BEGIN
  v := public.admin_get_amora_analytics(30);
  IF (v->>'total_members')::bigint < 2 THEN
    RAISE EXCEPTION 'Analytics must include registered members';
  END IF;
  IF (v->>'active_24h')::bigint < 2 THEN
    RAISE EXCEPTION 'Activity heartbeat should count recently active users';
  END IF;
  IF (v->>'matches_created')::bigint < 1 THEN
    RAISE EXCEPTION 'Analytics should count matches';
  END IF;
  IF (v->>'paid_members')::bigint <> 4 THEN
    RAISE EXCEPTION 'Analytics should count all active paid members';
  END IF;
  IF (v->'membership_tiers'->>'free')::bigint < 1 THEN
    RAISE EXCEPTION 'Analytics should include Free members';
  END IF;
  IF (v->'membership_tiers'->>'free')::bigint <> 2
     OR (v->'membership_tiers'->>'plus')::bigint <> 1
     OR (v->'membership_tiers'->>'vip')::bigint <> 2
     OR (v->'membership_tiers'->>'premium')::bigint <> 1 THEN
    RAISE EXCEPTION 'Analytics membership tier breakdown is incorrect';
  END IF;
  IF (v->>'successful_payments')::bigint <> 2
     OR (v->>'revenue_kes')::bigint <> 798 THEN
    RAISE EXCEPTION 'Analytics payment/revenue totals are incorrect';
  END IF;
  IF (v->>'online_5m')::bigint < 1 THEN
    RAISE EXCEPTION 'Owner heartbeat should count as online within five minutes';
  END IF;
  BEGIN
    PERFORM public.admin_get_amora_analytics(14);
    RAISE EXCEPTION 'Analytics must reject unsupported date ranges';
  EXCEPTION WHEN invalid_parameter_value THEN NULL;
  END;
END
$owner_analytics$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

SELECT 'Owner analytics privacy, activity, membership, payments and matches passed' AS result;
