\set ON_ERROR_STOP on

-- Exercise the exact corrected auth.users trigger function extracted from
-- candidate bundle 07. The valid ISO date must create both profile rows.
CREATE TRIGGER on_auth_user_created_amora
AFTER INSERT ON auth.users
FOR EACH ROW EXECUTE FUNCTION private.handle_new_amora_user();

INSERT INTO auth.users(id,raw_user_meta_data)
VALUES (
  '90000000-0000-0000-0000-000000000001',
  jsonb_build_object(
    'username','signup_regression_ok',
    'display_name','Signup Regression',
    'date_of_birth','2000-12-27'
  )
);

DO $valid_signup$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id='90000000-0000-0000-0000-000000000001'
      AND username='signup_regression_ok'
      AND display_name='Signup Regression'
  ) THEN
    RAISE EXCEPTION 'A valid ISO date must create the signup profile';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.private_user_details
    WHERE user_id='90000000-0000-0000-0000-000000000001'
      AND date_of_birth='2000-12-27'::date
  ) THEN
    RAISE EXCEPTION 'A valid ISO date must be stored in private user details';
  END IF;
END
$valid_signup$;

-- A self-declared under-18 date must still be rejected by the server trigger.
DO $underage_signup$
DECLARE v_rejected boolean := false;
BEGIN
  BEGIN
    INSERT INTO auth.users(id,raw_user_meta_data)
    VALUES (
      '90000000-0000-0000-0000-000000000002',
      jsonb_build_object(
        'username','signup_regression_minor',
        'display_name','Underage Regression',
        'date_of_birth','2015-01-01'
      )
    );
  EXCEPTION WHEN raise_exception THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'An under-18 signup must be rejected';
  END IF;
  IF EXISTS (
    SELECT 1 FROM auth.users
    WHERE id='90000000-0000-0000-0000-000000000002'
  ) THEN
    RAISE EXCEPTION 'Rejected underage signup must not persist an Auth user';
  END IF;
END
$underage_signup$;

-- Malformed date strings must be rejected before date casting.
DO $malformed_signup$
DECLARE v_rejected boolean := false;
BEGIN
  BEGIN
    INSERT INTO auth.users(id,raw_user_meta_data)
    VALUES (
      '90000000-0000-0000-0000-000000000003',
      jsonb_build_object(
        'username','signup_regression_bad',
        'display_name','Malformed Regression',
        'date_of_birth','not-a-date'
      )
    );
  EXCEPTION WHEN raise_exception THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'Malformed signup date must be rejected';
  END IF;
END
$malformed_signup$;

-- Remove the auth.users trigger from the disposable fixture after its focused
-- signup assertions so unrelated synthetic users in later tests need no metadata.
DROP TRIGGER on_auth_user_created_amora ON auth.users;

SELECT 'signup trigger ISO date and age-gate assertions passed' AS result;
