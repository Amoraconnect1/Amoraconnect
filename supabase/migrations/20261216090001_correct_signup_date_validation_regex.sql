create or replace function private.handle_new_amora_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_username text;
  v_display_name text;
  v_dob date;
  v_dob_text text;
  v_constraint_name text;
begin
  v_username := lower(btrim(coalesce(new.raw_user_meta_data ->> 'username', '')));
  v_display_name := btrim(coalesce(new.raw_user_meta_data ->> 'display_name', ''));
  v_dob_text := btrim(coalesce(new.raw_user_meta_data ->> 'date_of_birth', ''));

  if v_username !~ '^[a-z0-9_]{3,20}$' then
    raise exception 'Choose a username of 3–20 characters using letters, numbers, or underscores.';
  end if;

  if char_length(v_display_name) < 1 or char_length(v_display_name) > 40 then
    raise exception 'Display name must be between 1 and 40 characters.';
  end if;

  if v_dob_text !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then
    raise exception 'Date of birth is required in YYYY-MM-DD format.';
  end if;

  begin
    v_dob := v_dob_text::date;
  exception when others then
    raise exception 'Enter a valid date of birth.';
  end;

  if v_dob > (current_date - interval '18 years')::date then
    raise exception 'Amora is for adults aged 18 and over.';
  end if;

  begin
    insert into public.profiles (id, username, display_name)
    values (new.id, v_username, v_display_name);
  exception when unique_violation then
    get stacked diagnostics v_constraint_name = constraint_name;
    if v_constraint_name = 'profiles_username_lower_unique' then
      raise exception using
        message = 'That username is already taken. Please choose another one.',
        errcode = '23505',
        constraint = 'profiles_username_lower_unique';
    end if;
    raise;
  end;

  insert into public.private_user_details (user_id, date_of_birth)
  values (new.id, v_dob);

  return new;
end;
$function$;
