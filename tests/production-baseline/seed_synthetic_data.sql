-- Synthetic actors and representative legacy rows for production-catalog replay.
-- All identifiers/emails are test-only. Never import production member rows here.
INSERT INTO auth.users(id,email,raw_user_meta_data) VALUES
 ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1','baseline-owner@amora.test',
  '{"username":"amora_owner","display_name":"Baseline Owner","date_of_birth":"1990-01-01"}'::jsonb),
 ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2','baseline-member-b@amora.test',
  '{"username":"member_b","display_name":"Baseline Member B","date_of_birth":"1992-02-02"}'::jsonb),
 ('cccccccc-cccc-4ccc-8ccc-ccccccccccc3','baseline-member-c@amora.test',
  '{"username":"member_c","display_name":"Baseline Member C","date_of_birth":"1994-03-03"}'::jsonb);

INSERT INTO public.amora_global_settings(setting_key,setting_value,updated_by) VALUES
 ('discover_enabled',true,'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1'),
 ('moments_enabled',true,'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1'),
 ('communities_enabled',true,'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1'),
 ('group_dates_enabled',true,'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1'),
 ('events_enabled',true,'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1'),
 ('music_enabled',true,'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1'),
 ('premium_memberships_enabled',true,'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1'),
 ('maintenance_mode',false,'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1');

INSERT INTO public.membership_subscriptions(
  user_id,plan,status,current_period_start,current_period_end
) VALUES (
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1','plus','active',
  now()-interval '1 day',now()+interval '29 days'
);

INSERT INTO public.membership_payments(
  user_id,subscription_id,plan,amount_kes,currency,provider,reference,status,paid_at
)
SELECT
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1',s.id,'plus',299,'KES','paystack',
  'ci-baseline-plus-success','successful',now()-interval '1 day'
FROM public.membership_subscriptions s
WHERE s.user_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1';

INSERT INTO public.matches(id,user_a,user_b)
VALUES (
  'dddddddd-dddd-4ddd-8ddd-ddddddddddd1',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1',
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2'
);
INSERT INTO public.conversations(id,match_id)
VALUES (
  'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeee1',
  'dddddddd-dddd-4ddd-8ddd-ddddddddddd1'
);
INSERT INTO public.messages(conversation_id,sender_id,body,created_at)
VALUES (
  'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeee1',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1',
  'Synthetic baseline message',now()-interval '2 hours'
);

INSERT INTO public.moments(user_id,media_path,media_type,caption,moderation_status,created_at)
VALUES (
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2',
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2/baseline-moment.jpg',
  'image','Synthetic baseline Moment','approved',now()-interval '30 hours'
);
INSERT INTO public.moment_likes(moment_id,user_id)
SELECT id,'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1'
FROM public.moments
WHERE media_path='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2/baseline-moment.jpg';
INSERT INTO public.moment_comments(moment_id,user_id,content,moderation_status)
SELECT id,'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1','Synthetic baseline comment','approved'
FROM public.moments
WHERE media_path='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2/baseline-moment.jpg';

INSERT INTO public.member_reports(reporter_id,reported_user_id,reason,details)
VALUES (
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1',
  'cccccccc-cccc-4ccc-8ccc-ccccccccccc3',
  'spam','Synthetic report for migration and retention tests'
);

INSERT INTO storage.objects(bucket_id,name,owner_id,owner,metadata)
VALUES
 ('avatars','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1/avatar.jpg',
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1',
  '{"mimetype":"image/jpeg","size":1024}'::jsonb),
 ('moments','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2/baseline-moment.jpg',
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2',
  '{"mimetype":"image/jpeg","size":2048}'::jsonb);
