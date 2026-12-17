-- AmoraConnect production final shared-table RLS reconciliation — DRAFT ONLY.
-- Definitions are aligned to the final development catalog/source migration chain
-- as of 2026-12-16. Apply only after schema, admin helpers, feature helpers,
-- incognito columns and the existing-routine reconciliation are installed.
-- Run actor-matrix tests on an isolated production-shaped clone first.

begin;

do $preflight$
begin
  if to_regclass('public.profiles') is null
     or to_regclass('public.profile_likes') is null
     or to_regclass('public.profile_passes') is null
     or to_regclass('public.messages') is null
     or to_regclass('public.moments') is null
     or to_regclass('public.moment_comments') is null
     or to_regclass('public.moment_likes') is null
     or to_regclass('public.membership_payments') is null
     or to_regclass('public.membership_subscriptions') is null
     or to_regclass('public.profile_skin_purchases') is null
     or to_regclass('public.notifications') is null
     or to_regclass('public.member_profile_gallery') is null
     or to_regclass('public.member_profile_public_details') is null
     or to_regclass('storage.objects') is null then
    raise exception 'One or more shared tables are missing';
  end if;
  if to_regclass('public.amora_speed_date_sessions') is null then
    raise exception 'Speed Dating session table is missing';
  end if;
  if to_regclass('realtime.messages') is null then
    raise exception 'Realtime messages relation is missing';
  end if;
  if to_regprocedure('public.is_amora_admin()') is null
     or to_regprocedure('public.is_amora_app_available()') is null
     or to_regprocedure('public.is_amora_feature_enabled(text)') is null
     or to_regprocedure('public.are_users_blocked(uuid,uuid)') is null
     or to_regprocedure('public.send_amora_like(uuid)') is null then
    raise exception 'One or more required authorization/member RPC helpers are missing';
  end if;
  if not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='profiles' and column_name='incognito_enabled'
  ) or not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='moments' and column_name='expires_at'
  ) then
    raise exception 'Incognito or Moment expiry foundation columns are missing';
  end if;
end;
$preflight$;

-- Payments and subscription rows: member self-read plus explicit admin read.
drop policy if exists "Members can read their own payments" on public.membership_payments;
drop policy if exists "Amora admins can read all membership payments" on public.membership_payments;
drop policy if exists "Members and admins can read membership payments" on public.membership_payments;
create policy "Members and admins can read membership payments"
on public.membership_payments for select to authenticated
using (public.is_amora_admin() or user_id=(select auth.uid()));

drop policy if exists "Members can read their own subscriptions" on public.membership_subscriptions;
drop policy if exists "Amora admins can read all membership subscriptions" on public.membership_subscriptions;
drop policy if exists "Members and admins can read membership subscriptions" on public.membership_subscriptions;
create policy "Members and admins can read membership subscriptions"
on public.membership_subscriptions for select to authenticated
using (public.is_amora_admin() or user_id=(select auth.uid()));

drop policy if exists "Users can view their own skin purchases" on public.profile_skin_purchases;
drop policy if exists "Amora admins can read all skin purchases" on public.profile_skin_purchases;
drop policy if exists "Members and admins can read skin purchases" on public.profile_skin_purchases;
create policy "Members and admins can read skin purchases"
on public.profile_skin_purchases for select to authenticated
using (public.is_amora_admin() or user_id=(select auth.uid()));

-- Profile visibility must have one canonical SELECT policy; old permissive
-- policies are removed so incognito, Discover and maintenance checks cannot
-- be bypassed by policy OR-combination.
drop policy if exists "Users can view discoverable member profiles" on public.profiles;
drop policy if exists "amora_feature_discover_profiles" on public.profiles;
drop policy if exists "amora_maintenance_gate" on public.profiles;
drop policy if exists "Members can read permitted profiles" on public.profiles;
create policy "Members can read permitted profiles"
on public.profiles for select to authenticated
using (
  id=(select auth.uid())
  or public.is_amora_admin()
  or (
    public.is_amora_app_available()
    and public.is_amora_feature_enabled('discover_enabled')
    and is_discoverable=true
    and visibility=any(array['public','members']::text[])
    and not public.are_users_blocked(profiles.id,(select auth.uid()))
    and (
      coalesce(incognito_enabled,false)=false
      or exists (
        select 1 from public.profile_likes l
        where l.from_user_id=profiles.id and l.to_user_id=(select auth.uid())
      )
      or exists (
        select 1 from public.matches m
        where (m.user_a=profiles.id and m.user_b=(select auth.uid()))
           or (m.user_b=profiles.id and m.user_a=(select auth.uid()))
      )
    )
  )
);

drop policy if exists "Users can update their own profile" on public.profiles;
drop policy if exists "Members can update own profile and admins can update profiles" on public.profiles;
create policy "Members can update own profile and admins can update profiles"
on public.profiles for update to authenticated
using (
  public.is_amora_app_available()
  and (id=(select auth.uid()) or public.is_amora_admin())
)
with check (
  public.is_amora_app_available()
  and (id=(select auth.uid()) or public.is_amora_admin())
);

-- Profile gallery rows may reference only objects in the member's own
-- private profile-media folder. Public URLs are derived by the app from the
-- authenticated Storage API, never supplied by a member.
drop policy if exists "Members add own gallery photos" on public.member_profile_gallery;
create policy "Members add own gallery photos"
on public.member_profile_gallery for insert to authenticated
with check (
  user_id=(select auth.uid())
  and split_part(storage_path,'/',1)=(select auth.uid())::text
  and position('/' in storage_path)>0
  and public_url is null
);

-- Private profile-media objects are readable by their owner and by members
-- who can see that profile row. The profiles RLS policy carries incognito,
-- discoverability, maintenance and two-way-block rules into Storage access.
drop policy if exists "Amora profile media read visible profiles" on storage.objects;
create policy "Amora profile media read visible profiles"
on storage.objects for select to authenticated
using (
  bucket_id='profile-media'
  and (
    (storage.foldername(name))[1]=(select auth.uid())::text
    or exists (
      select 1 from public.member_profile_gallery g
      where g.storage_path=storage.objects.name
    )
    or exists (
      select 1 from public.member_profile_public_details d
      where d.voice_intro_path=storage.objects.name
    )
  )
);

-- Voice-intro object paths must also belong to the profile owner.
drop policy if exists "Members insert own public profile details" on public.member_profile_public_details;
create policy "Members insert own public profile details"
on public.member_profile_public_details for insert to authenticated
with check (
  user_id=(select auth.uid())
  and (voice_intro_path is null or split_part(voice_intro_path,'/',1)=(select auth.uid())::text)
);
drop policy if exists "Members update own public profile details" on public.member_profile_public_details;
create policy "Members update own public profile details"
on public.member_profile_public_details for update to authenticated
using (user_id=(select auth.uid()))
with check (
  user_id=(select auth.uid())
  and (voice_intro_path is null or split_part(voice_intro_path,'/',1)=(select auth.uid())::text)
);

-- Like writes are RPC-only so daily quota, incognito, block and entitlement
-- checks cannot be bypassed by direct PostgREST inserts.
drop policy if exists "Members can like another profile once" on public.profile_likes;
drop policy if exists "Members can remove their own profile likes" on public.profile_likes;
revoke insert, delete on public.profile_likes from anon, authenticated;

-- Skin selection is RPC-only; retain member SELECT but remove direct writes.
revoke insert, update, delete on public.profile_skin_selections from anon, authenticated;

-- Messages are visible/sendable only to matched participants who have not
-- blocked one another. The sender identity is bound to auth.uid().
drop policy if exists "Matched members can read conversation messages" on public.messages;
create policy "Matched members can read conversation messages"
on public.messages for select to authenticated
using (
  exists (
    select 1 from public.conversations c
    join public.matches m on m.id=c.match_id
    where c.id=messages.conversation_id
      and ((select auth.uid())=m.user_a or (select auth.uid())=m.user_b)
      and not public.are_users_blocked(m.user_a,m.user_b)
  )
);

drop policy if exists "Matched members can send conversation messages" on public.messages;
create policy "Matched members can send conversation messages"
on public.messages for insert to authenticated
with check (
  sender_id=(select auth.uid())
  and exists (
    select 1 from public.conversations c
    join public.matches m on m.id=c.match_id
    where c.id=messages.conversation_id
      and ((select auth.uid())=m.user_a or (select auth.uid())=m.user_b)
      and not public.are_users_blocked(m.user_a,m.user_b)
  )
);

-- Direct pass upserts are part of the current client contract. Restrict them
-- to visible, non-incognito, unblocked profiles and the authenticated sender.
drop policy if exists "Members can pass discoverable profiles" on public.profile_passes;
drop policy if exists "Members can pass visible non-incognito profiles" on public.profile_passes;
create policy "Members can pass visible non-incognito profiles"
on public.profile_passes for insert to authenticated
with check (
  from_user_id=(select auth.uid())
  and from_user_id<>to_user_id
  and public.is_amora_app_available()
  and public.is_amora_feature_enabled('discover_enabled')
  and exists (
    select 1 from public.profiles p
    where p.id=profile_passes.to_user_id
      and p.is_discoverable=true
      and coalesce(p.incognito_enabled,false)=false
      and p.visibility=any(array['public','members']::text[])
  )
  and not public.are_users_blocked((select auth.uid()),profile_passes.to_user_id)
);

-- profile_passes intentionally remains SELECT/INSERT only, matching the
-- production grants and current release client (upsert with ignoreDuplicates).
-- Development currently has an unused pass-undo DELETE grant/policy; remove
-- both so this release does not expose an unimplemented capability.
drop policy if exists "Members can undo their own passes" on public.profile_passes;
revoke delete on public.profile_passes from anon, authenticated;

-- Comments and likes may be created only while the parent Moment is active.
drop policy if exists "Members can submit pending comments on approved moments" on public.moment_comments;
create policy "Members can submit pending comments on approved moments"
on public.moment_comments for insert to authenticated
with check (
  user_id=(select auth.uid())
  and moderation_status='pending'
  and exists (
    select 1 from public.moments m
    where m.id=moment_comments.moment_id
      and m.moderation_status='approved'
      and m.expires_at>now()
      and not public.are_users_blocked(m.user_id,(select auth.uid()))
  )
);

drop policy if exists "Members can like approved moments once" on public.moment_likes;
create policy "Members can like approved moments once"
on public.moment_likes for insert to authenticated
with check (
  user_id=(select auth.uid())
  and exists (
    select 1 from public.moments m
    where m.id=moment_likes.moment_id
      and m.moderation_status='approved'
      and m.expires_at>now()
      and not public.are_users_blocked(m.user_id,(select auth.uid()))
  )
);

-- Moments and related interactions must expire with their parent Moment.
drop policy if exists "Members can view approved moments or their own" on public.moments;
drop policy if exists "Members can view active approved moments or own active moments" on public.moments;
create policy "Members can view active approved moments or own active moments"
on public.moments for select to authenticated
using (
  expires_at>now()
  and (user_id=(select auth.uid()) or moderation_status='approved')
  and (
    user_id=(select auth.uid())
    or not public.are_users_blocked(user_id,(select auth.uid()))
  )
);

drop policy if exists "Members can view approved comments or their own" on public.moment_comments;
drop policy if exists "Members can view comments on active approved moments or own pen" on public.moment_comments;
create policy "Members can view comments on active approved moments or own pen"
on public.moment_comments for select to authenticated
using (
  (
    user_id=(select auth.uid())
    and moderation_status='pending'
    and exists (
      select 1 from public.moments m
      where m.id=moment_comments.moment_id
        and m.moderation_status='approved'
        and m.expires_at>now()
        and not public.are_users_blocked(m.user_id,(select auth.uid()))
    )
  )
  or (
    moderation_status='approved'
    and not public.are_users_blocked(moment_comments.user_id,(select auth.uid()))
    and exists (
      select 1 from public.moments m
      where m.id=moment_comments.moment_id
        and m.moderation_status='approved'
        and m.expires_at>now()
        and not public.are_users_blocked(m.user_id,(select auth.uid()))
    )
  )
);

drop policy if exists "Members can view likes on visible moments" on public.moment_likes;
drop policy if exists "Members can view likes on active moments" on public.moment_likes;
create policy "Members can view likes on active moments"
on public.moment_likes for select to authenticated
using (
  exists (
    select 1 from public.moments m
    where m.id=moment_likes.moment_id
      and m.expires_at>now()
      and not public.are_users_blocked(m.user_id,(select auth.uid()))
      and not public.are_users_blocked(moment_likes.user_id,(select auth.uid()))
  )
);

-- Speed Dating sessions and ephemeral signaling must stop across a two-way
-- block and when Discover/maintenance gates are disabled.
drop policy if exists "Speed date participants can read their sessions" on public.amora_speed_date_sessions;
create policy "Speed date participants can read their sessions"
on public.amora_speed_date_sessions for select to authenticated
using (
  ((select auth.uid()) = participant_a or (select auth.uid()) = participant_b)
  and public.is_amora_app_available()
  and public.is_amora_feature_enabled('discover_enabled')
  and not public.are_users_blocked(participant_a,participant_b)
);

drop policy if exists "Speed date participants can receive call signals" on realtime.messages;
create policy "Speed date participants can receive call signals"
on realtime.messages for select to authenticated
using (
  extension = 'broadcast'
  and split_part(realtime.topic(), ':', 1) = 'amora-speed-date'
  and public.is_amora_app_available()
  and public.is_amora_feature_enabled('discover_enabled')
  and exists (
    select 1 from public.amora_speed_date_sessions s
    where s.id::text = split_part(realtime.topic(), ':', 2)
      and ((select auth.uid()) = s.participant_a or (select auth.uid()) = s.participant_b)
      and s.status = 'active'
      and not public.are_users_blocked(s.participant_a,s.participant_b)
  )
);

drop policy if exists "Speed date participants can send call signals" on realtime.messages;
create policy "Speed date participants can send call signals"
on realtime.messages for insert to authenticated
with check (
  extension = 'broadcast'
  and split_part(realtime.topic(), ':', 1) = 'amora-speed-date'
  and public.is_amora_app_available()
  and public.is_amora_feature_enabled('discover_enabled')
  and exists (
    select 1 from public.amora_speed_date_sessions s
    where s.id::text = split_part(realtime.topic(), ':', 2)
      and ((select auth.uid()) = s.participant_a or (select auth.uid()) = s.participant_b)
      and s.status = 'active'
      and not public.are_users_blocked(s.participant_a,s.participant_b)
  )
);

-- Realtime topics are not protected by the public-table maintenance gate.
-- Reapply explicit participant/block checks plus the global app-availability gate.
drop policy if exists "Matched members can receive Amora call signals" on realtime.messages;
create policy "Matched members can receive Amora call signals"
on realtime.messages for select to authenticated
using (
  extension = 'broadcast'
  and split_part(realtime.topic(), ':', 1) = 'amora-call'
  and public.is_amora_app_available()
  and exists (
    select 1 from public.conversations c
    join public.matches m on m.id = c.match_id
    where c.id::text = split_part(realtime.topic(), ':', 2)
      and ((select auth.uid()) = m.user_a or (select auth.uid()) = m.user_b)
      and not public.are_users_blocked(m.user_a,m.user_b)
  )
);

drop policy if exists "Matched members can send Amora call signals" on realtime.messages;
create policy "Matched members can send Amora call signals"
on realtime.messages for insert to authenticated
with check (
  extension = 'broadcast'
  and split_part(realtime.topic(), ':', 1) = 'amora-call'
  and public.is_amora_app_available()
  and exists (
    select 1 from public.conversations c
    join public.matches m on m.id = c.match_id
    where c.id::text = split_part(realtime.topic(), ':', 2)
      and ((select auth.uid()) = m.user_a or (select auth.uid()) = m.user_b)
      and not public.are_users_blocked(m.user_a,m.user_b)
  )
);

drop policy if exists "Matched members can receive Amora typing signals" on realtime.messages;
create policy "Matched members can receive Amora typing signals"
on realtime.messages for select to authenticated
using (
  extension = 'broadcast'
  and split_part(realtime.topic(), ':', 1) = 'typing'
  and public.is_amora_app_available()
  and exists (
    select 1 from public.conversations c
    join public.matches m on m.id = c.match_id
    where c.id::text = split_part(realtime.topic(), ':', 2)
      and ((select auth.uid()) = m.user_a or (select auth.uid()) = m.user_b)
      and not public.are_users_blocked(m.user_a,m.user_b)
  )
);

drop policy if exists "Matched members can send Amora typing signals" on realtime.messages;
create policy "Matched members can send Amora typing signals"
on realtime.messages for insert to authenticated
with check (
  extension = 'broadcast'
  and split_part(realtime.topic(), ':', 1) = 'typing'
  and public.is_amora_app_available()
  and exists (
    select 1 from public.conversations c
    join public.matches m on m.id = c.match_id
    where c.id::text = split_part(realtime.topic(), ':', 2)
      and ((select auth.uid()) = m.user_a or (select auth.uid()) = m.user_b)
      and not public.are_users_blocked(m.user_a,m.user_b)
  )
);

drop policy if exists "Matched members can join Amora message update topics" on realtime.messages;
create policy "Matched members can join Amora message update topics"
on realtime.messages for select to authenticated
using (
  split_part(realtime.topic(), ':', 1) = 'messages'
  and public.is_amora_app_available()
  and exists (
    select 1 from public.conversations c
    join public.matches m on m.id = c.match_id
    where c.id::text = split_part(realtime.topic(), ':', 2)
      and ((select auth.uid()) = m.user_a or (select auth.uid()) = m.user_b)
      and not public.are_users_blocked(m.user_a,m.user_b)
  )
);

commit;

-- Members may only mark their own notifications read. Keep notification
-- metadata immutable to clients; the app writes only read_at.
revoke update on table public.notifications from anon, authenticated;
grant update (read_at) on table public.notifications to authenticated;
drop policy if exists "Users can mark their own notifications read" on public.notifications;
create policy "Users can mark their own notifications read"
on public.notifications for update to authenticated
using (user_id=(select auth.uid()))
with check (user_id=(select auth.uid()) and read_at is not null and read_at<=now());

-- Required staging tests:
-- owner/non-owner/admin profile reads and updates; incognito profile visibility;
-- Discover-off and maintenance behavior; RPC like quota and rejection of direct
-- profile_likes INSERT; matched/unmatched/blocked messaging; owner/admin payment
-- visibility; profile pass undo ownership; expired Moment/comment/like visibility.
