-- Assert auth.uid() initPlan shape and unchanged participant/block semantics.
-- CI target: disposable PostgreSQL 17.12 only; candidate is applied twice before assertions.
DO $policy_shape$
DECLARE
  v_select text;
  v_insert text;
BEGIN
  SELECT qual INTO v_select FROM pg_policies
  WHERE schemaname='public' AND tablename='messages'
    AND policyname='Matched members can read conversation messages';
  SELECT with_check INTO v_insert FROM pg_policies
  WHERE schemaname='public' AND tablename='messages'
    AND policyname='Matched members can send conversation messages';

  IF v_select IS NULL OR v_select NOT LIKE '%( SELECT auth.uid() AS uid)%'
     OR v_select NOT LIKE '%are_users_blocked%' THEN
    RAISE EXCEPTION 'SELECT policy is missing auth.uid() initPlan or block protection: %',v_select;
  END IF;
  IF v_insert IS NULL OR v_insert NOT LIKE '%( SELECT auth.uid() AS uid)%'
     OR v_insert NOT LIKE '%are_users_blocked%' THEN
    RAISE EXCEPTION 'INSERT policy is missing auth.uid() initPlan or block protection: %',v_insert;
  END IF;
END
$policy_shape$;

-- Matched member can read the match's messages.
SET ROLE authenticated;
SET request.jwt.claim.sub='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1';
DO $member_read$
DECLARE n integer;
BEGIN
  SELECT count(*) INTO n FROM public.messages;
  IF n<>1 THEN RAISE EXCEPTION 'Matched member should see exactly one message, saw %',n; END IF;
END
$member_read$;

-- An unrelated member cannot read the first match's messages.
SET request.jwt.claim.sub='cccccccc-cccc-4ccc-8ccc-ccccccccccc3';
DO $unrelated_read$
DECLARE n integer;
BEGIN
  SELECT count(*) INTO n FROM public.messages WHERE conversation_id='eeeeeeee-eeee-4eee-8eee-eeeeeeeeeee1';
  IF n<>0 THEN RAISE EXCEPTION 'Unrelated member read a private conversation'; END IF;
END
$unrelated_read$;
RESET ROLE;

-- A matched member may send their own message.
SET ROLE authenticated;
SET request.jwt.claim.sub='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1';
INSERT INTO public.messages(id,conversation_id,sender_id,body)
VALUES ('ffffffff-ffff-4fff-8fff-fffffffffff3',
        'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeee1',
        'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1','Allowed by matched participant policy');
RESET ROLE;

-- Block either direction; blocked members must neither read nor send.
INSERT INTO public.user_blocks(blocker_id,blocked_user_id)
VALUES ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1');

SET ROLE authenticated;
SET request.jwt.claim.sub='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1';
DO $blocked_read$
DECLARE n integer;
BEGIN
  SELECT count(*) INTO n FROM public.messages WHERE conversation_id='eeeeeeee-eeee-4eee-8eee-eeeeeeeeeee1';
  IF n<>0 THEN RAISE EXCEPTION 'Blocked member can still read messages'; END IF;
END
$blocked_read$;

DO $blocked_send$
BEGIN
  BEGIN
    INSERT INTO public.messages(id,conversation_id,sender_id,body)
    VALUES ('ffffffff-ffff-4fff-8fff-fffffffffff4',
            'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeee1',
            'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1','Must be blocked');
    RAISE EXCEPTION 'Blocked member unexpectedly sent a message';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END
$blocked_send$;
RESET ROLE;
