-- Reconstruct the verified production trigger baseline in disposable PostgreSQL.
ALTER TABLE auth.users ADD COLUMN raw_user_meta_data jsonb NOT NULL DEFAULT '{}'::jsonb;
CREATE SCHEMA private;
CREATE TABLE private.private_user_details (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  date_of_birth date NOT NULL
);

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

  IF v_dob_text !~ '^\\d{4}-\\d{2}-\\d{2}$' THEN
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

  INSERT INTO private.private_user_details (user_id, date_of_birth)
  VALUES (new.id, v_dob);

  RETURN new;
END;
$function$;

REVOKE ALL ON FUNCTION private.handle_new_amora_user() FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER on_auth_user_created_amora
AFTER INSERT ON auth.users
FOR EACH ROW EXECUTE FUNCTION private.handle_new_amora_user();
