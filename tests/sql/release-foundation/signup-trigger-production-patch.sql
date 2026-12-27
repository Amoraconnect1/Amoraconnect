DO $valid_signup$
DECLARE
  v_id uuid := '10000000-0000-0000-0000-000000000001';
BEGIN
  INSERT INTO auth.users(id, raw_user_meta_data)
  VALUES (v_id, jsonb_build_object('username','amora_valid_1','display_name','Valid Member','date_of_birth','2000-12-27'));

  IF NOT EXISTS (SELECT 1 FROM public.profiles WHERE id=v_id AND username='amora_valid_1') THEN
    RAISE EXCEPTION 'Valid ISO DOB did not create profile';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.private_user_details WHERE user_id=v_id AND date_of_birth=DATE '2000-12-27') THEN
    RAISE EXCEPTION 'Valid ISO DOB did not create private user details';
  END IF;
END
$valid_signup$;

DO $underage_signup$
DECLARE
  v_id uuid := '10000000-0000-0000-0000-000000000002';
  v_rejected boolean := false;
BEGIN
  BEGIN
    INSERT INTO auth.users(id, raw_user_meta_data)
    VALUES (v_id, jsonb_build_object('username','amora_underage','display_name','Underage','date_of_birth','2015-01-01'));
  EXCEPTION WHEN others THEN
    v_rejected := true;
  END;
  IF NOT v_rejected OR EXISTS (SELECT 1 FROM auth.users WHERE id=v_id) THEN
    RAISE EXCEPTION 'Under-18 signup was not rejected atomically';
  END IF;
END
$underage_signup$;

DO $malformed_signup$
DECLARE
  v_id uuid := '10000000-0000-0000-0000-000000000003';
  v_rejected boolean := false;
BEGIN
  BEGIN
    INSERT INTO auth.users(id, raw_user_meta_data)
    VALUES (v_id, jsonb_build_object('username','amora_bad_date','display_name','Bad Date','date_of_birth','not-a-date'));
  EXCEPTION WHEN others THEN
    v_rejected := true;
  END;
  IF NOT v_rejected OR EXISTS (SELECT 1 FROM auth.users WHERE id=v_id) THEN
    RAISE EXCEPTION 'Malformed DOB signup was not rejected atomically';
  END IF;
END
$malformed_signup$;

DO $impossible_signup$
DECLARE
  v_id uuid := '10000000-0000-0000-0000-000000000004';
  v_rejected boolean := false;
BEGIN
  BEGIN
    INSERT INTO auth.users(id, raw_user_meta_data)
    VALUES (v_id, jsonb_build_object('username','amora_bad_day','display_name','Impossible Date','date_of_birth','2000-02-31'));
  EXCEPTION WHEN others THEN
    v_rejected := true;
  END;
  IF NOT v_rejected OR EXISTS (SELECT 1 FROM auth.users WHERE id=v_id) THEN
    RAISE EXCEPTION 'Impossible calendar DOB signup was not rejected atomically';
  END IF;
END
$impossible_signup$;

DO $signup_security$
DECLARE
  v_function oid := 'private.handle_new_amora_user()'::regprocedure;
BEGIN
  IF NOT (SELECT prosecdef FROM pg_proc WHERE oid=v_function) THEN
    RAISE EXCEPTION 'Signup trigger function lost SECURITY DEFINER';
  END IF;
  IF (SELECT proowner FROM pg_proc WHERE oid=v_function) <> (SELECT oid FROM pg_roles WHERE rolname='postgres') THEN
    RAISE EXCEPTION 'Signup trigger function owner changed';
  END IF;
  IF has_function_privilege('anon',v_function,'EXECUTE')
     OR has_function_privilege('authenticated',v_function,'EXECUTE')
     OR has_function_privilege('service_role',v_function,'EXECUTE') THEN
    RAISE EXCEPTION 'Signup trigger function became directly executable by client/service roles';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid='auth.users'::regclass
      AND tgname='on_auth_user_created_amora'
      AND tgfoid=v_function
      AND tgenabled <> 'D'
      AND (tgtype & 1)=1 AND (tgtype & 2)=0 AND (tgtype & 4)=4
  ) THEN
    RAISE EXCEPTION 'Signup trigger timing or enablement changed';
  END IF;
END
$signup_security$;

-- Remove the test-only trigger so later feature fixtures can create synthetic auth users.
DROP TRIGGER on_auth_user_created_amora ON auth.users;

SELECT 'production signup DOB patch regression checks passed' AS result;
