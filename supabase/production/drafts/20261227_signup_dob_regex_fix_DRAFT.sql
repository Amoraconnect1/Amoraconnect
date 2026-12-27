-- DRAFT ONLY — do not apply to production until this patch has been
-- reviewed and the exact function has passed a production-shaped staging test.
--
-- Scope: replace only the currently deployed private.handle_new_amora_user()
-- function, preserving its current behavior and changing only the DOB regex.
-- This deliberately does NOT import the candidate's separate username-conflict
-- handling change or alter trigger definitions, ownership, or EXECUTE grants.

DO $preflight$
DECLARE
  v_function oid := pg_catalog.to_regprocedure('private.handle_new_amora_user()');
  v_postgres_oid oid;
BEGIN
  SELECT oid INTO v_postgres_oid FROM pg_catalog.pg_roles WHERE rolname = 'postgres';

  IF v_function IS NULL THEN
    RAISE EXCEPTION 'Expected private.handle_new_amora_user() is missing';
  END IF;

  IF v_postgres_oid IS NULL OR NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_proc p
    WHERE p.oid = v_function
      AND p.prosecdef
      AND p.proowner = v_postgres_oid
  ) THEN
    RAISE EXCEPTION 'Signup trigger function owner/security mode differs from reviewed production baseline';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_trigger t
    WHERE t.tgrelid = 'auth.users'::regclass
      AND t.tgname = 'on_auth_user_created_amora'
      AND t.tgfoid = v_function
      AND NOT t.tgisinternal
      AND t.tgenabled <> 'D'
      AND (t.tgtype & 1) = 1  -- FOR EACH ROW
      AND (t.tgtype & 2) = 0  -- AFTER, not BEFORE
      AND (t.tgtype & 4) = 4  -- INSERT
  ) THEN
    RAISE EXCEPTION 'Expected enabled AFTER INSERT row trigger is missing or differs from reviewed production baseline';
  END IF;

  IF position(E'\\\\d{4}-\\\\d{2}-\\\\d{2}' IN pg_catalog.pg_get_functiondef(v_function)) = 0 THEN
    RAISE EXCEPTION 'Live DOB regex no longer matches the reviewed defective pattern; stop and re-review';
  END IF;
END
$preflight$;

CREATE OR REPLACE FUNCTION private.handle_new_amora_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_username text;
  v_display_name text;
  v_dob date;
  v_dob_text text;
BEGIN
  v_username := lower(btrim(coalesce(new.raw_user_meta_data ->> 'username', '')));
  v_display_name := btrim(coalesce(new.raw_user_meta_data ->> 'display_name', ''));
  v_dob_text := btrim(coalesce(new.raw_user_meta_data ->> 'date_of_birth', ''));

  IF v_username !~ '^[a-z0-9_]{3,20}$' THEN
    RAISE EXCEPTION 'Choose a username of 3–20 characters using letters, numbers, or underscores.';
  END IF;

  IF char_length(v_display_name) < 1 OR char_length(v_display_name) > 40 THEN
    RAISE EXCEPTION 'Display name must be between 1 and 40 characters.';
  END IF;

  -- The only behavioral correction in this patch: match normal ISO dates.
  IF v_dob_text !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' THEN
    RAISE EXCEPTION 'Date of birth is required in YYYY-MM-DD format.';
  END IF;

  BEGIN
    v_dob := v_dob_text::date;
  EXCEPTION WHEN others THEN
    RAISE EXCEPTION 'Enter a valid date of birth.';
  END;

  IF v_dob > (current_date - interval '18 years')::date THEN
    RAISE EXCEPTION 'Amora is for adults aged 18 and over.';
  END IF;

  INSERT INTO public.profiles (id, username, display_name)
  VALUES (new.id, v_username, v_display_name);

  INSERT INTO public.private_user_details (user_id, date_of_birth)
  VALUES (new.id, v_dob);

  RETURN new;
END;
$function$;

DO $postflight$
DECLARE
  v_function oid := pg_catalog.to_regprocedure('private.handle_new_amora_user()');
  v_definition text;
BEGIN
  v_definition := pg_catalog.pg_get_functiondef(v_function);

  IF position('^[0-9]{4}-[0-9]{2}-[0-9]{2}$' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'Corrected ISO DOB regex was not installed';
  END IF;

  IF position(E'\\\\d{4}-\\\\d{2}-\\\\d{2}' IN v_definition) > 0 THEN
    RAISE EXCEPTION 'Defective double-backslash DOB regex remains';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_trigger t
    WHERE t.tgrelid = 'auth.users'::regclass
      AND t.tgname = 'on_auth_user_created_amora'
      AND t.tgfoid = v_function
      AND NOT t.tgisinternal
      AND t.tgenabled <> 'D'
      AND (t.tgtype & 1) = 1
      AND (t.tgtype & 2) = 0
      AND (t.tgtype & 4) = 4
  ) THEN
    RAISE EXCEPTION 'Signup trigger changed unexpectedly during function replacement';
  END IF;
END
$postflight$;

-- Required after staging application:
-- 1. Confirm a valid ISO DOB creates both profile rows.
-- 2. Confirm under-18 and impossible dates roll back the auth.users insert.
-- 3. Confirm malformed text is rejected.
-- 4. Confirm function owner, SECURITY DEFINER, empty search_path, trigger timing,
--    and direct EXECUTE isolation remain unchanged.
-- No live signup or payment test is part of this migration.
