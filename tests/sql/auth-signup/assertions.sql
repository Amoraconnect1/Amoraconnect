\set ON_ERROR_STOP on
-- Valid adult signup should create both profile records.
insert into auth.users(id,raw_user_meta_data)
values (
  '00000000-0000-0000-0000-000000000001',
  jsonb_build_object(
    'username','amora_user',
    'display_name','Amora User',
    'date_of_birth',to_char((current_date - interval '25 years')::date,'YYYY-MM-DD')
  )
);

do $$
begin
  if not exists (select 1 from public.profiles where id='00000000-0000-0000-0000-000000000001' and username='amora_user') then
    raise exception 'Valid signup did not create profile';
  end if;
  if not exists (select 1 from public.private_user_details where user_id='00000000-0000-0000-0000-000000000001') then
    raise exception 'Valid signup did not create private DOB record';
  end if;
  if public.is_amora_username_available('amora_user') then
    raise exception 'Existing username reported available';
  end if;
  if not public.is_amora_username_available('unused_name') then
    raise exception 'Unused valid username reported unavailable';
  end if;
  if has_function_privilege('anon','public.is_amora_username_available(text)','EXECUTE') is false then
    raise exception 'Anon cannot call public username availability helper';
  end if;
  if has_function_privilege('authenticated','private.handle_new_amora_user()','EXECUTE') then
    raise exception 'Authenticated members must not execute private signup trigger function';
  end if;
end;
$$;

-- Each rejected signup must roll back the Auth row and any partial profile writes.
do $$
declare
  v_id uuid;
  v_failed boolean;
begin
  v_id := '00000000-0000-0000-0000-000000000002';
  v_failed := false;
  begin
    insert into auth.users(id,raw_user_meta_data)
    values (v_id,jsonb_build_object(
      'username','underage_user','display_name','Underage',
      'date_of_birth',to_char((current_date - interval '17 years')::date,'YYYY-MM-DD')
    ));
  exception when others then
    v_failed := position('adults aged 18' in sqlerrm) > 0;
  end;
  if not v_failed then raise exception 'Under-18 signup was not rejected with adult-only message'; end if;
  if exists (select 1 from auth.users where id=v_id)
     or exists (select 1 from public.profiles where id=v_id)
     or exists (select 1 from public.private_user_details where user_id=v_id) then
    raise exception 'Under-18 signup left partial rows';
  end if;

  v_id := '00000000-0000-0000-0000-000000000003';
  v_failed := false;
  begin
    insert into auth.users(id,raw_user_meta_data)
    values (v_id,jsonb_build_object(
      'username','invalid_dob','display_name','Invalid DOB','date_of_birth','2000-02-30'
    ));
  exception when others then
    v_failed := position('valid date of birth' in sqlerrm) > 0;
  end;
  if not v_failed then raise exception 'Invalid calendar date was not rejected'; end if;
  if exists (select 1 from auth.users where id=v_id)
     or exists (select 1 from public.profiles where id=v_id)
     or exists (select 1 from public.private_user_details where user_id=v_id) then
    raise exception 'Invalid DOB signup left partial rows';
  end if;

  v_id := '00000000-0000-0000-0000-000000000004';
  v_failed := false;
  begin
    insert into auth.users(id,raw_user_meta_data)
    values (v_id,jsonb_build_object(
      'username','AMORA_USER','display_name','Duplicate','date_of_birth',
      to_char((current_date - interval '30 years')::date,'YYYY-MM-DD')
    ));
  exception when unique_violation then
    v_failed := position('already taken' in sqlerrm) > 0;
  end;
  if not v_failed then raise exception 'Case-insensitive duplicate username did not return a clean conflict'; end if;
  if exists (select 1 from auth.users where id=v_id)
     or exists (select 1 from public.profiles where id=v_id)
     or exists (select 1 from public.private_user_details where user_id=v_id) then
    raise exception 'Duplicate username signup left partial rows';
  end if;
end;
$$;

-- The trigger must remain attached to the Auth users table and point to the
-- private function whose definition was replaced by the draft.
do $$
begin
  if not exists (
    select 1 from pg_trigger t
    join pg_class c on c.oid=t.tgrelid
    join pg_namespace n on n.oid=c.relnamespace
    join pg_proc p on p.oid=t.tgfoid
    where n.nspname='auth' and c.relname='users'
      and t.tgname='on_auth_user_created_amora'
      and not t.tgisinternal
      and p.oid='private.handle_new_amora_user()'::regprocedure
  ) then
    raise exception 'Auth signup trigger is missing or points to the wrong function';
  end if;
end;
$$;
