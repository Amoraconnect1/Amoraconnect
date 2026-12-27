\set ON_ERROR_STOP on

INSERT INTO auth.users(id) VALUES
 ('00000000-0000-0000-0000-000000000002'),
 ('00000000-0000-0000-0000-000000000003'),
 ('00000000-0000-0000-0000-000000000004'),
 ('00000000-0000-0000-0000-000000000005')
ON CONFLICT(id) DO NOTHING;

INSERT INTO public.profiles(id,username,display_name,visibility,is_discoverable) VALUES
 ('00000000-0000-0000-0000-000000000002','community_owner','Community Owner','public',true),
 ('00000000-0000-0000-0000-000000000003','community_member','Community Member','public',true),
 ('00000000-0000-0000-0000-000000000004','blocked_creator','Blocked Creator','public',true),
 ('00000000-0000-0000-0000-000000000005','blocked_member','Blocked Member','public',true)
ON CONFLICT(id) DO UPDATE SET
 username=excluded.username,display_name=excluded.display_name,
 visibility=excluded.visibility,is_discoverable=excluded.is_discoverable;

-- One account blocks the community creator; another blocks an existing member.
INSERT INTO public.user_blocks(blocker_id,blocked_user_id) VALUES
 ('00000000-0000-0000-0000-000000000004','00000000-0000-0000-0000-000000000002'),
 ('00000000-0000-0000-0000-000000000005','00000000-0000-0000-0000-000000000003')
ON CONFLICT DO NOTHING;

-- Create a community; the creator is automatically a member.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
SELECT public.create_amora_community(
 'Nairobi Creatives','Photography & Art',
 'A place for local photographers and creative people to share ideas.'
) AS community_id \gset
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
SELECT set_config('test.community_id', :'community_id', false);

DO $seeded$
BEGIN
 IF (SELECT count(*) FROM public.amora_communities WHERE slug IN (
  'anime-movie-fans','music-lovers','travel-adventure','foodies-corner',
  'fitness-healthy-living','gaming-lounge','books-big-ideas','art-photography'
 ))<>8 THEN RAISE EXCEPTION 'Eight starter communities should be seeded'; END IF;
 IF NOT EXISTS (
  SELECT 1 FROM public.amora_community_members
  WHERE community_id=current_setting('test.community_id')::uuid
    AND user_id='00000000-0000-0000-0000-000000000002'
 ) THEN RAISE EXCEPTION 'Community creator must automatically join'; END IF;
END
$seeded$;

-- A normal member joins and posts.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000003',false);
SELECT public.join_amora_community(current_setting('test.community_id')::uuid);
SELECT public.create_amora_community_post(
 current_setting('test.community_id')::uuid,
 'Sharing my first photo walk from the weekend.'
) AS post_id \gset
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
SELECT set_config('test.post_id', :'post_id', false);

DO $community_notice$
BEGIN
 IF NOT EXISTS (
  SELECT 1 FROM public.notifications
  WHERE user_id='00000000-0000-0000-0000-000000000002'
    AND community_post_id=current_setting('test.post_id')::uuid
    AND type='community_post'
 ) THEN RAISE EXCEPTION 'New community post must notify other unblocked members'; END IF;
END
$community_notice$;

-- A blocked creator or a member blocked by someone already in the community cannot join.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000004',false);
DO $blocked_creator$
BEGIN
 BEGIN
  PERFORM public.join_amora_community(current_setting('test.community_id')::uuid);
  RAISE EXCEPTION 'Member blocked by community creator must not join';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
END
$blocked_creator$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000005',false);
DO $blocked_existing_member$
BEGIN
 BEGIN
  PERFORM public.join_amora_community(current_setting('test.community_id')::uuid);
  RAISE EXCEPTION 'Member blocked by an existing community member must not join';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
END
$blocked_existing_member$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Members can read community content; non-members cannot.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000003',false);
DO $member_reads$
BEGIN
 IF NOT EXISTS (
  SELECT 1 FROM public.amora_community_posts
  WHERE id=current_setting('test.post_id')::uuid
 ) THEN RAISE EXCEPTION 'Community member must read posts in joined community'; END IF;
 IF (SELECT member_count FROM public.get_amora_community_member_counts(ARRAY[current_setting('test.community_id')::uuid]) WHERE community_id=current_setting('test.community_id')::uuid)<>2 THEN
  RAISE EXCEPTION 'Member-count RPC should return the correct aggregate count';
 END IF;
END
$member_reads$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000004',false);
DO $non_member$
BEGIN
 IF (SELECT count(*) FROM public.amora_community_posts WHERE id=current_setting('test.post_id')::uuid)<>0 THEN
  RAISE EXCEPTION 'Non-member must not read community posts';
 END IF;
 BEGIN
  PERFORM public.create_amora_community_post(current_setting('test.community_id')::uuid,'This must be blocked.');
  RAISE EXCEPTION 'Non-member must not create a community post';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
END
$non_member$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- A block between members hides the blocked author's posts without exposing their identity.
INSERT INTO public.user_blocks(blocker_id,blocked_user_id)
VALUES ('00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000003')
ON CONFLICT DO NOTHING;

-- The blocked author can still post, but the blocked member must not receive a notice.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000003',false);
SELECT public.create_amora_community_post(
 current_setting('test.community_id')::uuid,
 'A later post after a block.'
) AS blocked_post_id \gset
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
SELECT set_config('test.blocked_post_id', :'blocked_post_id', false);
DO $blocked_notice$
BEGIN
 IF EXISTS (
  SELECT 1 FROM public.notifications
  WHERE user_id='00000000-0000-0000-0000-000000000002'
    AND community_post_id=current_setting('test.blocked_post_id')::uuid
    AND type='community_post'
 ) THEN RAISE EXCEPTION 'Blocked community members must not receive post notifications'; END IF;
END
$blocked_notice$;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $blocked_post$
BEGIN
 IF (SELECT count(*) FROM public.amora_community_posts WHERE id=current_setting('test.post_id')::uuid)<>0 THEN
  RAISE EXCEPTION 'Blocked author posts must be hidden from the other member';
 END IF;
END
$blocked_post$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Feature and maintenance gates block writes even if a member still has the page open.
UPDATE public.amora_global_settings SET setting_value=false WHERE setting_key='communities_enabled';
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $feature_gate$
BEGIN
 BEGIN
  PERFORM public.create_amora_community('Feature Off Group','Other','This community should not be created.');
  RAISE EXCEPTION 'Disabled Communities feature must reject writes';
 EXCEPTION WHEN object_not_in_prerequisite_state THEN NULL;
 END;
END
$feature_gate$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
UPDATE public.amora_global_settings SET setting_value=true WHERE setting_key='communities_enabled';

UPDATE public.amora_global_settings SET setting_value=true WHERE setting_key='maintenance_mode';
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $maintenance_gate$
BEGIN
 BEGIN
  PERFORM public.create_amora_community('Maintenance Group','Other','This community should not be created.');
  RAISE EXCEPTION 'Maintenance mode must reject community writes';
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
 IF has_table_privilege('authenticated','public.amora_communities','INSERT')
    OR has_table_privilege('authenticated','public.amora_community_members','DELETE')
    OR has_table_privilege('authenticated','public.amora_community_posts','INSERT')
    OR has_function_privilege('anon','public.create_amora_community(text,text,text)','EXECUTE')
    OR has_function_privilege('anon','public.create_amora_community_post(uuid,text)','EXECUTE') THEN
  RAISE EXCEPTION 'Communities direct-write or anonymous RPC privileges are too broad';
 END IF;
END
$acl$;

-- Member leaves; membership and post access are removed for that account.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000003',false);
SELECT public.leave_amora_community(current_setting('test.community_id')::uuid);
DO $left$
BEGIN
 IF EXISTS (
  SELECT 1 FROM public.amora_community_members
  WHERE community_id=current_setting('test.community_id')::uuid
    AND user_id=auth.uid()
 ) THEN RAISE EXCEPTION 'Leaving a community must remove the member row'; END IF;
 IF (SELECT count(*) FROM public.amora_community_posts WHERE id=current_setting('test.post_id')::uuid)<>0 THEN
  RAISE EXCEPTION 'Former member must not read posts after leaving';
 END IF;
END
$left$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
