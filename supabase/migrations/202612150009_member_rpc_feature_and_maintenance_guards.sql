-- Add server-side maintenance checks to every member-callable PL/pgSQL SECURITY DEFINER
-- function and feature-specific checks to community, event, group-date and music operations.
begin;
CREATE OR REPLACE FUNCTION public.activate_amora_profile_boost()
 RETURNS timestamp with time zone
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_user uuid := (select auth.uid());
  v_plan text;
  v_limit integer;
  v_used integer;
  v_ends timestamptz;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
begin
  if v_user is null then raise exception 'Please log in first.'; end if;
  perform pg_advisory_xact_lock(hashtextextended(v_user::text, 0));
  select max(ends_at) into v_ends from public.amora_profile_boosts
  where user_id = v_user and ends_at > now();
  if v_ends is not null then
    raise exception 'Your profile is already boosted until %.', to_char(v_ends at time zone 'UTC','YYYY-MM-DD HH24:MI') || ' UTC';
  end if;
  v_plan := public.amora_current_membership_plan();
  v_limit := case v_plan when 'vip' then 1 when 'premium' then 4 else 0 end;
  if v_limit = 0 then raise exception 'Profile Boosts are included with VIP and Premium memberships.'; end if;
  select count(*)::integer into v_used from public.amora_profile_boosts
  where user_id = v_user and created_at >= date_trunc('month', now() at time zone 'utc') at time zone 'utc';
  if v_used >= v_limit then
    raise exception 'You have used all your Profile Boosts for this month.';
  end if;
  insert into public.amora_profile_boosts(user_id,starts_at,ends_at)
  values (v_user,now(),now() + interval '30 minutes')
  returning ends_at into v_ends;
  return v_ends;
end;
$function$


CREATE OR REPLACE FUNCTION public.cancel_amora_event(p_event_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
begin
  if auth.uid() is null then raise exception 'Sign in first.'; end if;
  update public.amora_events
  set status='cancelled',updated_at=now()
  where id=p_event_id and host_user_id=auth.uid()
    and status='planned' and starts_at>now();
  if not found then raise exception 'You cannot cancel this event.'; end if;
end;
$function$


CREATE OR REPLACE FUNCTION public.cancel_amora_group_date(p_group_date_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
begin
  if auth.uid() is null then raise exception 'Sign in first.'; end if;
  update public.amora_group_dates
  set status = 'cancelled'
  where id = p_group_date_id and host_user_id = auth.uid() and status = 'planned' and starts_at > now();
  if not found then raise exception 'You cannot cancel this group date.'; end if;
end;
$function$


CREATE OR REPLACE FUNCTION public.create_amora_community(p_name text, p_topic text, p_description text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare v_user uuid:=auth.uid(); v_id uuid; v_slug text; v_base text;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_admin() and not public.is_amora_feature_enabled('communities_enabled') then
    raise exception 'This Amora feature is temporarily unavailable.' using errcode='55000';
  end if;
begin
  if v_user is null then raise exception 'Sign in to create a community.'; end if;
  if char_length(trim(coalesce(p_name,''))) not between 3 and 60 then raise exception 'Community name must be 3–60 characters.'; end if;
  if char_length(trim(coalesce(p_description,''))) not between 10 and 300 then raise exception 'Description must be 10–300 characters.'; end if;
  if p_topic not in ('Music','Movies & Anime','Food & Cooking','Travel','Fitness & Wellness','Books & Learning','Gaming','Photography & Art','Faith & Values','Other') then raise exception 'Choose a valid community topic.'; end if;
  v_base:=trim(both '-' from regexp_replace(lower(trim(p_name)),'[^a-z0-9]+','-','g'));
  if char_length(v_base)<2 then raise exception 'Choose a community name with letters or numbers.'; end if;
  v_slug:=left(v_base,48)||'-'||substr(replace(gen_random_uuid()::text,'-',''),1,8);
  insert into public.amora_communities(name,slug,topic,description,created_by)
  values(trim(p_name),v_slug,p_topic,trim(p_description),v_user) returning id into v_id;
  insert into public.amora_community_members(community_id,user_id) values(v_id,v_user);
  return v_id;
end; $function$


CREATE OR REPLACE FUNCTION public.create_amora_community_post(p_community_id uuid, p_body text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare v_id uuid;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_admin() and not public.is_amora_feature_enabled('communities_enabled') then
    raise exception 'This Amora feature is temporarily unavailable.' using errcode='55000';
  end if;
begin
  if auth.uid() is null then raise exception 'Sign in first.'; end if;
  if char_length(trim(coalesce(p_body,''))) not between 1 and 1000 then raise exception 'Post must be 1–1000 characters.'; end if;
  if not exists(select 1 from public.amora_community_members where community_id=p_community_id and user_id=auth.uid()) then raise exception 'Join this community before posting.'; end if;
  insert into public.amora_community_posts(community_id,user_id,body) values(p_community_id,auth.uid(),trim(p_body)) returning id into v_id;
  return v_id;
end; $function$


CREATE OR REPLACE FUNCTION public.create_amora_event(p_title text, p_category text, p_venue text, p_starts_at timestamp with time zone, p_description text, p_capacity integer DEFAULT NULL::integer)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_user uuid := auth.uid();
  v_event_id uuid;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_admin() and not public.is_amora_feature_enabled('events_enabled') then
    raise exception 'This Amora feature is temporarily unavailable.' using errcode='55000';
  end if;
begin
  if v_user is null then raise exception 'Sign in to host an event.'; end if;
  if char_length(trim(coalesce(p_title,''))) not between 3 and 80 then
    raise exception 'Event name must be 3–80 characters.';
  end if;
  if p_category not in ('Social & Coffee','Food & Dining','Outdoor & Adventure','Sports & Fitness','Music & Entertainment','Arts & Culture','Learning & Networking','Other') then
    raise exception 'Choose a valid event category.';
  end if;
  if char_length(trim(coalesce(p_venue,''))) not between 3 and 180 then
    raise exception 'Enter a public venue or meeting point.';
  end if;
  if p_starts_at is null or p_starts_at <= now() or p_starts_at > now() + interval '365 days' then
    raise exception 'Choose an event date within the next year.';
  end if;
  if char_length(trim(coalesce(p_description,''))) not between 5 and 600 then
    raise exception 'Event details must be 5–600 characters.';
  end if;
  if p_capacity is not null and p_capacity not between 2 and 200 then
    raise exception 'Capacity must be between 2 and 200, or left blank.';
  end if;

  insert into public.amora_events(host_user_id,title,category,venue,starts_at,description,capacity)
  values(v_user,trim(p_title),p_category,trim(p_venue),p_starts_at,trim(p_description),p_capacity)
  returning id into v_event_id;

  -- The host occupies one attendee place automatically.
  insert into public.amora_event_rsvps(event_id,user_id,status)
  values(v_event_id,v_user,'going');
  return v_event_id;
end;
$function$


CREATE OR REPLACE FUNCTION public.create_amora_group_date(p_title text, p_venue text, p_starts_at timestamp with time zone, p_description text, p_invitee_ids uuid[])
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_user uuid := auth.uid();
  v_date_id uuid;
  v_invitee uuid;
  v_unique_ids uuid[];
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_admin() and not public.is_amora_feature_enabled('group_dates_enabled') then
    raise exception 'This Amora feature is temporarily unavailable.' using errcode='55000';
  end if;
begin
  if v_user is null then raise exception 'Sign in to create a group date.'; end if;
  if char_length(trim(coalesce(p_title,''))) not between 2 and 80 then raise exception 'Enter a date name between 2 and 80 characters.'; end if;
  if char_length(trim(coalesce(p_venue,''))) not between 2 and 160 then raise exception 'Enter a venue between 2 and 160 characters.'; end if;
  if p_starts_at <= now() or p_starts_at > now() + interval '90 days' then raise exception 'Choose a date within the next 90 days.'; end if;
  if char_length(coalesce(p_description,'')) > 500 then raise exception 'Details must be 500 characters or fewer.'; end if;
  select array_agg(distinct x) into v_unique_ids from unnest(coalesce(p_invitee_ids,'{}'::uuid[])) x where x is not null and x <> v_user;
  if coalesce(cardinality(v_unique_ids),0) not between 1 and 5 then raise exception 'Invite between 1 and 5 matches.'; end if;

  foreach v_invitee in array v_unique_ids loop
    if not exists (
      select 1 from public.matches m
      where (m.user_a = v_user and m.user_b = v_invitee)
         or (m.user_b = v_user and m.user_a = v_invitee)
    ) then raise exception 'You can only invite people you have matched with.'; end if;
    if exists (
      select 1 from public.user_blocks b
      where (b.blocker_id = v_user and b.blocked_user_id = v_invitee)
         or (b.blocker_id = v_invitee and b.blocked_user_id = v_user)
    ) then raise exception 'A blocked member cannot be invited.'; end if;
  end loop;

  insert into public.amora_group_dates(host_user_id,title,venue,starts_at,description)
  values(v_user,trim(p_title),trim(p_venue),p_starts_at,trim(coalesce(p_description,'')))
  returning id into v_date_id;

  insert into public.amora_group_date_members(group_date_id,user_id,status)
  values(v_date_id,v_user,'accepted');
  insert into public.amora_group_date_members(group_date_id,user_id,status)
  select v_date_id,x,'invited' from unnest(v_unique_ids) x;
  return v_date_id;
end;
$function$


CREATE OR REPLACE FUNCTION public.create_amora_music_share(p_title text, p_artist text, p_music_url text DEFAULT NULL::text, p_note text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_id uuid;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_admin() and not public.is_amora_feature_enabled('music_enabled') then
    raise exception 'This Amora feature is temporarily unavailable.' using errcode='55000';
  end if;
begin
 if (select auth.uid()) is null then raise exception 'Sign in to share music.'; end if;
 if char_length(trim(coalesce(p_title,''))) not between 1 and 100 then raise exception 'Song title must be 1–100 characters.'; end if;
 if char_length(trim(coalesce(p_artist,''))) not between 1 and 100 then raise exception 'Artist name must be 1–100 characters.'; end if;
 if p_music_url is not null and (char_length(p_music_url)>500 or p_music_url !~ '^https://') then raise exception 'Use a valid HTTPS music link.'; end if;
 if p_note is not null and char_length(p_note)>240 then raise exception 'Your note is too long.'; end if;
 insert into public.amora_music_shares(user_id,title,artist,music_url,note)
 values((select auth.uid()),trim(p_title),trim(p_artist),nullif(trim(p_music_url),''),nullif(trim(p_note),'')) returning id into v_id;
 return v_id;
end;$function$


CREATE OR REPLACE FUNCTION public.delete_amora_music_share(p_share_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
begin
 delete from public.amora_music_shares where id=p_share_id and user_id=(select auth.uid());
 if not found then raise exception 'Song share not found.'; end if;
end;$function$


CREATE OR REPLACE FUNCTION public.get_amora_entitlement_status()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_user uuid := (select auth.uid());
  v_plan text;
  v_likes_limit integer;
  v_super_limit integer;
  v_undo_limit integer;
  v_boost_limit integer;
  v_likes_used integer;
  v_super_used integer;
  v_undo_used integer;
  v_boost_used integer;
  v_boost_until timestamptz;
  v_today date := (now() at time zone 'utc')::date;
  v_month date := date_trunc('month', now() at time zone 'utc')::date;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
begin
  if v_user is null then raise exception 'Please log in to view membership benefits.'; end if;
  v_plan := public.amora_current_membership_plan();
  v_likes_limit := case v_plan when 'plus' then 100 when 'vip' then 200 when 'premium' then null else 25 end;
  v_super_limit := case v_plan when 'plus' then 3 when 'vip' then 5 when 'premium' then 10 else 1 end;
  v_undo_limit := case v_plan when 'plus' then 5 when 'vip' then 10 when 'premium' then null else 1 end;
  v_boost_limit := case v_plan when 'vip' then 1 when 'premium' then 4 else 0 end;

  select count(*)::integer into v_likes_used
  from public.profile_likes l
  where l.from_user_id = v_user and l.created_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc';

  select count(*)::integer into v_super_used
  from public.profile_super_likes s
  where s.from_user_id = v_user and s.created_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc';

  select coalesce(u.used_count,0) into v_undo_used
  from public.member_entitlement_usage u
  where u.user_id = v_user and u.action = 'undo_pass' and u.period_start = v_today;
  v_undo_used := coalesce(v_undo_used,0);

  select count(*)::integer into v_boost_used
  from public.amora_profile_boosts b
  where b.user_id = v_user and b.created_at >= date_trunc('month', now() at time zone 'utc') at time zone 'utc';

  select max(b.ends_at) into v_boost_until
  from public.amora_profile_boosts b
  where b.user_id = v_user and b.ends_at > now();

  return jsonb_build_object(
    'plan', v_plan,
    'daily_likes_limit', v_likes_limit,
    'daily_likes_used', coalesce(v_likes_used,0),
    'daily_super_likes_limit', v_super_limit,
    'daily_super_likes_used', coalesce(v_super_used,0),
    'daily_undo_limit', v_undo_limit,
    'daily_undo_used', v_undo_used,
    'monthly_boost_limit', v_boost_limit,
    'monthly_boost_used', coalesce(v_boost_used,0),
    'boost_active_until', v_boost_until,
    'resets_at_utc', (date_trunc('day', now() at time zone 'utc') + interval '1 day') at time zone 'utc'
  );
end;
$function$


CREATE OR REPLACE FUNCTION public.get_amora_group_date_roster(p_group_date_id uuid)
 RETURNS TABLE(user_id uuid, display_name text, username text, avatar_url text, status text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_admin() and not public.is_amora_feature_enabled('group_dates_enabled') then
    raise exception 'This Amora feature is temporarily unavailable.' using errcode='55000';
  end if;
begin
  if auth.uid() is null or not exists (
    select 1 from public.amora_group_date_members m
    where m.group_date_id = p_group_date_id and m.user_id = auth.uid()
  ) then
    raise exception 'You are not part of this group date.';
  end if;
  return query
  select m.user_id, p.display_name, p.username, p.avatar_url, m.status
  from public.amora_group_date_members m
  left join public.profiles p on p.id = m.user_id
  where m.group_date_id = p_group_date_id
  order by case m.status when 'accepted' then 1 when 'invited' then 2 else 3 end, p.display_name;
end;
$function$


CREATE OR REPLACE FUNCTION public.join_amora_community(p_community_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_admin() and not public.is_amora_feature_enabled('communities_enabled') then
    raise exception 'This Amora feature is temporarily unavailable.' using errcode='55000';
  end if;
begin
  if auth.uid() is null then raise exception 'Sign in first.'; end if;
  if not exists(select 1 from public.amora_communities where id=p_community_id and is_active) then raise exception 'This community is not available.'; end if;
  insert into public.amora_community_members(community_id,user_id) values(p_community_id,auth.uid()) on conflict do nothing;
end; $function$


CREATE OR REPLACE FUNCTION public.leave_amora_community(p_community_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
begin
  if auth.uid() is null then raise exception 'Sign in first.'; end if;
  delete from public.amora_community_members where community_id=p_community_id and user_id=auth.uid();
end; $function$


CREATE OR REPLACE FUNCTION public.leave_amora_event(p_event_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare v_user uuid := auth.uid();
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
begin
  if v_user is null then raise exception 'Sign in first.'; end if;
  if exists(select 1 from public.amora_events where id=p_event_id and host_user_id=v_user) then
    raise exception 'The event host cannot leave their own event. Cancel it instead.';
  end if;
  delete from public.amora_event_rsvps
  where event_id=p_event_id and user_id=v_user;
end;
$function$


CREATE OR REPLACE FUNCTION public.mark_amora_conversation_read(p_conversation_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  changed_count integer := 0;
  member_a uuid;
  member_b uuid;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
begin
  select m.user_a,m.user_b into member_a,member_b
  from public.conversations c
  join public.matches m on m.id = c.match_id
  where c.id = p_conversation_id;

  if member_a is null or not ((select auth.uid()) = member_a or (select auth.uid()) = member_b)
     or public.are_users_blocked(member_a,member_b) then
    raise exception 'Conversation not available';
  end if;

  if coalesce((
    select pref.share_read_receipts
    from public.member_message_preferences pref
    where pref.user_id = (select auth.uid())
  ),true) then
    update public.messages
    set read_at = now()
    where conversation_id = p_conversation_id
      and sender_id <> (select auth.uid())
      and read_at is null;
    get diagnostics changed_count = row_count;
  end if;

  return changed_count;
end;
$function$


CREATE OR REPLACE FUNCTION public.respond_amora_group_date(p_group_date_id uuid, p_response text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare v_user uuid := auth.uid();
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
begin
  if v_user is null then raise exception 'Sign in first.'; end if;
  if p_response not in ('accepted','declined') then raise exception 'Invalid invitation response.'; end if;
  update public.amora_group_date_members m
  set status = p_response, responded_at = now()
  from public.amora_group_dates d
  where m.group_date_id = d.id
    and m.group_date_id = p_group_date_id
    and m.user_id = v_user
    and m.status = 'invited'
    and d.status = 'planned'
    and d.starts_at > now();
  if not found then raise exception 'This invitation is no longer available.'; end if;
end;
$function$


CREATE OR REPLACE FUNCTION public.rsvp_amora_event(p_event_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_user uuid := auth.uid();
  v_event public.amora_events%rowtype;
  v_blocked boolean;
  v_existing text;
  v_going integer;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_admin() and not public.is_amora_feature_enabled('events_enabled') then
    raise exception 'This Amora feature is temporarily unavailable.' using errcode='55000';
  end if;
begin
  if v_user is null then raise exception 'Sign in first.'; end if;
  select * into v_event from public.amora_events
  where id = p_event_id for update;
  if not found or v_event.status <> 'planned' or v_event.starts_at <= now() then
    raise exception 'This event is no longer available.';
  end if;

  if v_event.host_user_id <> v_user then
    select exists(
      select 1 from public.user_blocks b
      where (b.blocker_id = v_user and b.blocked_user_id = v_event.host_user_id)
         or (b.blocker_id = v_event.host_user_id and b.blocked_user_id = v_user)
    ) into v_blocked;
    if v_blocked then raise exception 'You cannot join this event.'; end if;
  end if;

  select status into v_existing from public.amora_event_rsvps
  where event_id = p_event_id and user_id = v_user;
  if v_existing = 'going' then return; end if;

  select count(*)::integer into v_going from public.amora_event_rsvps
  where event_id = p_event_id and status = 'going';
  if v_event.capacity is not null and v_going >= v_event.capacity then
    raise exception 'This event is full.';
  end if;

  insert into public.amora_event_rsvps(event_id,user_id,status)
  values(p_event_id,v_user,'going')
  on conflict(event_id,user_id) do update
    set status = 'going', updated_at = now();
end;
$function$


CREATE OR REPLACE FUNCTION public.save_amora_discovery_location(p_latitude double precision, p_longitude double precision, p_share_approximate boolean DEFAULT false)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
begin
  if p_latitude is null or p_longitude is null or p_latitude not between -90 and 90 or p_longitude not between -180 and 180 then
    raise exception 'Invalid location coordinates';
  end if;
  insert into public.member_discovery_locations(user_id, latitude, longitude, share_approximate, updated_at)
  values ((select auth.uid()), p_latitude, p_longitude, coalesce(p_share_approximate,false), now())
  on conflict (user_id) do update set latitude = excluded.latitude, longitude = excluded.longitude,
    share_approximate = excluded.share_approximate, updated_at = now();
end;
$function$


CREATE OR REPLACE FUNCTION public.select_amora_profile_skin(p_skin_id text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_plan text;
  v_allowed boolean := false;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
begin
  if (select auth.uid()) is null then raise exception 'Please log in first.'; end if;
  if p_skin_id = 'obsidian-diamond' then
    select exists (
      select 1 from public.profile_skin_purchases p
      where p.user_id = (select auth.uid())
        and p.skin_id = 'obsidian-diamond' and p.status = 'successful'
    ) into v_allowed;
  else
    v_plan := public.amora_current_membership_plan();
    v_allowed := case
      when p_skin_id in ('classic-crown','modern-edge','star-glow','cherry-blossom','golden-star','ice-crystal') then true
      when p_skin_id in ('pink-hearts','rose-dream','love-glow','neon-heart','purple-galaxy','velvet-bloom','liquid-chrome','aurora-glass') then v_plan in ('plus','vip','premium')
      when p_skin_id in ('royal-gold','dark-queen','golden-heart','neon-crown','fire-glow','black-luxury','rose-gold','neon-pulse') then v_plan in ('vip','premium')
      when p_skin_id in ('crystal-aura','galaxy-dream','fire-phoenix','angel-wings','diamond-royale','aurora','celestial') then v_plan = 'premium'
      else false
    end;
  end if;
  if not v_allowed then raise exception 'This profile skin is not included with your active membership or purchase.'; end if;
  insert into public.profile_skin_selections(user_id,skin_id,updated_at)
  values ((select auth.uid()),p_skin_id,now())
  on conflict (user_id) do update set skin_id = excluded.skin_id, updated_at = now();
end;
$function$


CREATE OR REPLACE FUNCTION public.send_amora_like(p_to_user_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_user uuid := (select auth.uid());
  v_plan text;
  v_limit integer;
  v_used integer;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
begin
  if v_user is null then raise exception 'Please log in first.'; end if;
  if p_to_user_id is null or p_to_user_id = v_user then raise exception 'You cannot like this profile.'; end if;
  perform pg_advisory_xact_lock(hashtextextended(v_user::text, 0));
  if exists (select 1 from public.profile_likes where from_user_id = v_user and to_user_id = p_to_user_id) then
    return false;
  end if;
  if not exists (select 1 from public.profiles p where p.id = p_to_user_id and p.is_discoverable = true and p.visibility in ('public','members')) then
    raise exception 'This profile is not available.';
  end if;
  if exists (select 1 from public.user_blocks b where (b.blocker_id = v_user and b.blocked_user_id = p_to_user_id) or (b.blocker_id = p_to_user_id and b.blocked_user_id = v_user)) then
    raise exception 'This profile is not available.';
  end if;
  v_plan := public.amora_current_membership_plan();
  v_limit := case v_plan when 'plus' then 100 when 'vip' then 200 when 'premium' then null else 25 end;
  select count(*)::integer into v_used from public.profile_likes
  where from_user_id = v_user and created_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc';
  if v_limit is not null and v_used >= v_limit then
    raise exception 'You have reached daily like limit for your plan. Upgrade for more daily likes.';
  end if;
  insert into public.profile_likes(from_user_id,to_user_id) values (v_user,p_to_user_id);
  return true;
end;
$function$


CREATE OR REPLACE FUNCTION public.send_amora_super_like(p_to_user_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_user uuid := (select auth.uid());
  v_plan text;
  v_super_limit integer;
  v_like_limit integer;
  v_super_used integer;
  v_like_used integer;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
begin
  if v_user is null then raise exception 'Please log in first.'; end if;
  if p_to_user_id is null or p_to_user_id = v_user then raise exception 'You cannot Super Like this profile.'; end if;
  perform pg_advisory_xact_lock(hashtextextended(v_user::text, 0));
  if exists (select 1 from public.profile_super_likes where from_user_id = v_user and to_user_id = p_to_user_id) then
    raise exception 'You have already Super Liked this member.';
  end if;
  if exists (select 1 from public.profile_likes where from_user_id = v_user and to_user_id = p_to_user_id) then
    raise exception 'You have already liked this member.';
  end if;
  if not exists (select 1 from public.profiles p where p.id = p_to_user_id and p.is_discoverable = true and p.visibility in ('public','members')) then
    raise exception 'This profile is not available.';
  end if;
  if exists (select 1 from public.user_blocks b where (b.blocker_id = v_user and b.blocked_user_id = p_to_user_id) or (b.blocker_id = p_to_user_id and b.blocked_user_id = v_user)) then
    raise exception 'This profile is not available.';
  end if;
  v_plan := public.amora_current_membership_plan();
  v_super_limit := case v_plan when 'plus' then 3 when 'vip' then 5 when 'premium' then 10 else 1 end;
  v_like_limit := case v_plan when 'plus' then 100 when 'vip' then 200 when 'premium' then null else 25 end;
  select count(*)::integer into v_super_used from public.profile_super_likes
  where from_user_id = v_user and created_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc';
  if v_super_used >= v_super_limit then
    raise exception 'You have used all your Super Likes for today. Your limit resets at midnight UTC.';
  end if;
  select count(*)::integer into v_like_used from public.profile_likes
  where from_user_id = v_user and created_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc';
  if v_like_limit is not null and v_like_used >= v_like_limit then
    raise exception 'You have reached daily like limit for your plan.';
  end if;
  insert into public.profile_super_likes(from_user_id,to_user_id) values (v_user,p_to_user_id);
  insert into public.profile_likes(from_user_id,to_user_id) values (v_user,p_to_user_id);
  return true;
end;
$function$


CREATE OR REPLACE FUNCTION public.undo_last_amora_pass()
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_user uuid := (select auth.uid());
  v_plan text;
  v_limit integer;
  v_used integer;
  v_removed uuid;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
begin
  if v_user is null then raise exception 'Please log in first.'; end if;
  perform pg_advisory_xact_lock(hashtextextended(v_user::text, 0));
  v_plan := public.amora_current_membership_plan();
  v_limit := case v_plan when 'plus' then 5 when 'vip' then 10 when 'premium' then null else 1 end;
  select coalesce(u.used_count,0) into v_used from public.member_entitlement_usage u
  where u.user_id = v_user and u.action = 'undo_pass' and u.period_start = (now() at time zone 'utc')::date;
  v_used := coalesce(v_used,0);
  if v_limit is not null and v_used >= v_limit then
    raise exception 'You have used all your Undo passes for today. Upgrade for more.';
  end if;
  delete from public.profile_passes p
  where p.id = (
    select id from public.profile_passes
    where from_user_id = v_user
    order by created_at desc, id desc limit 1
  ) returning p.id into v_removed;
  if v_removed is null then return false; end if;
  insert into public.member_entitlement_usage(user_id,action,period_start,used_count,updated_at)
  values (v_user,'undo_pass',(now() at time zone 'utc')::date,1,now())
  on conflict (user_id,action,period_start)
  do update set used_count = public.member_entitlement_usage.used_count + 1, updated_at = now();
  return true;
end;
$function$


CREATE OR REPLACE FUNCTION public.unmatch_amora_member(p_match_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  removed_match_id uuid;
  current_user_id uuid := (select auth.uid());
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
begin
  if current_user_id is null then
    raise exception 'Authentication required';
  end if;

  delete from public.profile_likes l
  where (l.from_user_id = current_user_id and l.to_user_id in (
    select case when m.user_a = current_user_id then m.user_b else m.user_a end
    from public.matches m where m.id = p_match_id and current_user_id in (m.user_a, m.user_b)
  )) or (l.to_user_id = current_user_id and l.from_user_id in (
    select case when m.user_a = current_user_id then m.user_b else m.user_a end
    from public.matches m where m.id = p_match_id and current_user_id in (m.user_a, m.user_b)
  ));

  delete from public.matches m
  where m.id = p_match_id
    and (m.user_a = current_user_id or m.user_b = current_user_id)
  returning m.id into removed_match_id;

  return removed_match_id is not null;
end;
$function$

commit;
