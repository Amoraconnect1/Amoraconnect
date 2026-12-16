-- Disposable fixture for SECURITY DEFINER to invoker-safe settings/helper reconciliation.
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN BYPASSRLS;

CREATE SCHEMA auth;
CREATE SCHEMA private;
CREATE OR REPLACE FUNCTION auth.uid()
RETURNS uuid LANGUAGE sql STABLE
AS $$ SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
GRANT USAGE ON SCHEMA auth TO anon, authenticated, service_role;

CREATE TABLE public.user_blocks (
  blocker_id uuid NOT NULL,
  blocked_user_id uuid NOT NULL,
  PRIMARY KEY(blocker_id,blocked_user_id)
);
CREATE TABLE public.amora_global_settings (
  setting_key text PRIMARY KEY,
  setting_value boolean NOT NULL,
  updated_by uuid,
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK(setting_key IN (
    'discover_enabled','moments_enabled','communities_enabled',
    'group_dates_enabled','events_enabled','music_enabled',
    'premium_memberships_enabled','maintenance_mode','secret_key'
  ))
);
ALTER TABLE public.amora_global_settings ENABLE ROW LEVEL SECURITY;

INSERT INTO public.user_blocks(blocker_id,blocked_user_id)
VALUES ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2');
INSERT INTO public.amora_global_settings(setting_key,setting_value) VALUES
 ('discover_enabled',true),('moments_enabled',true),('communities_enabled',true),
 ('group_dates_enabled',true),('events_enabled',true),('music_enabled',true),
 ('premium_memberships_enabled',true),('maintenance_mode',false),('secret_key',true);

-- Legacy production function signatures and grants before reconciliation.
CREATE OR REPLACE FUNCTION public.are_users_blocked(user_one uuid,user_two uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $function$
  select auth.uid() is not null
    and auth.uid() in (user_one,user_two)
    and exists (
      select 1 from public.user_blocks b
      where (b.blocker_id=user_one and b.blocked_user_id=user_two)
         or (b.blocker_id=user_two and b.blocked_user_id=user_one)
    );
$function$;
GRANT EXECUTE ON FUNCTION public.are_users_blocked(uuid,uuid) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.get_amora_public_settings()
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $function$
 select jsonb_build_object(
  'discover_enabled',coalesce((select setting_value from public.amora_global_settings where setting_key='discover_enabled'),true),
  'moments_enabled',coalesce((select setting_value from public.amora_global_settings where setting_key='moments_enabled'),true),
  'communities_enabled',coalesce((select setting_value from public.amora_global_settings where setting_key='communities_enabled'),true),
  'group_dates_enabled',coalesce((select setting_value from public.amora_global_settings where setting_key='group_dates_enabled'),true),
  'events_enabled',coalesce((select setting_value from public.amora_global_settings where setting_key='events_enabled'),true),
  'music_enabled',coalesce((select setting_value from public.amora_global_settings where setting_key='music_enabled'),true),
  'premium_memberships_enabled',coalesce((select setting_value from public.amora_global_settings where setting_key='premium_memberships_enabled'),true),
  'maintenance_mode',coalesce((select setting_value from public.amora_global_settings where setting_key='maintenance_mode'),false)
 );
$function$;
GRANT EXECUTE ON FUNCTION public.get_amora_public_settings() TO anon, authenticated, service_role;
