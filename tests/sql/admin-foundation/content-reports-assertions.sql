\set ON_ERROR_STOP on

UPDATE public.amora_global_settings
SET setting_value=true
WHERE setting_key IN ('communities_enabled','group_dates_enabled','events_enabled','music_enabled');
UPDATE public.amora_global_settings
SET setting_value=false
WHERE setting_key='maintenance_mode';

INSERT INTO auth.users(id) VALUES ('00000000-0000-0000-0000-000000000006')
ON CONFLICT(id) DO NOTHING;
INSERT INTO public.profiles(id,username,display_name,visibility,is_discoverable) VALUES
 ('00000000-0000-0000-0000-000000000006','content_reporter','Content Reporter','public',true)
ON CONFLICT(id) DO UPDATE SET
 username=excluded.username,display_name=excluded.display_name,
 visibility=excluded.visibility,is_discoverable=excluded.is_discoverable;

INSERT INTO public.amora_admins(user_id)
VALUES ('00000000-0000-0000-0000-000000000005')
ON CONFLICT DO NOTHING;
INSERT INTO public.amora_admin_staff(user_id,staff_role,granted_by) VALUES
 ('00000000-0000-0000-0000-000000000002','moderator','00000000-0000-0000-0000-000000000005'),
 ('00000000-0000-0000-0000-000000000003','analyst','00000000-0000-0000-0000-000000000005')
ON CONFLICT(user_id) DO UPDATE SET staff_role=excluded.staff_role,granted_by=excluded.granted_by;

-- Creator opens a community; reporter joins and receives access to its posts.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000004',false);
SELECT public.create_amora_community('Nairobi Creatives','Photography & Art','A place for local artists and photographers.') AS community_id \gset
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
SELECT set_config('test.community_id', :'community_id', false);

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000006',false);
SELECT public.join_amora_community(current_setting('test.community_id')::uuid);
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000004',false);
SELECT public.create_amora_community_post(current_setting('test.community_id')::uuid,'A sample community post for moderation.') AS post_id \gset
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
SELECT set_config('test.post_id', :'post_id', false);

-- The reporter submits a community post report through the validating RPC.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000006',false);
SELECT public.submit_amora_content_report('community_post',current_setting('test.post_id')::uuid,'inappropriate_content','Reported post fixture.') AS community_report_id \gset
SELECT set_config('test.community_report_id', :'community_report_id', false);
DO $duplicate_report$
BEGIN
 BEGIN
  PERFORM public.submit_amora_content_report('community_post',current_setting('test.post_id')::uuid,'spam','Duplicate fixture.');
  RAISE EXCEPTION 'Duplicate content reports must be rejected';
 EXCEPTION WHEN unique_violation THEN NULL;
 END;
END
$duplicate_report$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Host creates a public event; the reporter can report the event host.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000004',false);
SELECT public.create_amora_event('Community meetup','Social & Coffee','Nairobi Venue',
 now()+interval '5 days','A public meetup for local members.',20) AS event_id \gset
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
SELECT set_config('test.event_id', :'event_id', false);

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000006',false);
SELECT public.submit_amora_content_report('event',current_setting('test.event_id')::uuid,'spam','Reported event fixture.') AS event_report_id \gset
SELECT set_config('test.event_report_id', :'event_report_id', false);
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Matched members can report a Group Date they were invited to.
INSERT INTO public.matches(user_a,user_b)
VALUES ('00000000-0000-0000-0000-000000000004','00000000-0000-0000-0000-000000000006')
ON CONFLICT DO NOTHING;
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000004',false);
SELECT public.create_amora_group_date('Group coffee','Nairobi Cafe',
 now()+interval '6 days','A small group meetup.',
 ARRAY['00000000-0000-0000-0000-000000000006'::uuid]) AS group_date_id \gset
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
SELECT set_config('test.group_date_id', :'group_date_id', false);

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000006',false);
SELECT public.submit_amora_content_report('group_date',current_setting('test.group_date_id')::uuid,'inappropriate_content','Reported group date fixture.') AS group_date_report_id \gset
SELECT set_config('test.group_date_report_id', :'group_date_report_id', false);
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- A public music share can also be reported by a discoverable member.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000004',false);
SELECT public.create_amora_music_share('Test track','Test artist','https://open.spotify.com/track/test','Sample music report.') AS music_share_id \gset
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;
SELECT set_config('test.music_share_id', :'music_share_id', false);

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000003',false);
SELECT public.submit_amora_content_report('music_share',current_setting('test.music_share_id')::uuid,'inappropriate_content','Reported music share fixture.') AS music_report_id \gset
SELECT set_config('test.music_report_id', :'music_report_id', false);
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Direct table writes cannot manufacture content targets; ordinary member reports remain compatible.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000006',false);
DO $direct_target$
BEGIN
 BEGIN
  INSERT INTO public.member_reports(reporter_id,reported_user_id,reason,details,target_type,target_id)
  VALUES(auth.uid(),'00000000-0000-0000-0000-000000000004','spam','Forged target','event',current_setting('test.event_id')::uuid);
  RAISE EXCEPTION 'Direct client content-report target writes must be rejected';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
END
$direct_target$;
INSERT INTO public.member_reports(reporter_id,reported_user_id,reason,details)
VALUES(auth.uid(),'00000000-0000-0000-0000-000000000004','spam','Ordinary member report remains supported.');
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- A block prevents reporting content that is no longer visible to the reporter.
INSERT INTO public.user_blocks(blocker_id,blocked_user_id)
VALUES ('00000000-0000-0000-0000-000000000006','00000000-0000-0000-0000-000000000004')
ON CONFLICT DO NOTHING;
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000006',false);
DO $blocked_report$
BEGIN
 BEGIN
  PERFORM public.submit_amora_content_report('event',current_setting('test.event_id')::uuid,'spam','Blocked content fixture.');
  RAISE EXCEPTION 'Blocked content must not be reportable from a hidden context';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
END
$blocked_report$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

-- Moderator can list and inspect content reports, then review one through the existing audit RPC.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $moderator_queue$
DECLARE v_count integer; v_content record;
BEGIN
 SELECT count(*) INTO v_count FROM public.admin_list_content_reports();
 IF v_count<>4 THEN RAISE EXCEPTION 'Moderator should see all four pending content reports'; END IF;
 SELECT * INTO v_content FROM public.admin_get_reported_content(current_setting('test.community_report_id')::uuid);
 IF v_content.target_type<>'community_post'
    OR v_content.content_title<>'Nairobi Creatives'
    OR v_content.content_body<>'A sample community post for moderation.' THEN
  RAISE EXCEPTION 'Moderator content detail RPC must return the reported community post';
 END IF;
END
$moderator_queue$;
SELECT public.admin_review_member_report(current_setting('test.community_report_id')::uuid,'resolved','Reviewed content report.');
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

DO $review_audit$
BEGIN
 IF NOT EXISTS (
  SELECT 1 FROM public.member_reports
  WHERE id=current_setting('test.community_report_id')::uuid AND status='resolved'
 ) THEN RAISE EXCEPTION 'Content report review must update the report status'; END IF;
 IF NOT EXISTS (
  SELECT 1 FROM public.member_report_reviews
  WHERE report_id=current_setting('test.community_report_id')::uuid
    AND reviewer_id='00000000-0000-0000-0000-000000000002'
    AND new_status='resolved'
 ) THEN RAISE EXCEPTION 'Content report review must write the private audit event'; END IF;
END
$review_audit$;

-- Analyst has no report permission; owner retains full access.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000003',false);
DO $analyst_denied$
BEGIN
 BEGIN
  PERFORM * FROM public.admin_list_content_reports();
  RAISE EXCEPTION 'Analyst must not access content reports';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
END
$analyst_denied$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.role','authenticated',false);
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000005',false);
DO $owner_access$
BEGIN
 IF (SELECT count(*) FROM public.admin_list_content_reports())<>3 THEN
  RAISE EXCEPTION 'Owner must retain content report access after a report is resolved';
 END IF;
END
$owner_access$;
RESET ROLE;
RESET request.jwt.claim.role;
RESET request.jwt.claim.sub;

SELECT 'content report moderation assertions passed' AS result;
