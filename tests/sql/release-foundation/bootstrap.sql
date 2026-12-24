\set ON_ERROR_STOP on
\i tests/sql/payment-migration/bootstrap.sql

-- Add the production columns that exist before the release migrations.
ALTER TABLE public.profiles
  ADD COLUMN visibility text NOT NULL DEFAULT 'public',
  ADD COLUMN is_discoverable boolean NOT NULL DEFAULT true;
ALTER TABLE public.member_reports ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT ON public.member_reports TO authenticated;
CREATE POLICY "Members can view reports they submitted"
ON public.member_reports FOR SELECT TO authenticated
USING (reporter_id=(SELECT auth.uid()));
CREATE POLICY "Members can submit reports about other users"
ON public.member_reports FOR INSERT TO authenticated
WITH CHECK (reporter_id=(SELECT auth.uid()) AND reporter_id<>reported_user_id);

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
GRANT SELECT, UPDATE ON public.profiles TO authenticated;
CREATE POLICY "Members can read public profiles"
ON public.profiles FOR SELECT TO authenticated USING (true);
CREATE POLICY "Members can update their own profile"
ON public.profiles FOR UPDATE TO authenticated
USING (id = (SELECT auth.uid()))
WITH CHECK (id = (SELECT auth.uid()));

ALTER TABLE public.moments
  ADD COLUMN created_at timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN media_path text;
GRANT SELECT ON public.moments TO authenticated;
CREATE POLICY "Members can view approved moments or their own"
ON public.moments FOR SELECT TO authenticated
USING (user_id = (SELECT auth.uid()) OR moderation_status = 'approved');

CREATE TABLE public.moment_likes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  moment_id uuid NOT NULL REFERENCES public.moments(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(moment_id,user_id)
);
ALTER TABLE public.moment_likes ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, DELETE ON public.moment_likes TO authenticated;
CREATE POLICY "Members can view likes on visible moments"
ON public.moment_likes FOR SELECT TO authenticated
USING (EXISTS (SELECT 1 FROM public.moments m WHERE m.id=moment_likes.moment_id));
CREATE POLICY "Members can like approved moments once"
ON public.moment_likes FOR INSERT TO authenticated
WITH CHECK (
  user_id=(SELECT auth.uid())
  AND EXISTS (SELECT 1 FROM public.moments m WHERE m.id=moment_likes.moment_id AND m.moderation_status='approved')
);
CREATE POLICY "Members can remove their own likes"
ON public.moment_likes FOR DELETE TO authenticated
USING (user_id=(SELECT auth.uid()));

CREATE TABLE public.moment_comments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  moment_id uuid NOT NULL REFERENCES public.moments(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  body text NOT NULL,
  moderation_status text NOT NULL DEFAULT 'pending',
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.moment_comments ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, DELETE ON public.moment_comments TO authenticated;
CREATE POLICY "Members can view approved comments or their own"
ON public.moment_comments FOR SELECT TO authenticated
USING (moderation_status='approved' OR user_id=(SELECT auth.uid()));
CREATE POLICY "Members can submit pending comments on approved moments"
ON public.moment_comments FOR INSERT TO authenticated
WITH CHECK (
  user_id=(SELECT auth.uid())
  AND moderation_status='pending'
  AND EXISTS (SELECT 1 FROM public.moments m WHERE m.id=moment_comments.moment_id AND m.moderation_status='approved')
);
CREATE POLICY "Members can delete their own comments"
ON public.moment_comments FOR DELETE TO authenticated
USING (user_id=(SELECT auth.uid()));

CREATE TABLE public.messages (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  conversation_id uuid NOT NULL,
  sender_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  body text NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.messages ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE ON public.messages TO authenticated;
CREATE POLICY "Matched members can send conversation messages"
ON public.messages FOR INSERT TO authenticated
WITH CHECK (sender_id=(SELECT auth.uid()));

CREATE TABLE public.profile_passes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  from_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  to_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(from_user_id,to_user_id),
  CHECK(from_user_id<>to_user_id)
);
ALTER TABLE public.profile_passes ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT ON public.profile_passes TO authenticated;
CREATE POLICY "Members can view their own passes"
ON public.profile_passes FOR SELECT TO authenticated
USING (from_user_id=(SELECT auth.uid()));
CREATE POLICY "Members can pass discoverable profiles"
ON public.profile_passes FOR INSERT TO authenticated
WITH CHECK (
  from_user_id=(SELECT auth.uid())
  AND EXISTS (SELECT 1 FROM public.profiles p WHERE p.id=profile_passes.to_user_id AND p.is_discoverable=true)
);

CREATE TABLE public.profile_likes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  from_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  to_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(from_user_id,to_user_id)
);
ALTER TABLE public.profile_likes ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT ON public.profile_likes TO authenticated;
REVOKE INSERT ON public.profile_likes FROM authenticated;
CREATE POLICY "Members can view likes involving themselves"
ON public.profile_likes FOR SELECT TO authenticated
USING (from_user_id=(SELECT auth.uid()) OR to_user_id=(SELECT auth.uid()));

CREATE TABLE public.profile_super_likes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  from_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  to_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(from_user_id,to_user_id),
  CHECK(from_user_id<>to_user_id)
);
ALTER TABLE public.profile_super_likes ENABLE ROW LEVEL SECURITY;
GRANT SELECT ON public.profile_super_likes TO authenticated;
CREATE POLICY "Members can view their own Super Likes"
ON public.profile_super_likes FOR SELECT TO authenticated
USING (from_user_id=(SELECT auth.uid()));

CREATE TABLE public.member_entitlement_usage (
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  action text NOT NULL,
  period_start date NOT NULL,
  used_count integer NOT NULL DEFAULT 0,
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY(user_id,action,period_start)
);

CREATE TABLE public.amora_profile_boosts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  starts_at timestamptz NOT NULL,
  ends_at timestamptz NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.amora_global_settings (
  setting_key text PRIMARY KEY,
  setting_value boolean NOT NULL,
  updated_by uuid NULL REFERENCES auth.users(id) ON DELETE SET NULL,
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.amora_global_settings ENABLE ROW LEVEL SECURITY;
GRANT ALL ON public.amora_global_settings TO service_role;
INSERT INTO public.amora_global_settings(setting_key,setting_value) VALUES
('discover_enabled',true),
('moments_enabled',true),
('communities_enabled',true),
('group_dates_enabled',true),
('events_enabled',true),
('music_enabled',true),
('premium_memberships_enabled',true),
('maintenance_mode',false);

-- Mirror the already-existing production invoker-secure public settings path.
GRANT SELECT (setting_key,setting_value) ON public.amora_global_settings TO anon,authenticated;
CREATE POLICY amora_public_settings_read ON public.amora_global_settings
  FOR SELECT TO anon,authenticated
  USING (setting_key IN (
    'discover_enabled','moments_enabled','communities_enabled','group_dates_enabled',
    'events_enabled','music_enabled','premium_memberships_enabled','maintenance_mode'
  ));
CREATE VIEW public.amora_public_feature_flags
WITH (security_invoker=true)
AS
SELECT setting_key,setting_value
FROM public.amora_global_settings
WHERE setting_key IN (
  'discover_enabled','moments_enabled','communities_enabled','group_dates_enabled',
  'events_enabled','music_enabled','premium_memberships_enabled','maintenance_mode'
);
REVOKE ALL ON public.amora_public_feature_flags FROM public;
GRANT SELECT ON public.amora_public_feature_flags TO anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION public.get_amora_public_settings()
RETURNS jsonb
LANGUAGE sql STABLE SECURITY INVOKER
SET search_path=''
AS $public_settings$
  SELECT jsonb_build_object(
    'discover_enabled',coalesce((SELECT setting_value FROM public.amora_public_feature_flags WHERE setting_key='discover_enabled'),true),
    'moments_enabled',coalesce((SELECT setting_value FROM public.amora_public_feature_flags WHERE setting_key='moments_enabled'),true),
    'communities_enabled',coalesce((SELECT setting_value FROM public.amora_public_feature_flags WHERE setting_key='communities_enabled'),true),
    'group_dates_enabled',coalesce((SELECT setting_value FROM public.amora_public_feature_flags WHERE setting_key='group_dates_enabled'),true),
    'events_enabled',coalesce((SELECT setting_value FROM public.amora_public_feature_flags WHERE setting_key='events_enabled'),true),
    'music_enabled',coalesce((SELECT setting_value FROM public.amora_public_feature_flags WHERE setting_key='music_enabled'),true),
    'premium_memberships_enabled',coalesce((SELECT setting_value FROM public.amora_public_feature_flags WHERE setting_key='premium_memberships_enabled'),true),
    'maintenance_mode',coalesce((SELECT setting_value FROM public.amora_public_feature_flags WHERE setting_key='maintenance_mode'),false)
  )
$public_settings$;
REVOKE ALL ON FUNCTION public.get_amora_public_settings() FROM public;
GRANT EXECUTE ON FUNCTION public.get_amora_public_settings() TO anon,authenticated,service_role;

CREATE TABLE public.membership_subscriptions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  plan text NOT NULL CHECK(plan IN ('plus','vip','premium')),
  status text NOT NULL DEFAULT 'active',
  current_period_start timestamptz NULL,
  current_period_end timestamptz NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.membership_subscriptions ENABLE ROW LEVEL SECURITY;
GRANT SELECT ON public.membership_subscriptions TO authenticated;
CREATE POLICY "Members can read their own subscription"
ON public.membership_subscriptions FOR SELECT TO authenticated
USING (user_id=(SELECT auth.uid()));

CREATE TABLE public.profile_skin_selections (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  skin_id text NOT NULL,
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.profile_skin_selections ENABLE ROW LEVEL SECURITY;
GRANT SELECT ON public.profile_skin_selections TO authenticated;
CREATE POLICY "Members can read their own skin selection"
ON public.profile_skin_selections FOR SELECT TO authenticated
USING (user_id=(SELECT auth.uid()));

CREATE OR REPLACE FUNCTION public.amora_current_membership_plan()
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $plan$
  SELECT coalesce((
    SELECT s.plan
    FROM public.membership_subscriptions s
    WHERE s.user_id=(SELECT auth.uid())
      AND s.status='active'
      AND (s.current_period_start IS NULL OR s.current_period_start<=now())
      AND (s.current_period_end IS NULL OR s.current_period_end>now())
    ORDER BY s.current_period_end DESC NULLS FIRST,s.created_at DESC
    LIMIT 1
  ),'free')
$plan$;
GRANT EXECUTE ON FUNCTION public.amora_current_membership_plan() TO authenticated;

CREATE TABLE public.matches (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_a uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  user_b uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  CONSTRAINT matches_distinct_users CHECK (user_a < user_b),
  CONSTRAINT matches_one_pair UNIQUE (user_a,user_b)
);
ALTER TABLE public.matches ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT ON public.matches TO authenticated;
CREATE POLICY "Members can view their own matches"
ON public.matches FOR SELECT TO authenticated
USING ((SELECT auth.uid())=user_a OR (SELECT auth.uid())=user_b);
CREATE POLICY "Mutual likes can create a match"
ON public.matches FOR INSERT TO authenticated
WITH CHECK (
  ((SELECT auth.uid())=user_a OR (SELECT auth.uid())=user_b)
  AND EXISTS (SELECT 1 FROM public.profile_likes l WHERE l.from_user_id=matches.user_a AND l.to_user_id=matches.user_b)
  AND EXISTS (SELECT 1 FROM public.profile_likes l WHERE l.from_user_id=matches.user_b AND l.to_user_id=matches.user_a)
);

CREATE TABLE public.conversations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  match_id uuid NOT NULL UNIQUE REFERENCES public.matches(id) ON DELETE CASCADE
);
ALTER TABLE public.conversations ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT ON public.conversations TO authenticated;
CREATE POLICY "Matched members can view their conversations"
ON public.conversations FOR SELECT TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.matches m WHERE m.id=conversations.match_id
    AND ((SELECT auth.uid())=m.user_a OR (SELECT auth.uid())=m.user_b)
));
CREATE POLICY "Matched members can create their conversations"
ON public.conversations FOR INSERT TO authenticated
WITH CHECK (EXISTS (
  SELECT 1 FROM public.matches m WHERE m.id=conversations.match_id
    AND ((SELECT auth.uid())=m.user_a OR (SELECT auth.uid())=m.user_b)
));
-- Mirrors the production block helper: only a participant can query their pair.
CREATE TABLE public.user_blocks (
  blocker_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  blocked_user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  PRIMARY KEY(blocker_id,blocked_user_id)
);
CREATE OR REPLACE FUNCTION public.are_users_blocked(user_one uuid,user_two uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
  select auth.uid() is not null
    and auth.uid() in (user_one,user_two)
    and exists (
      select 1 from public.user_blocks b
      where (b.blocker_id=user_one and b.blocked_user_id=user_two)
         or (b.blocker_id=user_two and b.blocked_user_id=user_one)
    );
$function$;
REVOKE ALL ON FUNCTION public.are_users_blocked(uuid,uuid) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.are_users_blocked(uuid,uuid) TO authenticated;
CREATE TABLE public.amora_speed_date_sessions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  participant_a uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  participant_b uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  status text NOT NULL,
  starts_at timestamptz NOT NULL,
  ends_at timestamptz NOT NULL
);

CREATE TABLE public.amora_communities (
  id uuid PRIMARY KEY,
  name text NOT NULL,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE public.amora_community_posts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  community_id uuid NOT NULL REFERENCES public.amora_communities(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  body text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE public.amora_group_dates (
  id uuid PRIMARY KEY,
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  status text NOT NULL DEFAULT 'planned',
  starts_at timestamptz NOT NULL,
  ends_at timestamptz NOT NULL
);
CREATE TABLE public.amora_events (
  id uuid PRIMARY KEY,
  title text NOT NULL,
  status text NOT NULL DEFAULT 'planned',
  starts_at timestamptz NOT NULL
);

CREATE TABLE public.amora_community_members (
  community_id uuid NOT NULL,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  joined_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY(community_id,user_id)
);
CREATE TABLE public.amora_group_date_members (
  group_date_id uuid NOT NULL,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  status text NOT NULL DEFAULT 'invited' CHECK(status IN ('invited','accepted','declined')),
  responded_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY(group_date_id,user_id)
);
CREATE TABLE public.amora_event_rsvps (
  event_id uuid NOT NULL,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  status text NOT NULL DEFAULT 'going' CHECK(status IN ('going','interested')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY(event_id,user_id)
);

CREATE TABLE public.amora_music_shares (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  title text NOT NULL,
  artist text NOT NULL,
  music_url text,
  note text,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.amora_communities ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.amora_community_posts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.amora_community_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.amora_group_dates ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.amora_group_date_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.amora_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.amora_event_rsvps ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.amora_music_shares ENABLE ROW LEVEL SECURITY;
GRANT SELECT ON public.amora_communities,public.amora_community_posts,public.amora_community_members,
  public.amora_group_dates,public.amora_group_date_members,public.amora_events,public.amora_event_rsvps,
  public.amora_music_shares TO authenticated;
CREATE POLICY "Members can view active communities" ON public.amora_communities
FOR SELECT TO authenticated USING(is_active);
CREATE POLICY "Community members can view posts" ON public.amora_community_posts
FOR SELECT TO authenticated USING(EXISTS(
  SELECT 1 FROM public.amora_community_members m
  WHERE m.community_id=amora_community_posts.community_id AND m.user_id=(SELECT auth.uid())
));
CREATE POLICY "Members can view own community memberships" ON public.amora_community_members
FOR SELECT TO authenticated USING(user_id=(SELECT auth.uid()));
CREATE POLICY "Members can view group dates they belong to" ON public.amora_group_dates
FOR SELECT TO authenticated USING(EXISTS(
  SELECT 1 FROM public.amora_group_date_members m
  WHERE m.group_date_id=amora_group_dates.id AND m.user_id=(SELECT auth.uid())
));
CREATE POLICY "Members can view own group date membership" ON public.amora_group_date_members
FOR SELECT TO authenticated USING(user_id=(SELECT auth.uid()));
CREATE POLICY "Authenticated members can view upcoming events" ON public.amora_events
FOR SELECT TO authenticated USING(status='planned' AND starts_at>now());
CREATE POLICY "Members can view their own event RSVPs" ON public.amora_event_rsvps
FOR SELECT TO authenticated USING(user_id=(SELECT auth.uid()));

CREATE POLICY "Members view music shares" ON public.amora_music_shares
FOR SELECT TO authenticated USING(EXISTS(
  SELECT 1 FROM public.profiles p
  WHERE p.id=amora_music_shares.user_id AND p.is_discoverable=true AND p.visibility IN ('public','members')
));

INSERT INTO auth.users(id) VALUES
('00000000-0000-0000-0000-000000000002'),
('00000000-0000-0000-0000-000000000003'),
('00000000-0000-0000-0000-000000000004'),
('00000000-0000-0000-0000-000000000005'),
('00000000-0000-0000-0000-000000000006');

INSERT INTO public.profiles(id,username,display_name) VALUES
('00000000-0000-0000-0000-000000000001','free_member','Free Member'),
('00000000-0000-0000-0000-000000000002','plus_member','Plus Member'),
('00000000-0000-0000-0000-000000000003','vip_member','VIP Member'),
('00000000-0000-0000-0000-000000000004','premium_member','Premium Member'),
('00000000-0000-0000-0000-000000000005','amora_admin','Amora Admin'),
('00000000-0000-0000-0000-000000000006','turn_peer','TURN Peer');

INSERT INTO public.amora_communities(id,name,is_active)
VALUES ('75000000-0000-0000-0000-000000000001','Fixture Community',true);
INSERT INTO public.amora_group_dates(id,created_by,status,starts_at,ends_at)
VALUES ('76000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','planned',now()+interval '1 hour',now()+interval '2 hours');
INSERT INTO public.amora_events(id,title,status,starts_at)
VALUES ('77000000-0000-0000-0000-000000000001','Fixture Event','planned',now()+interval '1 hour');
INSERT INTO public.amora_community_members(community_id,user_id) VALUES
('75000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001'),
('75000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000004');
INSERT INTO public.amora_community_posts(community_id,user_id,body)
VALUES ('75000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000004','Fixture community post');
INSERT INTO public.amora_group_date_members(group_date_id,user_id,status) VALUES
('76000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','accepted'),
('76000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000004','accepted');
INSERT INTO public.amora_event_rsvps(event_id,user_id,status) VALUES
('77000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','going'),
('77000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000004','going');

INSERT INTO public.amora_music_shares(user_id,title,artist) VALUES
('00000000-0000-0000-0000-000000000001','Own Fixture Track','Amora Test'),
('00000000-0000-0000-0000-000000000002','Other Fixture Track','Amora Test');

INSERT INTO public.membership_subscriptions(user_id,plan,status,current_period_start,current_period_end) VALUES
('00000000-0000-0000-0000-000000000002','plus','active',now()-interval '1 day',now()+interval '30 days'),
('00000000-0000-0000-0000-000000000003','vip','active',now()-interval '1 day',now()+interval '30 days'),
('00000000-0000-0000-0000-000000000004','premium','active',now()-interval '1 day',now()+interval '30 days');

-- The admin row is seeded only in this disposable test fixture.


-- Seed Moments before the expiry migration so the backfill is exercised.
INSERT INTO public.moments(id,user_id,moderation_status,created_at,media_path) VALUES
('50000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002','approved',now()-interval '48 hours','00000000-0000-0000-0000-000000000002/expired.jpg'),
('50000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000002','approved',now()-interval '1 hour','00000000-0000-0000-0000-000000000002/active.jpg');

INSERT INTO storage.objects(bucket_id,name,owner_id,owner) VALUES
('moments','00000000-0000-0000-0000-000000000002/expired.jpg','00000000-0000-0000-0000-000000000002',null),
('moments','00000000-0000-0000-0000-000000000002/active.jpg','00000000-0000-0000-0000-000000000002',null);

INSERT INTO public.moment_likes(moment_id,user_id) VALUES
('50000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002'),
('50000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000002');

INSERT INTO public.moment_comments(moment_id,user_id,body,moderation_status) VALUES
('50000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002','Expired comment','approved'),
('50000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000002','Active comment','approved');

CREATE TABLE public.notifications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL,
  match_id uuid NOT NULL,
  type text NOT NULL DEFAULT 'new_match',
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT notifications_type_check CHECK (type='new_match'),
  CONSTRAINT notifications_one_match_notice UNIQUE(user_id,match_id,type)
);
