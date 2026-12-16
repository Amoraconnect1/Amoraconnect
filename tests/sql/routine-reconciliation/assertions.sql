-- Assert the reconciled public RPCs are invoker-safe and expose only allowlisted data.
DO $acl$
DECLARE
  v_admin_oid oid := 'public.are_users_blocked(uuid,uuid)'::regprocedure;
  v_settings_oid oid := 'public.get_amora_public_settings()'::regprocedure;
  v_private_oid oid := 'private.are_users_blocked(uuid,uuid)'::regprocedure;
  v_settings jsonb;
  v_count integer;
BEGIN
  IF (SELECT prosecdef FROM pg_proc WHERE oid=v_admin_oid) THEN
    RAISE EXCEPTION 'Public block helper must be SECURITY INVOKER';
  END IF;
  IF (SELECT prosecdef FROM pg_proc WHERE oid=v_settings_oid) THEN
    RAISE EXCEPTION 'Public settings RPC must be SECURITY INVOKER';
  END IF;
  IF NOT (SELECT prosecdef FROM pg_proc WHERE oid=v_private_oid) THEN
    RAISE EXCEPTION 'Private block helper must remain SECURITY DEFINER';
  END IF;

  IF has_function_privilege('anon',v_admin_oid,'EXECUTE')
     OR has_function_privilege('public',v_admin_oid,'EXECUTE') THEN
    RAISE EXCEPTION 'Anonymous/PUBLIC must not execute block helper';
  END IF;
  IF NOT has_function_privilege('authenticated',v_admin_oid,'EXECUTE') THEN
    RAISE EXCEPTION 'Authenticated members must execute block helper';
  END IF;
  IF has_function_privilege('anon',v_private_oid,'EXECUTE')
     OR has_function_privilege('public',v_private_oid,'EXECUTE')
     OR NOT has_function_privilege('authenticated',v_private_oid,'EXECUTE') THEN
    RAISE EXCEPTION 'Private helper EXECUTE grants are not scoped correctly';
  END IF;

  IF has_table_privilege('anon','public.amora_global_settings','SELECT')
     OR has_table_privilege('authenticated','public.amora_global_settings','SELECT') THEN
    RAISE EXCEPTION 'API roles unexpectedly have table-level SELECT on settings';
  END IF;
  IF NOT has_column_privilege('anon','public.amora_global_settings','setting_key','SELECT')
     OR NOT has_column_privilege('anon','public.amora_global_settings','setting_value','SELECT') THEN
    RAISE EXCEPTION 'Anon lacks required allowlisted settings column access';
  END IF;
  IF has_table_privilege('service_role','public.amora_global_settings','TRUNCATE')
     OR has_table_privilege('service_role','public.amora_global_settings','TRIGGER')
     OR has_table_privilege('service_role','public.amora_global_settings','REFERENCES') THEN
    RAISE EXCEPTION 'Service role retains prohibited settings table privileges';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname='public' AND c.relname='amora_public_feature_flags'
      AND c.relkind='v'
  ) THEN
    RAISE EXCEPTION 'Allowlisted public settings view was not created';
  END IF;
END
$acl$;

SET ROLE anon;
DO $anon_settings$
DECLARE v jsonb; n integer;
BEGIN
  v:=public.get_amora_public_settings();
  SELECT count(*) INTO n FROM jsonb_object_keys(v);
  IF n<>8 OR v ? 'secret_key' THEN
    RAISE EXCEPTION 'Public settings RPC exposed an unexpected key set: %',v;
  END IF;
  SELECT count(*) INTO n FROM public.amora_global_settings;
  IF n<>8 THEN RAISE EXCEPTION 'Anon direct settings read should see exactly 8 allowlisted rows, saw %',n; END IF;
END
$anon_settings$;
RESET ROLE;

SET ROLE authenticated;
SET request.jwt.claim.sub='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1';
DO $block_owner$
BEGIN
  IF NOT public.are_users_blocked(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1',
    'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2'
  ) THEN RAISE EXCEPTION 'Member participant could not check own block pair'; END IF;
  BEGIN
    PERFORM public.are_users_blocked(
      'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2',
      'cccccccc-cccc-4ccc-8ccc-ccccccccccc3'
    );
    RAISE EXCEPTION 'Non-participant unexpectedly checked another pair';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END
$block_owner$;
RESET ROLE;

SET ROLE anon;
DO $anon_block$
BEGIN
  BEGIN
    PERFORM public.are_users_blocked(
      'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1',
      'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2'
    );
    RAISE EXCEPTION 'Anon unexpectedly executed block helper';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END
$anon_block$;
RESET ROLE;
