-- AmoraConnect production compatibility candidate 04/07 — DRAFT, STAGING ONLY.
-- Source migrations 37–48 of the 80 post-baseline migrations, exact source order.
-- Core schema snapshot intentionally excluded; this is not approved for production.
-- SOURCE: supabase/migrations/20261215044703_service_role_public_settings_execute.sql
-- SHA: 0e49ef9959f5dfa51581f4c0698fe53b71131efa
-- Allow trusted Edge Functions using service_role to read the same safe feature flags.
-- The function exposes only public feature availability, never private admin settings.
grant execute on function public.get_amora_public_settings() to service_role;


-- SOURCE: supabase/migrations/20261215044803_feature_flag_row_level_enforcement.sql
-- SHA: 17ba382876f772a915993702e58b4c9f54698444
-- Enforce feature switches in Postgres RLS, not only in client-side navigation.
-- Owner accounts retain access for administration; service_role Edge Functions bypass RLS.
begin;

create or replace function public.is_amora_feature_enabled(p_feature text)
returns boolean
language sql stable security definer set search_path=''
as $$
 select case
  when p_feature not in (
   'discover_enabled','moments_enabled','communities_enabled',
   'group_dates_enabled','events_enabled','music_enabled',
   'premium_memberships_enabled'
  ) then false
  else coalesce((
   select s.setting_value from public.amora_global_settings s
   where s.setting_key=p_feature
  ),true)
 end;
$$;
revoke all on function public.is_amora_feature_enabled(text) from public,anon;
grant execute on function public.is_amora_feature_enabled(text) to authenticated,service_role;

-- Discover: member profile rows remain visible to their owner, but other profiles
-- and all discover/matching actions are disabled when Discover is switched off.
drop policy if exists amora_feature_discover_profiles on public.profiles;
create policy amora_feature_discover_profiles on public.profiles
 as restrictive for select to authenticated
 using (
  id=(select auth.uid())
  or public.is_amora_admin()
  or public.is_amora_feature_enabled('discover_enabled')
 );

do $$
declare item record;
begin
 for item in
  select * from (values
   ('profile_likes','discover_enabled'),
   ('profile_passes','discover_enabled'),
   ('profile_super_likes','discover_enabled'),
   ('matches','discover_enabled'),
   ('moments','moments_enabled'),
   ('moment_comments','moments_enabled'),
   ('moment_likes','moments_enabled'),
   ('amora_communities','communities_enabled'),
   ('amora_community_members','communities_enabled'),
   ('amora_community_posts','communities_enabled'),
   ('amora_group_dates','group_dates_enabled'),
   ('amora_group_date_members','group_dates_enabled'),
   ('amora_events','events_enabled'),
   ('amora_event_rsvps','events_enabled'),
   ('amora_music_shares','music_enabled'),
   ('membership_payments','premium_memberships_enabled'),
   ('membership_subscriptions','premium_memberships_enabled'),
   ('profile_skin_purchases','premium_memberships_enabled')
  ) as flags(table_name,feature_key)
 loop
  execute format('drop policy if exists %I on public.%I',
    'amora_feature_'||item.feature_key, item.table_name);
  execute format(
   'create policy %I on public.%I as restrictive for all to authenticated using (public.is_amora_admin() or public.is_amora_feature_enabled(%L)) with check (public.is_amora_admin() or public.is_amora_feature_enabled(%L))',
   'amora_feature_'||item.feature_key,item.table_name,item.feature_key,item.feature_key
  );
 end loop;
end;
$$;

commit;


-- SOURCE: supabase/migrations/20261215044829_maintenance_row_level_gate.sql
-- SHA: c15287442a0a6c5d967e70359bcadbfa37bd4d36
-- When maintenance is enabled, deny authenticated member access to every RLS-protected
-- public table. Owner RPCs continue to work; service_role Edge Functions bypass RLS.
begin;

create or replace function public.is_amora_feature_enabled(p_feature text)
returns boolean
language sql stable security definer set search_path=''
as $$
 select case
  when p_feature not in (
   'discover_enabled','moments_enabled','communities_enabled',
   'group_dates_enabled','events_enabled','music_enabled',
   'premium_memberships_enabled','maintenance_mode'
  ) then false
  else coalesce((
   select s.setting_value from public.amora_global_settings s
   where s.setting_key=p_feature
  ), p_feature <> 'maintenance_mode')
 end;
$$;
revoke all on function public.is_amora_feature_enabled(text) from public,anon;
grant execute on function public.is_amora_feature_enabled(text) to authenticated,service_role;

create or replace function public.is_amora_app_available()
returns boolean
language sql stable security definer set search_path=''
as $$
 select public.is_amora_admin()
     or not public.is_amora_feature_enabled('maintenance_mode');
$$;
revoke all on function public.is_amora_app_available() from public,anon;
grant execute on function public.is_amora_app_available() to authenticated,service_role;

do $$
declare item record;
begin
 for item in
  select c.relname as table_name
  from pg_class c
  join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public' and c.relkind='r' and c.relrowsecurity
 loop
  execute format('drop policy if exists amora_maintenance_gate on public.%I',item.table_name);
  execute format(
   'create policy amora_maintenance_gate on public.%I as restrictive for all to authenticated using (public.is_amora_app_available()) with check (public.is_amora_app_available())',
   item.table_name
  );
 end loop;
end;
$$;

commit;


-- SOURCE: supabase/migrations/20261215045013_support_staff_scope_enforcement.sql
-- SHA: 5b598bc7cf35696f9b72b8b33a0b4eee27767cf0
-- Enable the support scope for staff without granting owner/admin privileges.
begin;

create or replace function public.is_amora_staff_scope(p_scope text)
returns boolean
language sql stable security definer set search_path=''
as $$
 select p_scope in ('support','moderation','verification','member_lookup','payments_view','health_view')
   and exists (
    select 1 from public.amora_admin_staff_permissions s
    where s.user_id=(select auth.uid())
      and p_scope=any(s.permissions)
   );
$$;
revoke all on function public.is_amora_staff_scope(text) from public,anon;
grant execute on function public.is_amora_staff_scope(text) to authenticated;

create or replace function public.get_amora_staff_access()
returns text[]
language sql stable security definer set search_path=''
as $$
 select coalesce((
  select s.permissions from public.amora_admin_staff_permissions s
  where s.user_id=(select auth.uid())
 ),'{}'::text[]);
$$;
revoke all on function public.get_amora_staff_access() from public,anon;
grant execute on function public.get_amora_staff_access() to authenticated;

create or replace function public.admin_list_support_tickets(p_status text default 'all')
returns table (
 ticket_id uuid,member_id uuid,category text,subject text,message text,
 ticket_status text,staff_reply text,created_at timestamptz,updated_at timestamptz,
 member_username text,member_display_name text
)
language plpgsql stable security definer set search_path=''
as $$
begin
 if not public.is_amora_admin() and not public.is_amora_staff_scope('support') then
  raise exception 'Support permission required' using errcode='42501';
 end if;
 if p_status not in ('all','open','in_progress','resolved','closed') then
  raise exception 'Invalid support status';
 end if;
 return query
  select t.id,t.user_id,t.category,t.subject,t.message,t.status,t.staff_reply,
         t.created_at,t.updated_at,p.username,p.display_name
  from public.amora_support_tickets t
  left join public.profiles p on p.id=t.user_id
  where p_status='all' or t.status=p_status
  order by case when t.status in ('open','in_progress') then 0 else 1 end,
           t.created_at desc
  limit 100;
end;
$$;
revoke all on function public.admin_list_support_tickets(text) from public,anon;
grant execute on function public.admin_list_support_tickets(text) to authenticated;

create or replace function public.admin_reply_support_ticket(
 p_ticket_id uuid,p_reply text,p_status text default 'in_progress'
)
returns void
language plpgsql security definer set search_path=''
as $$
declare v_previous_status text;
begin
 if not public.is_amora_admin() and not public.is_amora_staff_scope('support') then
  raise exception 'Support permission required' using errcode='42501';
 end if;
 if p_reply is null or length(trim(p_reply))<2 or length(p_reply)>3000 then
  raise exception 'Reply must contain between 2 and 3000 characters';
 end if;
 if p_status not in ('open','in_progress','resolved','closed') then
  raise exception 'Invalid support status';
 end if;
 select status into v_previous_status from public.amora_support_tickets
 where id=p_ticket_id for update;
 if v_previous_status is null then raise exception 'Support ticket not found'; end if;
 update public.amora_support_tickets
 set staff_reply=trim(p_reply),status=p_status,updated_at=now()
 where id=p_ticket_id;
 insert into public.amora_support_ticket_audit
  (ticket_id,actor_id,action,previous_status,new_status)
 values(p_ticket_id,(select auth.uid()),'reply',v_previous_status,p_status);
end;
$$;
revoke all on function public.admin_reply_support_ticket(uuid,text,text) from public,anon;
grant execute on function public.admin_reply_support_ticket(uuid,text,text) to authenticated;

commit;


-- SOURCE: supabase/migrations/20261215045345_public_flags_invoker_view.sql
-- SHA: 51d971e210443b5f2a347584a69f57b9c55d25ff
-- Expose only safe feature booleans through a narrow view so the public RPC
-- can run as SECURITY INVOKER rather than SECURITY DEFINER.
begin;

create or replace view public.amora_public_feature_flags as
select setting_key,setting_value
from public.amora_global_settings
where setting_key in (
 'discover_enabled','moments_enabled','communities_enabled',
 'group_dates_enabled','events_enabled','music_enabled',
 'premium_memberships_enabled','maintenance_mode'
);
revoke all on public.amora_public_feature_flags from public;
grant select on public.amora_public_feature_flags to anon,authenticated,service_role;

create or replace function public.get_amora_public_settings()
returns jsonb
language sql stable security invoker set search_path=''
as $$
 select jsonb_build_object(
  'discover_enabled',coalesce((select setting_value from public.amora_public_feature_flags where setting_key='discover_enabled'),true),
  'moments_enabled',coalesce((select setting_value from public.amora_public_feature_flags where setting_key='moments_enabled'),true),
  'communities_enabled',coalesce((select setting_value from public.amora_public_feature_flags where setting_key='communities_enabled'),true),
  'group_dates_enabled',coalesce((select setting_value from public.amora_public_feature_flags where setting_key='group_dates_enabled'),true),
  'events_enabled',coalesce((select setting_value from public.amora_public_feature_flags where setting_key='events_enabled'),true),
  'music_enabled',coalesce((select setting_value from public.amora_public_feature_flags where setting_key='music_enabled'),true),
  'premium_memberships_enabled',coalesce((select setting_value from public.amora_public_feature_flags where setting_key='premium_memberships_enabled'),true),
  'maintenance_mode',coalesce((select setting_value from public.amora_public_feature_flags where setting_key='maintenance_mode'),false)
 );
$$;
revoke all on function public.get_amora_public_settings() from public;
grant execute on function public.get_amora_public_settings() to anon,authenticated,service_role;

commit;


-- SOURCE: supabase/migrations/20261215045422_public_flags_invoker_view_rls.sql
-- SHA: 08e1b428822cd7551be764fd6e7bc7e0852bc869
-- Make the public settings view invoker-secure and allow only the eight public flags.
-- Exclude this table from the maintenance data gate so signed-in members can see the
-- maintenance banner while all other member tables remain blocked.
begin;

drop policy if exists amora_maintenance_gate on public.amora_global_settings;

grant select (setting_key,setting_value) on public.amora_global_settings to anon,authenticated;
drop policy if exists amora_public_settings_read on public.amora_global_settings;
create policy amora_public_settings_read on public.amora_global_settings
 for select to anon,authenticated
 using (setting_key in (
  'discover_enabled','moments_enabled','communities_enabled',
  'group_dates_enabled','events_enabled','music_enabled',
  'premium_memberships_enabled','maintenance_mode'
 ));

create or replace view public.amora_public_feature_flags
with (security_invoker=true)
as
select setting_key,setting_value
from public.amora_global_settings
where setting_key in (
 'discover_enabled','moments_enabled','communities_enabled',
 'group_dates_enabled','events_enabled','music_enabled',
 'premium_memberships_enabled','maintenance_mode'
);
revoke all on public.amora_public_feature_flags from public;
grant select on public.amora_public_feature_flags to anon,authenticated,service_role;

create or replace function public.get_amora_public_settings()
returns jsonb
language sql stable security invoker set search_path=''
as $$
 select jsonb_build_object(
  'discover_enabled',coalesce((select setting_value from public.amora_public_feature_flags where setting_key='discover_enabled'),true),
  'moments_enabled',coalesce((select setting_value from public.amora_public_feature_flags where setting_key='moments_enabled'),true),
  'communities_enabled',coalesce((select setting_value from public.amora_public_feature_flags where setting_key='communities_enabled'),true),
  'group_dates_enabled',coalesce((select setting_value from public.amora_public_feature_flags where setting_key='group_dates_enabled'),true),
  'events_enabled',coalesce((select setting_value from public.amora_public_feature_flags where setting_key='events_enabled'),true),
  'music_enabled',coalesce((select setting_value from public.amora_public_feature_flags where setting_key='music_enabled'),true),
  'premium_memberships_enabled',coalesce((select setting_value from public.amora_public_feature_flags where setting_key='premium_memberships_enabled'),true),
  'maintenance_mode',coalesce((select setting_value from public.amora_public_feature_flags where setting_key='maintenance_mode'),false)
 );
$$;
revoke all on function public.get_amora_public_settings() from public;
grant execute on function public.get_amora_public_settings() to anon,authenticated,service_role;

commit;


-- SOURCE: supabase/migrations/20261215045510_limit_visible_skin_lookup.sql
-- SHA: 1cdeea5d39d51b6c007c695b47683a4cadd59773
-- Prevent the public profile-skin RPC from revealing private/non-discoverable users.
-- Members can always retrieve their own selected skin; other users require Discover visibility.
create or replace function public.get_amora_visible_profile_skin_selections(p_user_ids uuid[])
returns table(user_id uuid,skin_id text)
language sql stable security definer set search_path=''
as $$
 with active_plans as (
  select distinct on (s.user_id) s.user_id,s.plan
  from public.membership_subscriptions s
  where s.status='active'
    and (s.current_period_start is null or s.current_period_start<=now())
    and (s.current_period_end is null or s.current_period_end>now())
  order by s.user_id,s.current_period_end desc nulls first,s.created_at desc
 )
 select sel.user_id,sel.skin_id
 from public.profile_skin_selections sel
 left join active_plans ap on ap.user_id=sel.user_id
 where sel.user_id=any(coalesce(p_user_ids,array[]::uuid[]))
   and (
     sel.user_id=(select auth.uid())
     or (
       public.is_amora_feature_enabled('discover_enabled')
       and exists (
        select 1 from public.profiles p
        where p.id=sel.user_id
          and p.is_discoverable=true
          and p.visibility=any(array['public','members']::text[])
       )
     )
   )
   and (
    sel.skin_id in ('classic-crown','modern-edge','star-glow','cherry-blossom','golden-star','ice-crystal')
    or (sel.skin_id in ('pink-hearts','rose-dream','love-glow','neon-heart','purple-galaxy','velvet-bloom','liquid-chrome','aurora-glass') and coalesce(ap.plan,'free') in ('plus','vip','premium'))
    or (sel.skin_id in ('royal-gold','dark-queen','golden-heart','neon-crown','fire-glow','black-luxury','rose-gold','neon-pulse') and coalesce(ap.plan,'free') in ('vip','premium'))
    or (sel.skin_id in ('crystal-aura','galaxy-dream','fire-phoenix','angel-wings','diamond-royale','aurora','celestial') and ap.plan='premium')
    or (sel.skin_id='obsidian-diamond' and exists (
      select 1 from public.profile_skin_purchases p
      where p.user_id=sel.user_id and p.skin_id='obsidian-diamond' and p.status='successful'
    ))
   );
$$;
revoke all on function public.get_amora_visible_profile_skin_selections(uuid[]) from public,anon;
grant execute on function public.get_amora_visible_profile_skin_selections(uuid[]) to authenticated;


-- SOURCE: supabase/migrations/20261215045817_member_rpc_feature_and_maintenance_guards.sql
-- SHA: 89a09665c4c283a25a2961f4a1b678c5b77aa986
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
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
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
$function$;

CREATE OR REPLACE FUNCTION public.cancel_amora_event(p_event_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if auth.uid() is null then raise exception 'Sign in first.'; end if;
  update public.amora_events
  set status='cancelled',updated_at=now()
  where id=p_event_id and host_user_id=auth.uid()
    and status='planned' and starts_at>now();
  if not found then raise exception 'You cannot cancel this event.'; end if;
end;
$function$;

CREATE OR REPLACE FUNCTION public.cancel_amora_group_date(p_group_date_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if auth.uid() is null then raise exception 'Sign in first.'; end if;
  update public.amora_group_dates
  set status = 'cancelled'
  where id = p_group_date_id and host_user_id = auth.uid() and status = 'planned' and starts_at > now();
  if not found then raise exception 'You cannot cancel this group date.'; end if;
end;
$function$;

CREATE OR REPLACE FUNCTION public.create_amora_community(p_name text, p_topic text, p_description text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare v_user uuid:=auth.uid(); v_id uuid; v_slug text; v_base text;
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_admin() and not public.is_amora_feature_enabled('communities_enabled') then
    raise exception 'This Amora feature is temporarily unavailable.' using errcode='55000';
  end if;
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
end; $function$;

CREATE OR REPLACE FUNCTION public.create_amora_community_post(p_community_id uuid, p_body text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare v_id uuid;
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_admin() and not public.is_amora_feature_enabled('communities_enabled') then
    raise exception 'This Amora feature is temporarily unavailable.' using errcode='55000';
  end if;
  if auth.uid() is null then raise exception 'Sign in first.'; end if;
  if char_length(trim(coalesce(p_body,''))) not between 1 and 1000 then raise exception 'Post must be 1–1000 characters.'; end if;
  if not exists(select 1 from public.amora_community_members where community_id=p_community_id and user_id=auth.uid()) then raise exception 'Join this community before posting.'; end if;
  insert into public.amora_community_posts(community_id,user_id,body) values(p_community_id,auth.uid(),trim(p_body)) returning id into v_id;
  return v_id;
end; $function$;

CREATE OR REPLACE FUNCTION public.create_amora_event(p_title text, p_category text, p_venue text, p_starts_at timestamp with time zone, p_description text, p_capacity integer DEFAULT NULL::integer)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_user uuid := auth.uid();
  v_event_id uuid;
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_admin() and not public.is_amora_feature_enabled('events_enabled') then
    raise exception 'This Amora feature is temporarily unavailable.' using errcode='55000';
  end if;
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
$function$;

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
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_admin() and not public.is_amora_feature_enabled('group_dates_enabled') then
    raise exception 'This Amora feature is temporarily unavailable.' using errcode='55000';
  end if;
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
$function$;

CREATE OR REPLACE FUNCTION public.create_amora_music_share(p_title text, p_artist text, p_music_url text DEFAULT NULL::text, p_note text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_id uuid;
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_admin() and not public.is_amora_feature_enabled('music_enabled') then
    raise exception 'This Amora feature is temporarily unavailable.' using errcode='55000';
  end if;
 if (select auth.uid()) is null then raise exception 'Sign in to share music.'; end if;
 if char_length(trim(coalesce(p_title,''))) not between 1 and 100 then raise exception 'Song title must be 1–100 characters.'; end if;
 if char_length(trim(coalesce(p_artist,''))) not between 1 and 100 then raise exception 'Artist name must be 1–100 characters.'; end if;
 if p_music_url is not null and (char_length(p_music_url)>500 or p_music_url !~ '^https://') then raise exception 'Use a valid HTTPS music link.'; end if;
 if p_note is not null and char_length(p_note)>240 then raise exception 'Your note is too long.'; end if;
 insert into public.amora_music_shares(user_id,title,artist,music_url,note)
 values((select auth.uid()),trim(p_title),trim(p_artist),nullif(trim(p_music_url),''),nullif(trim(p_note),'')) returning id into v_id;
 return v_id;
end;$function$;

CREATE OR REPLACE FUNCTION public.delete_amora_music_share(p_share_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
 delete from public.amora_music_shares where id=p_share_id and user_id=(select auth.uid());
 if not found then raise exception 'Song share not found.'; end if;
end;$function$;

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
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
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
$function$;

CREATE OR REPLACE FUNCTION public.get_amora_group_date_roster(p_group_date_id uuid)
 RETURNS TABLE(user_id uuid, display_name text, username text, avatar_url text, status text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_admin() and not public.is_amora_feature_enabled('group_dates_enabled') then
    raise exception 'This Amora feature is temporarily unavailable.' using errcode='55000';
  end if;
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
$function$;

CREATE OR REPLACE FUNCTION public.join_amora_community(p_community_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_admin() and not public.is_amora_feature_enabled('communities_enabled') then
    raise exception 'This Amora feature is temporarily unavailable.' using errcode='55000';
  end if;
  if auth.uid() is null then raise exception 'Sign in first.'; end if;
  if not exists(select 1 from public.amora_communities where id=p_community_id and is_active) then raise exception 'This community is not available.'; end if;
  insert into public.amora_community_members(community_id,user_id) values(p_community_id,auth.uid()) on conflict do nothing;
end; $function$;

CREATE OR REPLACE FUNCTION public.leave_amora_community(p_community_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if auth.uid() is null then raise exception 'Sign in first.'; end if;
  delete from public.amora_community_members where community_id=p_community_id and user_id=auth.uid();
end; $function$;

CREATE OR REPLACE FUNCTION public.leave_amora_event(p_event_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare v_user uuid := auth.uid();
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if v_user is null then raise exception 'Sign in first.'; end if;
  if exists(select 1 from public.amora_events where id=p_event_id and host_user_id=v_user) then
    raise exception 'The event host cannot leave their own event. Cancel it instead.';
  end if;
  delete from public.amora_event_rsvps
  where event_id=p_event_id and user_id=v_user;
end;
$function$;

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
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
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
$function$;

CREATE OR REPLACE FUNCTION public.respond_amora_group_date(p_group_date_id uuid, p_response text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare v_user uuid := auth.uid();
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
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
$function$;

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
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if not public.is_amora_admin() and not public.is_amora_feature_enabled('events_enabled') then
    raise exception 'This Amora feature is temporarily unavailable.' using errcode='55000';
  end if;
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
$function$;

CREATE OR REPLACE FUNCTION public.save_amora_discovery_location(p_latitude double precision, p_longitude double precision, p_share_approximate boolean DEFAULT false)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if p_latitude is null or p_longitude is null or p_latitude not between -90 and 90 or p_longitude not between -180 and 180 then
    raise exception 'Invalid location coordinates';
  end if;
  insert into public.member_discovery_locations(user_id, latitude, longitude, share_approximate, updated_at)
  values ((select auth.uid()), p_latitude, p_longitude, coalesce(p_share_approximate,false), now())
  on conflict (user_id) do update set latitude = excluded.latitude, longitude = excluded.longitude,
    share_approximate = excluded.share_approximate, updated_at = now();
end;
$function$;

CREATE OR REPLACE FUNCTION public.select_amora_profile_skin(p_skin_id text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_plan text;
  v_allowed boolean := false;
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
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
$function$;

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
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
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
$function$;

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
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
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
$function$;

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
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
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
$function$;

CREATE OR REPLACE FUNCTION public.unmatch_amora_member(p_match_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  removed_match_id uuid;
  current_user_id uuid := (select auth.uid());
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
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
$function$;
commit;


-- SOURCE: supabase/migrations/20261215045838_guard_feature_read_rpcs.sql
-- SHA: 32a1f2b581a983da14b5de857e3fa3b541fe605e
-- Guard SQL SECURITY DEFINER read functions against maintenance and disabled features.
begin;
CREATE OR REPLACE FUNCTION public.get_amora_boosted_profile_ids()
 RETURNS TABLE(user_id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select distinct b.user_id
  from public.amora_profile_boosts b
  join public.profiles p on p.id = b.user_id
  where public.is_amora_app_available() and public.is_amora_feature_enabled('discover_enabled') and b.starts_at <= now() and b.ends_at > now()
    and p.is_discoverable = true and p.visibility in ('public','members')
    and b.user_id <> (select auth.uid())
    and not exists (
      select 1 from public.user_blocks x
      where (x.blocker_id = b.user_id and x.blocked_user_id = (select auth.uid()))
         or (x.blocker_id = (select auth.uid()) and x.blocked_user_id = b.user_id)
    )
    and not exists (select 1 from public.profile_likes l where l.from_user_id = (select auth.uid()) and l.to_user_id = b.user_id)
    and not exists (select 1 from public.profile_passes x where x.from_user_id = (select auth.uid()) and x.to_user_id = b.user_id);
$function$;

CREATE OR REPLACE FUNCTION public.get_amora_community_member_counts(p_community_ids uuid[])
 RETURNS TABLE(community_id uuid, member_count bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  select m.community_id,count(*) from public.amora_community_members m
  join public.amora_communities c on c.id=m.community_id and c.is_active
  where auth.uid() is not null and public.is_amora_app_available() and public.is_amora_feature_enabled('communities_enabled') and m.community_id=any(coalesce(p_community_ids,'{}'::uuid[]))
  group by m.community_id;
$function$;

CREATE OR REPLACE FUNCTION public.get_amora_event_rsvp_counts(p_event_ids uuid[])
 RETURNS TABLE(event_id uuid, going_count bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  select r.event_id,count(*)::bigint
  from public.amora_event_rsvps r
  join public.amora_events e on e.id=r.event_id
  where auth.uid() is not null
    and public.is_amora_app_available()
    and public.is_amora_feature_enabled('events_enabled')
    and r.status='going'
    and e.status='planned'
    and e.starts_at>now()
    and r.event_id = any(coalesce(p_event_ids,'{}'::uuid[]))
  group by r.event_id;
$function$;

CREATE OR REPLACE FUNCTION public.get_amora_likes_received()
 RETURNS TABLE(id uuid, display_name text, username text, avatar_url text, country text, is_super_like boolean, liked_at timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select p.id, p.display_name, p.username, p.avatar_url, p.country,
         (s.id is not null) as is_super_like, l.created_at
  from public.profile_likes l
  join public.profiles p on p.id = l.from_user_id
  left join public.profile_super_likes s on s.from_user_id = l.from_user_id and s.to_user_id = l.to_user_id
  where public.is_amora_app_available() and public.is_amora_feature_enabled('discover_enabled')
    and l.to_user_id = (select auth.uid())
    and p.is_discoverable = true and p.visibility in ('public','members')
    and not exists (select 1 from public.user_blocks b where (b.blocker_id = l.from_user_id and b.blocked_user_id = (select auth.uid())) or (b.blocker_id = (select auth.uid()) and b.blocked_user_id = l.from_user_id))
  order by l.created_at desc limit 50;
$function$;

CREATE OR REPLACE FUNCTION public.get_amora_nearby(p_radius_km integer DEFAULT 50)
 RETURNS TABLE(id uuid, display_name text, username text, avatar_url text, country text, distance_km integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with mine as (
    select latitude, longitude from public.member_discovery_locations where user_id = (select auth.uid()) and public.is_amora_app_available() and public.is_amora_feature_enabled('discover_enabled')
  ), distances as (
    select p.id, p.display_name, p.username, p.avatar_url, p.country,
      6371 * 2 * asin(sqrt(
        power(sin(radians(l.latitude - mine.latitude) / 2), 2) +
        cos(radians(mine.latitude)) * cos(radians(l.latitude)) *
        power(sin(radians(l.longitude - mine.longitude) / 2), 2)
      )) as exact_distance
    from mine
    join public.member_discovery_locations l on l.share_approximate = true and l.user_id <> (select auth.uid())
    join public.profiles p on p.id = l.user_id and p.is_discoverable = true and p.visibility in ('public','members')
    where not exists (select 1 from public.user_blocks b where (b.blocker_id = l.user_id and b.blocked_user_id = (select auth.uid())) or (b.blocker_id = (select auth.uid()) and b.blocked_user_id = l.user_id))
      and not exists (select 1 from public.profile_likes x where x.from_user_id = (select auth.uid()) and x.to_user_id = l.user_id)
      and not exists (select 1 from public.profile_passes x where x.from_user_id = (select auth.uid()) and x.to_user_id = l.user_id)
  )
  select d.id, d.display_name, d.username, d.avatar_url, d.country,
         (round(d.exact_distance / 5.0) * 5)::integer
  from distances d
  where d.exact_distance <= greatest(1, least(coalesce(p_radius_km,50),200))
  order by d.exact_distance asc limit 50;
$function$;

CREATE OR REPLACE FUNCTION public.get_amora_recommendations()
 RETURNS TABLE(id uuid, username text, display_name text, bio text, avatar_url text, country text, is_verified boolean, compatibility_score integer, shared_interests text[], match_reasons text[], is_daily_pick boolean, gender text, age integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
with me as (
  select * from public.member_match_profiles where user_id = (select auth.uid()) and public.is_amora_app_available() and public.is_amora_feature_enabled('discover_enabled')
), candidates as (
  select p.id, p.username, p.display_name, p.bio, p.avatar_url, p.country, p.is_verified,
         coalesce(m.interests, '{}'::text[]) as interests,
         coalesce(m.lifestyle_tags, '{}'::text[]) as lifestyle_tags,
         coalesce(m.personality_answers, '{}'::jsonb) as personality_answers,
         m.gender,
         case when m.birth_date is null then null else extract(year from age(current_date, m.birth_date))::integer end as age,
         m.relationship_intention,
         m.preferred_intentions
  from public.profiles p
  left join public.member_match_profiles m on m.user_id = p.id
  cross join me
  where p.id <> (select auth.uid())
    and p.is_discoverable = true
    and p.visibility in ('public','members')
    and (m.gender is null or m.gender = any(me.preferred_genders))
    and (me.gender is null or m.preferred_genders is null or me.gender = any(m.preferred_genders))
    and not exists (select 1 from public.profile_likes l where l.from_user_id = (select auth.uid()) and l.to_user_id = p.id)
    and not exists (select 1 from public.profile_passes x where x.from_user_id = (select auth.uid()) and x.to_user_id = p.id)
    and not exists (select 1 from public.user_blocks b where (b.blocker_id = (select auth.uid()) and b.blocked_user_id = p.id) or (b.blocker_id = p.id and b.blocked_user_id = (select auth.uid())))
    and (
      m.relationship_intention is null
      or (m.relationship_intention = 'both' and (m.preferred_intentions is null or m.preferred_intentions && me.preferred_intentions))
      or (m.relationship_intention <> 'both' and m.relationship_intention = any(me.preferred_intentions))
    )
    and (
      me.relationship_intention is null
      or (me.relationship_intention = 'both' and (m.preferred_intentions is null or me.preferred_intentions && m.preferred_intentions))
      or (me.relationship_intention <> 'both' and (m.preferred_intentions is null or me.relationship_intention = any(m.preferred_intentions)))
    )
), metrics as (
  select c.*,
    (select count(*)::numeric from (select unnest(c.interests) intersect select unnest(me.interests)) s) as shared_count,
    (select count(*)::numeric from (select unnest(c.interests) union select unnest(me.interests)) s) as interest_union,
    (select count(*)::numeric from jsonb_object_keys(me.personality_answers) as q(key) where c.personality_answers ? q.key) as personality_common,
    (select count(*)::numeric from jsonb_object_keys(me.personality_answers) as q(key) where c.personality_answers ? q.key and c.personality_answers->>q.key = me.personality_answers->>q.key) as personality_same,
    (select count(*)::numeric from (select unnest(c.lifestyle_tags) intersect select unnest(me.lifestyle_tags)) s) as lifestyle_shared,
    (select count(*)::numeric from (select unnest(c.lifestyle_tags) union select unnest(me.lifestyle_tags)) s) as lifestyle_union,
    case when me.relationship_intention is null or c.relationship_intention is null then null
         when me.relationship_intention = 'both' or c.relationship_intention = 'both' then 100
         else 100 end as intention_score,
    array(select unnest(c.interests) intersect select unnest(me.interests)) as common_interests
  from candidates c cross join me
), scored as (
  select m.*,
    round(
      coalesce((shared_count / nullif(interest_union,0))*100,0)*0.40 +
      coalesce((personality_same / nullif(personality_common,0))*100,0)*0.30 +
      coalesce((lifestyle_shared / nullif(lifestyle_union,0))*100,0)*0.15 +
      coalesce(intention_score,0)*0.15
    )::integer as score,
    array_remove(array[
      case when interest_union > 0 and shared_count > 0 then 'Shared interests' end,
      case when personality_common > 0 and personality_same > 0 then 'Similar personality' end,
      case when lifestyle_union > 0 and lifestyle_shared > 0 then 'Similar lifestyle' end,
      case when intention_score is not null then 'Compatible dating intentions' end
    ], null)::text[] as reasons
  from metrics m
), ranked as (
  select s.*, row_number() over(order by coalesce(s.score,0) desc, md5(s.id::text || current_date::text || (select auth.uid())::text)) as recommendation_rank
  from scored s
)
select r.id, r.username, r.display_name, r.bio, r.avatar_url, r.country, r.is_verified,
       coalesce(r.score,0), coalesce(r.common_interests,'{}'::text[]), coalesce(r.reasons,'{}'::text[]), r.recommendation_rank <= 5, r.gender, r.age
from ranked r
order by coalesce(r.score,0) desc, r.recommendation_rank;
$function$;

CREATE OR REPLACE FUNCTION public.get_amora_visible_profile_skin_selections(p_user_ids uuid[])
 RETURNS TABLE(user_id uuid, skin_id text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 with active_plans as (
  select distinct on (s.user_id) s.user_id,s.plan
  from public.membership_subscriptions s
  where s.status='active'
    and (s.current_period_start is null or s.current_period_start<=now())
    and (s.current_period_end is null or s.current_period_end>now())
  order by s.user_id,s.current_period_end desc nulls first,s.created_at desc
 )
 select sel.user_id,sel.skin_id
 from public.profile_skin_selections sel
 left join active_plans ap on ap.user_id=sel.user_id
 where public.is_amora_app_available()
   and sel.user_id=any(coalesce(p_user_ids,array[]::uuid[]))
   and (
     sel.user_id=(select auth.uid())
     or (
       public.is_amora_feature_enabled('discover_enabled')
       and exists (
        select 1 from public.profiles p
        where p.id=sel.user_id
          and p.is_discoverable=true
          and p.visibility=any(array['public','members']::text[])
       )
     )
   )
   and (
    sel.skin_id in ('classic-crown','modern-edge','star-glow','cherry-blossom','golden-star','ice-crystal')
    or (sel.skin_id in ('pink-hearts','rose-dream','love-glow','neon-heart','purple-galaxy','velvet-bloom','liquid-chrome','aurora-glass') and coalesce(ap.plan,'free') in ('plus','vip','premium'))
    or (sel.skin_id in ('royal-gold','dark-queen','golden-heart','neon-crown','fire-glow','black-luxury','rose-gold','neon-pulse') and coalesce(ap.plan,'free') in ('vip','premium'))
    or (sel.skin_id in ('crystal-aura','galaxy-dream','fire-phoenix','angel-wings','diamond-royale','aurora','celestial') and ap.plan='premium')
    or (sel.skin_id='obsidian-diamond' and exists (
      select 1 from public.profile_skin_purchases p
      where p.user_id=sel.user_id and p.skin_id='obsidian-diamond' and p.status='successful'
    ))
   );
$function$;
commit;


-- SOURCE: supabase/migrations/20261215045900_guard_discover_mutations.sql
-- SHA: a15fe48571bce4e9b06361073c66ba8f374da95c
-- Block Discover actions and boosts when Discover is switched off.
-- Members can still turn off approximate location sharing while Discover is unavailable.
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
begin
  if not public.is_amora_admin() and not public.is_amora_feature_enabled('discover_enabled') then
    raise exception 'Discover is temporarily unavailable.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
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
$function$;

CREATE OR REPLACE FUNCTION public.save_amora_discovery_location(p_latitude double precision, p_longitude double precision, p_share_approximate boolean DEFAULT false)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if coalesce(p_share_approximate,false) and not public.is_amora_admin()
     and not public.is_amora_feature_enabled('discover_enabled') then
    raise exception 'Discover is temporarily unavailable.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if p_latitude is null or p_longitude is null or p_latitude not between -90 and 90 or p_longitude not between -180 and 180 then
    raise exception 'Invalid location coordinates';
  end if;
  insert into public.member_discovery_locations(user_id, latitude, longitude, share_approximate, updated_at)
  values ((select auth.uid()), p_latitude, p_longitude, coalesce(p_share_approximate,false), now())
  on conflict (user_id) do update set latitude = excluded.latitude, longitude = excluded.longitude,
    share_approximate = excluded.share_approximate, updated_at = now();
end;
$function$;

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
begin
  if not public.is_amora_admin() and not public.is_amora_feature_enabled('discover_enabled') then
    raise exception 'Discover is temporarily unavailable.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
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
$function$;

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
begin
  if not public.is_amora_admin() and not public.is_amora_feature_enabled('discover_enabled') then
    raise exception 'Discover is temporarily unavailable.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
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
$function$;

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
begin
  if not public.is_amora_admin() and not public.is_amora_feature_enabled('discover_enabled') then
    raise exception 'Discover is temporarily unavailable.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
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
$function$;
commit;


-- SOURCE: supabase/migrations/20261215045937_storage_feature_and_maintenance_gates.sql
-- SHA: 436cc6cd2e13a2380aeacdfd7ac25c599f56235d
-- Apply maintenance and Moments feature gates to private object storage.
begin;

drop policy if exists amora_maintenance_gate_storage on storage.objects;
create policy amora_maintenance_gate_storage on storage.objects
 as restrictive for all to authenticated
 using (public.is_amora_app_available())
 with check (public.is_amora_app_available());

drop policy if exists amora_feature_moments_storage on storage.objects;
create policy amora_feature_moments_storage on storage.objects
 as restrictive for all to authenticated
 using (
  bucket_id <> 'moments'
  or public.is_amora_admin()
  or public.is_amora_feature_enabled('moments_enabled')
 )
 with check (
  bucket_id <> 'moments'
  or public.is_amora_admin()
  or public.is_amora_feature_enabled('moments_enabled')
 );

commit;


-- SOURCE: supabase/migrations/20261215050528_owner_premium_preview_entitlements.sql
-- SHA: c013a41865b689cc7eae9b3a00f3fcf1a23ca599
-- Give verified owner administrators Premium entitlements without payment,
-- and preserve owner preview access when a public feature is disabled.
begin;
CREATE OR REPLACE FUNCTION public.amora_current_membership_plan()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select case when public.is_amora_admin() then 'premium' else coalesce((
    select s.plan
    from public.membership_subscriptions s
    where s.user_id = (select auth.uid())
      and s.status = 'active'
      and (s.current_period_start is null or s.current_period_start <= now())
      and (s.current_period_end is null or s.current_period_end > now())
    order by s.current_period_end desc nulls first, s.created_at desc
    limit 1
  ), 'free') end;
$function$;

CREATE OR REPLACE FUNCTION public.get_amora_boosted_profile_ids()
 RETURNS TABLE(user_id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select distinct b.user_id
  from public.amora_profile_boosts b
  join public.profiles p on p.id = b.user_id
  where public.is_amora_app_available() and (public.is_amora_admin() or public.is_amora_feature_enabled('discover_enabled')) and b.starts_at <= now() and b.ends_at > now()
    and p.is_discoverable = true and p.visibility in ('public','members')
    and b.user_id <> (select auth.uid())
    and not exists (
      select 1 from public.user_blocks x
      where (x.blocker_id = b.user_id and x.blocked_user_id = (select auth.uid()))
         or (x.blocker_id = (select auth.uid()) and x.blocked_user_id = b.user_id)
    )
    and not exists (select 1 from public.profile_likes l where l.from_user_id = (select auth.uid()) and l.to_user_id = b.user_id)
    and not exists (select 1 from public.profile_passes x where x.from_user_id = (select auth.uid()) and x.to_user_id = b.user_id);
$function$;

CREATE OR REPLACE FUNCTION public.get_amora_community_member_counts(p_community_ids uuid[])
 RETURNS TABLE(community_id uuid, member_count bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  select m.community_id,count(*) from public.amora_community_members m
  join public.amora_communities c on c.id=m.community_id and c.is_active
  where auth.uid() is not null and public.is_amora_app_available() and (public.is_amora_admin() or public.is_amora_feature_enabled('communities_enabled')) and m.community_id=any(coalesce(p_community_ids,'{}'::uuid[]))
  group by m.community_id;
$function$;

CREATE OR REPLACE FUNCTION public.get_amora_event_rsvp_counts(p_event_ids uuid[])
 RETURNS TABLE(event_id uuid, going_count bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  select r.event_id,count(*)::bigint
  from public.amora_event_rsvps r
  join public.amora_events e on e.id=r.event_id
  where auth.uid() is not null
    and public.is_amora_app_available()
    and (public.is_amora_admin() or public.is_amora_feature_enabled('events_enabled'))
    and r.status='going'
    and e.status='planned'
    and e.starts_at>now()
    and r.event_id = any(coalesce(p_event_ids,'{}'::uuid[]))
  group by r.event_id;
$function$;

CREATE OR REPLACE FUNCTION public.get_amora_likes_received()
 RETURNS TABLE(id uuid, display_name text, username text, avatar_url text, country text, is_super_like boolean, liked_at timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select p.id, p.display_name, p.username, p.avatar_url, p.country,
         (s.id is not null) as is_super_like, l.created_at
  from public.profile_likes l
  join public.profiles p on p.id = l.from_user_id
  left join public.profile_super_likes s on s.from_user_id = l.from_user_id and s.to_user_id = l.to_user_id
  where public.is_amora_app_available() and (public.is_amora_admin() or public.is_amora_feature_enabled('discover_enabled'))
    and l.to_user_id = (select auth.uid())
    and p.is_discoverable = true and p.visibility in ('public','members')
    and not exists (select 1 from public.user_blocks b where (b.blocker_id = l.from_user_id and b.blocked_user_id = (select auth.uid())) or (b.blocker_id = (select auth.uid()) and b.blocked_user_id = l.from_user_id))
  order by l.created_at desc limit 50;
$function$;

CREATE OR REPLACE FUNCTION public.get_amora_nearby(p_radius_km integer DEFAULT 50)
 RETURNS TABLE(id uuid, display_name text, username text, avatar_url text, country text, distance_km integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with mine as (
    select latitude, longitude from public.member_discovery_locations where user_id = (select auth.uid()) and public.is_amora_app_available() and (public.is_amora_admin() or public.is_amora_feature_enabled('discover_enabled'))
  ), distances as (
    select p.id, p.display_name, p.username, p.avatar_url, p.country,
      6371 * 2 * asin(sqrt(
        power(sin(radians(l.latitude - mine.latitude) / 2), 2) +
        cos(radians(mine.latitude)) * cos(radians(l.latitude)) *
        power(sin(radians(l.longitude - mine.longitude) / 2), 2)
      )) as exact_distance
    from mine
    join public.member_discovery_locations l on l.share_approximate = true and l.user_id <> (select auth.uid())
    join public.profiles p on p.id = l.user_id and p.is_discoverable = true and p.visibility in ('public','members')
    where not exists (select 1 from public.user_blocks b where (b.blocker_id = l.user_id and b.blocked_user_id = (select auth.uid())) or (b.blocker_id = (select auth.uid()) and b.blocked_user_id = l.user_id))
      and not exists (select 1 from public.profile_likes x where x.from_user_id = (select auth.uid()) and x.to_user_id = l.user_id)
      and not exists (select 1 from public.profile_passes x where x.from_user_id = (select auth.uid()) and x.to_user_id = l.user_id)
  )
  select d.id, d.display_name, d.username, d.avatar_url, d.country,
         (round(d.exact_distance / 5.0) * 5)::integer
  from distances d
  where d.exact_distance <= greatest(1, least(coalesce(p_radius_km,50),200))
  order by d.exact_distance asc limit 50;
$function$;

CREATE OR REPLACE FUNCTION public.get_amora_recommendations()
 RETURNS TABLE(id uuid, username text, display_name text, bio text, avatar_url text, country text, is_verified boolean, compatibility_score integer, shared_interests text[], match_reasons text[], is_daily_pick boolean, gender text, age integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
with me as (
  select * from public.member_match_profiles where user_id = (select auth.uid()) and public.is_amora_app_available() and (public.is_amora_admin() or public.is_amora_feature_enabled('discover_enabled'))
), candidates as (
  select p.id, p.username, p.display_name, p.bio, p.avatar_url, p.country, p.is_verified,
         coalesce(m.interests, '{}'::text[]) as interests,
         coalesce(m.lifestyle_tags, '{}'::text[]) as lifestyle_tags,
         coalesce(m.personality_answers, '{}'::jsonb) as personality_answers,
         m.gender,
         case when m.birth_date is null then null else extract(year from age(current_date, m.birth_date))::integer end as age,
         m.relationship_intention,
         m.preferred_intentions
  from public.profiles p
  left join public.member_match_profiles m on m.user_id = p.id
  cross join me
  where p.id <> (select auth.uid())
    and p.is_discoverable = true
    and p.visibility in ('public','members')
    and (m.gender is null or m.gender = any(me.preferred_genders))
    and (me.gender is null or m.preferred_genders is null or me.gender = any(m.preferred_genders))
    and not exists (select 1 from public.profile_likes l where l.from_user_id = (select auth.uid()) and l.to_user_id = p.id)
    and not exists (select 1 from public.profile_passes x where x.from_user_id = (select auth.uid()) and x.to_user_id = p.id)
    and not exists (select 1 from public.user_blocks b where (b.blocker_id = (select auth.uid()) and b.blocked_user_id = p.id) or (b.blocker_id = p.id and b.blocked_user_id = (select auth.uid())))
    and (
      m.relationship_intention is null
      or (m.relationship_intention = 'both' and (m.preferred_intentions is null or m.preferred_intentions && me.preferred_intentions))
      or (m.relationship_intention <> 'both' and m.relationship_intention = any(me.preferred_intentions))
    )
    and (
      me.relationship_intention is null
      or (me.relationship_intention = 'both' and (m.preferred_intentions is null or me.preferred_intentions && m.preferred_intentions))
      or (me.relationship_intention <> 'both' and (m.preferred_intentions is null or me.relationship_intention = any(m.preferred_intentions)))
    )
), metrics as (
  select c.*,
    (select count(*)::numeric from (select unnest(c.interests) intersect select unnest(me.interests)) s) as shared_count,
    (select count(*)::numeric from (select unnest(c.interests) union select unnest(me.interests)) s) as interest_union,
    (select count(*)::numeric from jsonb_object_keys(me.personality_answers) as q(key) where c.personality_answers ? q.key) as personality_common,
    (select count(*)::numeric from jsonb_object_keys(me.personality_answers) as q(key) where c.personality_answers ? q.key and c.personality_answers->>q.key = me.personality_answers->>q.key) as personality_same,
    (select count(*)::numeric from (select unnest(c.lifestyle_tags) intersect select unnest(me.lifestyle_tags)) s) as lifestyle_shared,
    (select count(*)::numeric from (select unnest(c.lifestyle_tags) union select unnest(me.lifestyle_tags)) s) as lifestyle_union,
    case when me.relationship_intention is null or c.relationship_intention is null then null
         when me.relationship_intention = 'both' or c.relationship_intention = 'both' then 100
         else 100 end as intention_score,
    array(select unnest(c.interests) intersect select unnest(me.interests)) as common_interests
  from candidates c cross join me
), scored as (
  select m.*,
    round(
      coalesce((shared_count / nullif(interest_union,0))*100,0)*0.40 +
      coalesce((personality_same / nullif(personality_common,0))*100,0)*0.30 +
      coalesce((lifestyle_shared / nullif(lifestyle_union,0))*100,0)*0.15 +
      coalesce(intention_score,0)*0.15
    )::integer as score,
    array_remove(array[
      case when interest_union > 0 and shared_count > 0 then 'Shared interests' end,
      case when personality_common > 0 and personality_same > 0 then 'Similar personality' end,
      case when lifestyle_union > 0 and lifestyle_shared > 0 then 'Similar lifestyle' end,
      case when intention_score is not null then 'Compatible dating intentions' end
    ], null)::text[] as reasons
  from metrics m
), ranked as (
  select s.*, row_number() over(order by coalesce(s.score,0) desc, md5(s.id::text || current_date::text || (select auth.uid())::text)) as recommendation_rank
  from scored s
)
select r.id, r.username, r.display_name, r.bio, r.avatar_url, r.country, r.is_verified,
       coalesce(r.score,0), coalesce(r.common_interests,'{}'::text[]), coalesce(r.reasons,'{}'::text[]), r.recommendation_rank <= 5, r.gender, r.age
from ranked r
order by coalesce(r.score,0) desc, r.recommendation_rank;
$function$;

CREATE OR REPLACE FUNCTION public.get_amora_visible_profile_skin_selections(p_user_ids uuid[])
 RETURNS TABLE(user_id uuid, skin_id text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 with active_plans as (
  select distinct on (s.user_id) s.user_id,s.plan
  from public.membership_subscriptions s
  where s.status='active'
    and (s.current_period_start is null or s.current_period_start<=now())
    and (s.current_period_end is null or s.current_period_end>now())
  order by s.user_id,s.current_period_end desc nulls first,s.created_at desc
 )
 select sel.user_id,sel.skin_id
 from public.profile_skin_selections sel
 left join active_plans ap on ap.user_id=sel.user_id
 where public.is_amora_app_available()
   and sel.user_id=any(coalesce(p_user_ids,array[]::uuid[]))
   and (
     sel.user_id=(select auth.uid())
     or public.is_amora_admin()
     or (
       public.is_amora_feature_enabled('discover_enabled')
       and exists (
        select 1 from public.profiles p
        where p.id=sel.user_id
          and p.is_discoverable=true
          and p.visibility=any(array['public','members']::text[])
       )
     )
   )
   and (
    sel.skin_id in ('classic-crown','modern-edge','star-glow','cherry-blossom','golden-star','ice-crystal')
    or (sel.skin_id in ('pink-hearts','rose-dream','love-glow','neon-heart','purple-galaxy','velvet-bloom','liquid-chrome','aurora-glass') and coalesce(ap.plan,'free') in ('plus','vip','premium'))
    or (sel.skin_id in ('royal-gold','dark-queen','golden-heart','neon-crown','fire-glow','black-luxury','rose-gold','neon-pulse') and coalesce(ap.plan,'free') in ('vip','premium'))
    or (sel.skin_id in ('crystal-aura','galaxy-dream','fire-phoenix','angel-wings','diamond-royale','aurora','celestial') and ap.plan='premium')
    or (sel.skin_id='obsidian-diamond' and (public.is_amora_admin() or exists (
      select 1 from public.profile_skin_purchases p
      where p.user_id=sel.user_id and p.skin_id='obsidian-diamond' and p.status='successful'
    )))
   );
$function$;

CREATE OR REPLACE FUNCTION public.select_amora_profile_skin(p_skin_id text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_plan text;
  v_allowed boolean := false;
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if (select auth.uid()) is null then raise exception 'Please log in first.'; end if;
  if p_skin_id = 'obsidian-diamond' then
    select public.is_amora_admin() or exists (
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
$function$;
commit;


-- Private profile-media reads depend on the feature/app-availability helpers
-- introduced in this bundle. The bucket itself is created earlier with public=false.
drop policy if exists "Amora profile media visible to permitted members" on storage.objects;
create policy "Amora profile media visible to permitted members"
on storage.objects for select to authenticated
using (
 bucket_id='profile-media'
 and (
  exists (
   select 1 from public.member_profile_gallery g
   where g.storage_path=objects.name
     and (
       g.user_id=(select auth.uid())
       or public.is_amora_admin()
       or (
         public.is_amora_app_available()
         and public.is_amora_feature_enabled('discover_enabled')
         and exists (
           select 1 from public.profiles p
           where p.id=g.user_id
             and p.is_discoverable=true
             and p.visibility in ('public','members')
             and (
               coalesce(p.incognito_enabled,false)=false
               or exists(select 1 from public.profile_likes l where l.from_user_id=p.id and l.to_user_id=(select auth.uid()))
               or exists(select 1 from public.matches m where (m.user_a=p.id and m.user_b=(select auth.uid())) or (m.user_b=p.id and m.user_a=(select auth.uid())))
             )
             and not exists(select 1 from public.user_blocks b where (b.blocker_id=p.id and b.blocked_user_id=(select auth.uid())) or (b.blocker_id=(select auth.uid()) and b.blocked_user_id=p.id))
         )
       )
     )
  )
  or exists (
   select 1 from public.member_profile_public_details d
   join public.profiles p on p.id=d.user_id
   where d.voice_intro_path=objects.name
     and (
       d.user_id=(select auth.uid())
       or public.is_amora_admin()
       or (
         public.is_amora_app_available()
         and public.is_amora_feature_enabled('discover_enabled')
         and p.is_discoverable=true
         and p.visibility in ('public','members')
         and coalesce(p.incognito_enabled,false)=false
         and not exists(select 1 from public.user_blocks b where (b.blocker_id=p.id and b.blocked_user_id=(select auth.uid())) or (b.blocker_id=(select auth.uid()) and b.blocked_user_id=p.id))
       )
     )
  )
 )
);

