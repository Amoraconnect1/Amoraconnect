-- Disposable Auth signup fixture. Contains no real identities or project secrets.
create schema if not exists auth;
create schema if not exists private;
create schema if not exists public;

do $roles$
begin
  if not exists (select 1 from pg_roles where rolname='anon') then create role anon nologin; end if;
  if not exists (select 1 from pg_roles where rolname='authenticated') then create role authenticated nologin; end if;
  if not exists (select 1 from pg_roles where rolname='service_role') then create role service_role nologin; end if;
end;
$roles$;

create table auth.users (
  id uuid primary key,
  raw_user_meta_data jsonb not null default '{}'::jsonb
);
create table public.profiles (
  id uuid primary key,
  username text not null,
  display_name text not null
);
create unique index profiles_username_lower_unique
  on public.profiles(lower(username));
create table public.private_user_details (
  user_id uuid primary key,
  date_of_birth date not null
);

create or replace function private.handle_new_amora_user()
returns trigger language plpgsql as $$
begin
  return new;
end;
$$;
create trigger on_auth_user_created_amora
after insert on auth.users
for each row execute function private.handle_new_amora_user();
