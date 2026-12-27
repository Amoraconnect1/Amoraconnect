\set ON_ERROR_STOP on

INSERT INTO auth.users(id) VALUES
 ('00000000-0000-0000-0000-000000000002'),
 ('00000000-0000-0000-0000-000000000003'),
 ('00000000-0000-0000-0000-000000000004'),
 ('00000000-0000-0000-0000-000000000005')
ON CONFLICT(id) DO NOTHING;

INSERT INTO public.profiles(id,username,display_name,visibility,is_discoverable) VALUES
 ('00000000-0000-0000-0000-000000000002','music_owner','Music Owner','public',true),
 ('00000000-0000-0000-0000-000000000003','music_member','Music Member','members',true),
 ('00000000-0000-0000-0000-000000000004','private_music','Private Music','private',false),
 ('00000000-0000-0000-0000-000000000005','blocked_music','Blocked Music','public',true)
ON CONFLICT(id) DO UPDATE SET
 username=excluded.username,display_name=excluded.display_name,
 visibility=excluded.visibility,is_discoverable=excluded.is_discoverable;

INSERT INTO public.user_blocks(blocker_id,blocked_user_id)
VALUES ('00000000-0000-0000-0000-000000000005','00000000-0000-0000-0000-000000000002')
ON CONFLICT DO NOTHING;

-- Member creates a link-only music share.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
SELECT public.create_amora_music_share(
 'Golden Hour','JVKE','https://open.spotify.com/track/golden-hour','On repeat lately.'
) AS share_id \gset
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
SELECT set_config('test.share_id', :'share_id', false);

-- A discoverable member can read the public share.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000003',false);
DO $discoverable$
BEGIN
 IF NOT EXISTS (
  SELECT 1 FROM public.amora_music_shares
  WHERE id=current_setting('test.share_id')::uuid
    AND title='Golden Hour' AND artist='JVKE'
 ) THEN RAISE EXCEPTION 'Discoverable members should see music shares'; END IF;
END
$discoverable$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- A private/non-discoverable author can create a share, but it is hidden from others.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000004',false);
SELECT public.create_amora_music_share('Private song','Private artist',null,null) AS private_share_id \gset
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
SELECT set_config('test.private_share_id', :'private_share_id', false);

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000003',false);
DO $private_profile$
BEGIN
 IF (SELECT count(*) FROM public.amora_music_shares WHERE id=current_setting('test.private_share_id')::uuid)<>0 THEN
  RAISE EXCEPTION 'Private/non-discoverable authors must not appear in Music Discovery';
 END IF;
END
$private_profile$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000005',false);
DO $blocked_profile$
BEGIN
 IF (SELECT count(*) FROM public.amora_music_shares WHERE id=current_setting('test.share_id')::uuid)<>0 THEN
  RAISE EXCEPTION 'Blocked members must not see music shares';
 END IF;
END
$blocked_profile$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Invalid HTTP links are rejected; only HTTPS URLs are accepted.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $https_only$
BEGIN
 BEGIN
  PERFORM public.create_amora_music_share('Unsafe link','Artist','http://music.example.com/song',null);
  RAISE EXCEPTION 'HTTP music links must be rejected';
 EXCEPTION WHEN invalid_parameter_value THEN NULL;
 END;
 BEGIN
  PERFORM public.create_amora_music_share('Untrusted host','Artist','https://fake.example.com/song',null);
  RAISE EXCEPTION 'Untrusted HTTPS hosts must be rejected';
 EXCEPTION WHEN invalid_parameter_value THEN NULL;
 END;
END
$https_only$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Only the owner can delete their share.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000003',false);
DO $not_owner$
BEGIN
 BEGIN
  PERFORM public.delete_amora_music_share(current_setting('test.share_id')::uuid);
  RAISE EXCEPTION 'A different member must not delete another music share';
 EXCEPTION WHEN no_data_found THEN NULL;
 END;
END
$not_owner$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
SELECT public.delete_amora_music_share(current_setting('test.share_id')::uuid);
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Feature and maintenance gates block writes.
UPDATE public.amora_global_settings SET setting_value=false WHERE setting_key='music_enabled';
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $feature_gate$
BEGIN
 BEGIN
  PERFORM public.create_amora_music_share('Feature off','Artist',null,null);
  RAISE EXCEPTION 'Disabled Music feature must reject writes';
 EXCEPTION WHEN object_not_in_prerequisite_state THEN NULL;
 END;
END
$feature_gate$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
UPDATE public.amora_global_settings SET setting_value=true WHERE setting_key='music_enabled';

UPDATE public.amora_global_settings SET setting_value=true WHERE setting_key='maintenance_mode';
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $maintenance_gate$
BEGIN
 BEGIN
  PERFORM public.create_amora_music_share('Maintenance','Artist',null,null);
  RAISE EXCEPTION 'Maintenance mode must reject music writes';
 EXCEPTION WHEN object_not_in_prerequisite_state THEN NULL;
 END;
END
$maintenance_gate$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
UPDATE public.amora_global_settings SET setting_value=false WHERE setting_key='maintenance_mode';

DO $acl$
BEGIN
 IF has_table_privilege('authenticated','public.amora_music_shares','INSERT')
    OR has_table_privilege('authenticated','public.amora_music_shares','DELETE')
    OR has_function_privilege('anon','public.create_amora_music_share(text,text,text,text)','EXECUTE')
    OR has_function_privilege('anon','public.delete_amora_music_share(uuid)','EXECUTE') THEN
  RAISE EXCEPTION 'Music direct-write or anonymous RPC privileges are too broad';
 END IF;
END
$acl$;
