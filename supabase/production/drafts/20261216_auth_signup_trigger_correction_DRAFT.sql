-- AmoraConnect production Auth signup correction — DRAFT ONLY.
-- Replaces the production Auth trigger function with the corrected source
-- version. Do not execute against production before disposable-account tests.

begin;

do $preflight$
begin
  if to_regclass('public.profiles') is null
     or to_regclass('public.private_user_details') is null then
    raise exception 'Missing profile/signup prerequisite tables';
  end if;
  if to_regclass('public.profiles_username_lower_unique') is null then
    raise exception 'Missing unique lower(username) index';
  end if;
  if to_regprocedure('private.handle_new_amora_user()') is null then
    raise exception 'Expected private.handle_new_amora_user()';
  end if;
  if not exists (
    select 1
    from pg_trigger t
    join pg_class c on c.oid=t.tgrelid
    join pg_namespace n on n.oid=c.relnamespace
    join pg_proc p on p.oid=t.tgfoid
    where n.nspname='auth' and c.relname='users'
      and t.tgname='on_auth_user_created_amora'
      and not t.tgisinternal
      and p.oid='private.handle_new_amora_user()'::regprocedure
  ) then
    raise exception 'Expected auth.users signup trigger is missing or points elsewhere';
  end if;
end;
$preflight$;

create or replace function public.is_amora_username_available(p_username text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select
    coalesce(p_username, '') ~ '^[A-Za-z0-9_]{3,20}$'
    and not exists (
      select 1
      from public.profiles p
      where lower(p.username) = lower(btrim(p_username))
    );
$function$;
revoke all on function public.is_amora_username_available(text) from public, anon, authenticated, service_role;
grant execute on function public.is_amora_username_available(text) to anon, authenticated;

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

alter function private.handle_new_amora_user() set search_path = '';
revoke all on function private.handle_new_amora_user() from public, anon, authenticated, service_role;

commit;

-- Disposable staging tests required:
-- valid adult DOB succeeds; under-18 DOB rejected; malformed/invalid calendar
-- DOB rejected; duplicate case-insensitive username returns a clean conflict;
-- profile and private_user_details rows are atomic; Auth trigger remains attached.
