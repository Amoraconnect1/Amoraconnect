-- AmoraConnect production compatibility candidate 07/07 — DRAFT, STAGING ONLY.
-- Source migrations 73–80 of the 80 post-baseline migrations, exact source order.
-- Core schema snapshot intentionally excluded; this is not approved for production.
-- SOURCE: supabase/migrations/20261215214907_add_astrology_compatibility_lookup.sql
-- SHA: de9b70ba16e6b04df2935bea2220fd83a5de0366
create or replace function public.get_amora_astrology_compatibility(p_user_ids uuid[])
returns table(user_id uuid,zodiac_sign text,is_compatible boolean)
language sql
stable
security definer
set search_path = ''
as $function$
with me as (
  select m.birth_date,
    case
      when (extract(month from m.birth_date)=3 and extract(day from m.birth_date)>=21) or (extract(month from m.birth_date)=4 and extract(day from m.birth_date)<=19) then 'Aries'
      when (extract(month from m.birth_date)=4 and extract(day from m.birth_date)>=20) or (extract(month from m.birth_date)=5 and extract(day from m.birth_date)<=20) then 'Taurus'
      when (extract(month from m.birth_date)=5 and extract(day from m.birth_date)>=21) or (extract(month from m.birth_date)=6 and extract(day from m.birth_date)<=20) then 'Gemini'
      when (extract(month from m.birth_date)=6 and extract(day from m.birth_date)>=21) or (extract(month from m.birth_date)=7 and extract(day from m.birth_date)<=22) then 'Cancer'
      when (extract(month from m.birth_date)=7 and extract(day from m.birth_date)>=23) or (extract(month from m.birth_date)=8 and extract(day from m.birth_date)<=22) then 'Leo'
      when (extract(month from m.birth_date)=8 and extract(day from m.birth_date)>=23) or (extract(month from m.birth_date)=9 and extract(day from m.birth_date)<=22) then 'Virgo'
      when (extract(month from m.birth_date)=9 and extract(day from m.birth_date)>=23) or (extract(month from m.birth_date)=10 and extract(day from m.birth_date)<=22) then 'Libra'
      when (extract(month from m.birth_date)=10 and extract(day from m.birth_date)>=23) or (extract(month from m.birth_date)=11 and extract(day from m.birth_date)<=21) then 'Scorpio'
      when (extract(month from m.birth_date)=11 and extract(day from m.birth_date)>=22) or (extract(month from m.birth_date)=12 and extract(day from m.birth_date)<=21) then 'Sagittarius'
      when (extract(month from m.birth_date)=12 and extract(day from m.birth_date)>=22) or (extract(month from m.birth_date)=1 and extract(day from m.birth_date)<=19) then 'Capricorn'
      when (extract(month from m.birth_date)=1 and extract(day from m.birth_date)>=20) or (extract(month from m.birth_date)=2 and extract(day from m.birth_date)<=18) then 'Aquarius'
      else 'Pisces'
    end as sign
  from public.member_match_profiles m
  where m.user_id=(select auth.uid())
), candidates as (
  select p.id,m.birth_date,
    case
      when (extract(month from m.birth_date)=3 and extract(day from m.birth_date)>=21) or (extract(month from m.birth_date)=4 and extract(day from m.birth_date)<=19) then 'Aries'
      when (extract(month from m.birth_date)=4 and extract(day from m.birth_date)>=20) or (extract(month from m.birth_date)=5 and extract(day from m.birth_date)<=20) then 'Taurus'
      when (extract(month from m.birth_date)=5 and extract(day from m.birth_date)>=21) or (extract(month from m.birth_date)=6 and extract(day from m.birth_date)<=20) then 'Gemini'
      when (extract(month from m.birth_date)=6 and extract(day from m.birth_date)>=21) or (extract(month from m.birth_date)=7 and extract(day from m.birth_date)<=22) then 'Cancer'
      when (extract(month from m.birth_date)=7 and extract(day from m.birth_date)>=23) or (extract(month from m.birth_date)=8 and extract(day from m.birth_date)<=22) then 'Leo'
      when (extract(month from m.birth_date)=8 and extract(day from m.birth_date)>=23) or (extract(month from m.birth_date)=9 and extract(day from m.birth_date)<=22) then 'Virgo'
      when (extract(month from m.birth_date)=9 and extract(day from m.birth_date)>=23) or (extract(month from m.birth_date)=10 and extract(day from m.birth_date)<=22) then 'Libra'
      when (extract(month from m.birth_date)=10 and extract(day from m.birth_date)>=23) or (extract(month from m.birth_date)=11 and extract(day from m.birth_date)<=21) then 'Scorpio'
      when (extract(month from m.birth_date)=11 and extract(day from m.birth_date)>=22) or (extract(month from m.birth_date)=12 and extract(day from m.birth_date)<=21) then 'Sagittarius'
      when (extract(month from m.birth_date)=12 and extract(day from m.birth_date)>=22) or (extract(month from m.birth_date)=1 and extract(day from m.birth_date)<=19) then 'Capricorn'
      when (extract(month from m.birth_date)=1 and extract(day from m.birth_date)>=20) or (extract(month from m.birth_date)=2 and extract(day from m.birth_date)<=18) then 'Aquarius'
      else 'Pisces'
    end as sign
  from public.profiles p
  join public.member_match_profiles m on m.user_id=p.id
  where p.id=any(coalesce(p_user_ids,'{}'::uuid[]))
    and p.id<>(select auth.uid())
    and p.is_discoverable=true
    and coalesce(p.incognito_enabled,false)=false
    and p.visibility in ('public','members')
    and not exists (
      select 1 from public.user_blocks b
      where (b.blocker_id=p.id and b.blocked_user_id=(select auth.uid()))
         or (b.blocker_id=(select auth.uid()) and b.blocked_user_id=p.id)
    )
), elements as (
  select c.id,c.sign,
    case when c.sign in ('Aries','Leo','Sagittarius') then 'fire'
         when c.sign in ('Taurus','Virgo','Capricorn') then 'earth'
         when c.sign in ('Gemini','Libra','Aquarius') then 'air'
         else 'water' end as candidate_element,
    case when me.sign in ('Aries','Leo','Sagittarius') then 'fire'
         when me.sign in ('Taurus','Virgo','Capricorn') then 'earth'
         when me.sign in ('Gemini','Libra','Aquarius') then 'air'
         else 'water' end as my_element
  from candidates c cross join me
)
select e.id,e.sign,
  (e.my_element=e.candidate_element
    or (e.my_element in ('fire','air') and e.candidate_element in ('fire','air'))
    or (e.my_element in ('earth','water') and e.candidate_element in ('earth','water'))) as is_compatible
from elements e;
$function$;

revoke all on function public.get_amora_astrology_compatibility(uuid[]) from public,anon;
grant execute on function public.get_amora_astrology_compatibility(uuid[]) to authenticated;


-- SOURCE: supabase/migrations/20261215215104_limit_astrology_to_visible_adult_profiles.sql
-- SHA: a6119c23a8882c0f6cc7c21300f6a6b41b368a8e
create or replace function public.get_amora_astrology_compatibility(p_user_ids uuid[])
returns table(user_id uuid,zodiac_sign text,is_compatible boolean)
language sql
stable
security definer
set search_path = ''
as $function$
with me as (
  select m.birth_date,
    case
      when (extract(month from m.birth_date)=3 and extract(day from m.birth_date)>=21) or (extract(month from m.birth_date)=4 and extract(day from m.birth_date)<=19) then 'Aries'
      when (extract(month from m.birth_date)=4 and extract(day from m.birth_date)>=20) or (extract(month from m.birth_date)=5 and extract(day from m.birth_date)<=20) then 'Taurus'
      when (extract(month from m.birth_date)=5 and extract(day from m.birth_date)>=21) or (extract(month from m.birth_date)=6 and extract(day from m.birth_date)<=20) then 'Gemini'
      when (extract(month from m.birth_date)=6 and extract(day from m.birth_date)>=21) or (extract(month from m.birth_date)=7 and extract(day from m.birth_date)<=22) then 'Cancer'
      when (extract(month from m.birth_date)=7 and extract(day from m.birth_date)>=23) or (extract(month from m.birth_date)=8 and extract(day from m.birth_date)<=22) then 'Leo'
      when (extract(month from m.birth_date)=8 and extract(day from m.birth_date)>=23) or (extract(month from m.birth_date)=9 and extract(day from m.birth_date)<=22) then 'Virgo'
      when (extract(month from m.birth_date)=9 and extract(day from m.birth_date)>=23) or (extract(month from m.birth_date)=10 and extract(day from m.birth_date)<=22) then 'Libra'
      when (extract(month from m.birth_date)=10 and extract(day from m.birth_date)>=23) or (extract(month from m.birth_date)=11 and extract(day from m.birth_date)<=21) then 'Scorpio'
      when (extract(month from m.birth_date)=11 and extract(day from m.birth_date)>=22) or (extract(month from m.birth_date)=12 and extract(day from m.birth_date)<=21) then 'Sagittarius'
      when (extract(month from m.birth_date)=12 and extract(day from m.birth_date)>=22) or (extract(month from m.birth_date)=1 and extract(day from m.birth_date)<=19) then 'Capricorn'
      when (extract(month from m.birth_date)=1 and extract(day from m.birth_date)>=20) or (extract(month from m.birth_date)=2 and extract(day from m.birth_date)<=18) then 'Aquarius'
      else 'Pisces'
    end as sign
  from public.member_match_profiles m
  join public.private_user_details d on d.user_id=m.user_id
  where m.user_id=(select auth.uid())
    and public.is_amora_app_available()
    and (public.is_amora_admin() or public.is_amora_feature_enabled('discover_enabled'))
    and m.birth_date is not null
    and d.date_of_birth <= (current_date - interval '18 years')::date
), candidates as (
  select p.id,m.birth_date,
    case
      when (extract(month from m.birth_date)=3 and extract(day from m.birth_date)>=21) or (extract(month from m.birth_date)=4 and extract(day from m.birth_date)<=19) then 'Aries'
      when (extract(month from m.birth_date)=4 and extract(day from m.birth_date)>=20) or (extract(month from m.birth_date)=5 and extract(day from m.birth_date)<=20) then 'Taurus'
      when (extract(month from m.birth_date)=5 and extract(day from m.birth_date)>=21) or (extract(month from m.birth_date)=6 and extract(day from m.birth_date)<=20) then 'Gemini'
      when (extract(month from m.birth_date)=6 and extract(day from m.birth_date)>=21) or (extract(month from m.birth_date)=7 and extract(day from m.birth_date)<=22) then 'Cancer'
      when (extract(month from m.birth_date)=7 and extract(day from m.birth_date)>=23) or (extract(month from m.birth_date)=8 and extract(day from m.birth_date)<=22) then 'Leo'
      when (extract(month from m.birth_date)=8 and extract(day from m.birth_date)>=23) or (extract(month from m.birth_date)=9 and extract(day from m.birth_date)<=22) then 'Virgo'
      when (extract(month from m.birth_date)=9 and extract(day from m.birth_date)>=23) or (extract(month from m.birth_date)=10 and extract(day from m.birth_date)<=22) then 'Libra'
      when (extract(month from m.birth_date)=10 and extract(day from m.birth_date)>=23) or (extract(month from m.birth_date)=11 and extract(day from m.birth_date)<=21) then 'Scorpio'
      when (extract(month from m.birth_date)=11 and extract(day from m.birth_date)>=22) or (extract(month from m.birth_date)=12 and extract(day from m.birth_date)<=21) then 'Sagittarius'
      when (extract(month from m.birth_date)=12 and extract(day from m.birth_date)>=22) or (extract(month from m.birth_date)=1 and extract(day from m.birth_date)<=19) then 'Capricorn'
      when (extract(month from m.birth_date)=1 and extract(day from m.birth_date)>=20) or (extract(month from m.birth_date)=2 and extract(day from m.birth_date)<=18) then 'Aquarius'
      else 'Pisces'
    end as sign
  from public.profiles p
  join public.member_match_profiles m on m.user_id=p.id
  join public.private_user_details d on d.user_id=p.id
  where p.id=any(coalesce(p_user_ids,'{}'::uuid[]))
    and p.id<>(select auth.uid())
    and p.is_discoverable=true
    and coalesce(p.incognito_enabled,false)=false
    and p.visibility in ('public','members')
    and m.birth_date is not null
    and d.date_of_birth <= (current_date - interval '18 years')::date
    and not exists (
      select 1 from public.user_blocks b
      where (b.blocker_id=p.id and b.blocked_user_id=(select auth.uid()))
         or (b.blocker_id=(select auth.uid()) and b.blocked_user_id=p.id)
    )
), elements as (
  select c.id,c.sign,
    case when c.sign in ('Aries','Leo','Sagittarius') then 'fire'
         when c.sign in ('Taurus','Virgo','Capricorn') then 'earth'
         when c.sign in ('Gemini','Libra','Aquarius') then 'air'
         else 'water' end as candidate_element,
    case when me.sign in ('Aries','Leo','Sagittarius') then 'fire'
         when me.sign in ('Taurus','Virgo','Capricorn') then 'earth'
         when me.sign in ('Gemini','Libra','Aquarius') then 'air'
         else 'water' end as my_element
  from candidates c cross join me
)
select e.id,e.sign,
  (e.my_element=e.candidate_element
    or (e.my_element in ('fire','air') and e.candidate_element in ('fire','air'))
    or (e.my_element in ('earth','water') and e.candidate_element in ('earth','water'))) as is_compatible
from elements e;
$function$;


-- SOURCE: supabase/migrations/20261215215141_remove_duplicate_match_notifications_trigger.sql
-- SHA: 1a4e341140b6f044c3fcf092add72fc0def0a0dc
drop trigger if exists on_match_create_notifications on public.matches;


-- SOURCE: supabase/migrations/20261215215206_cancel_speed_dates_after_member_block.sql
-- SHA: 806d2a376446318cbb4860158fc9e81b1030907a
create or replace function public.get_amora_speed_date_status()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user uuid := (select auth.uid());
  v_session public.amora_speed_date_sessions%rowtype;
  v_partner uuid;
  v_partner_name text;
  v_partner_avatar text;
  v_has_session boolean := false;
begin
  if v_user is null then raise exception 'Please sign in first.'; end if;
  if not public.is_amora_app_available()
     or not public.is_amora_feature_enabled('discover_enabled') then
    return jsonb_build_object('state','unavailable');
  end if;

  update public.amora_speed_date_sessions s
  set status='cancelled',decision_expires_at=null
  where s.status in ('active','awaiting_decision')
    and (s.participant_a=v_user or s.participant_b=v_user)
    and exists (
      select 1 from public.user_blocks b
      where (b.blocker_id=s.participant_a and b.blocked_user_id=s.participant_b)
         or (b.blocker_id=s.participant_b and b.blocked_user_id=s.participant_a)
    );

  update public.amora_speed_date_sessions
  set status='awaiting_decision', decision_expires_at=now()+interval '2 minutes'
  where status='active' and ends_at<=now()
    and (participant_a=v_user or participant_b=v_user);

  update public.amora_speed_date_sessions
  set status='expired'
  where status='awaiting_decision' and decision_expires_at<=now()
    and (participant_a=v_user or participant_b=v_user);

  select * into v_session
  from public.amora_speed_date_sessions s
  where s.participant_a=v_user or s.participant_b=v_user
  order by s.created_at desc limit 1;
  v_has_session:=found;

  if v_has_session and v_session.status in ('active','awaiting_decision') then
    v_partner:=case when v_session.participant_a=v_user then v_session.participant_b else v_session.participant_a end;
    select p.display_name,p.avatar_url into v_partner_name,v_partner_avatar
    from public.profiles p where p.id=v_partner;
    return jsonb_build_object(
      'state','session','session_id',v_session.id,'status',v_session.status,
      'participant_a',v_session.participant_a,'partner_id',v_partner,
      'partner_name',v_partner_name,'partner_avatar_url',v_partner_avatar,
      'ends_at',v_session.ends_at,'decision_expires_at',v_session.decision_expires_at,
      'liked_by_me',case when v_session.participant_a=v_user then v_session.participant_a_liked else v_session.participant_b_liked end,
      'liked_by_them',case when v_session.participant_a=v_user then v_session.participant_b_liked else v_session.participant_a_liked end
    );
  end if;

  if exists(select 1 from public.amora_speed_date_queue q where q.user_id=v_user and q.expires_at>now()) then
    return jsonb_build_object('state','waiting');
  end if;
  delete from public.amora_speed_date_queue where user_id=v_user;

  if v_has_session then
    return jsonb_build_object('state',v_session.status,'session_id',v_session.id,'match_id',v_session.match_id);
  end if;
  return jsonb_build_object('state','idle');
end;
$function$;


-- SOURCE: supabase/migrations/20261216063554_add_missing_foreign_key_indexes.sql
-- SHA: 68a7460ee6c79fb4c2e0a7864b9e4ed281623ea4
create index if not exists idx_amora_admin_activity_log_actor_id on public.amora_admin_activity_log (actor_id);
create index if not exists idx_amora_admin_activity_log_ticket_id on public.amora_admin_activity_log (ticket_id);
create index if not exists idx_amora_admin_staff_permissions_granted_by on public.amora_admin_staff_permissions (granted_by);
create index if not exists idx_amora_communities_created_by on public.amora_communities (created_by);
create index if not exists idx_amora_community_posts_user_id on public.amora_community_posts (user_id);
create index if not exists idx_amora_global_settings_updated_by on public.amora_global_settings (updated_by);
create index if not exists idx_amora_group_dates_host_user_id on public.amora_group_dates (host_user_id);
create index if not exists idx_amora_music_shares_user_id on public.amora_music_shares (user_id);
create index if not exists idx_amora_profile_boosts_user_id on public.amora_profile_boosts (user_id);
create index if not exists idx_amora_risk_flags_reviewer_id on public.amora_risk_flags (reviewer_id);
create index if not exists idx_amora_speed_date_sessions_match_id on public.amora_speed_date_sessions (match_id);
create index if not exists idx_amora_support_ticket_audit_actor_id on public.amora_support_ticket_audit (actor_id);
create index if not exists idx_amora_support_ticket_audit_ticket_id on public.amora_support_ticket_audit (ticket_id);
create index if not exists idx_member_reports_reporter_id on public.member_reports (reporter_id);
create index if not exists idx_member_reports_reviewed_by on public.member_reports (reviewed_by);
create index if not exists idx_message_reactions_user_id on public.message_reactions (user_id);
create index if not exists idx_notifications_community_id on public.notifications (community_id);
create index if not exists idx_notifications_event_id on public.notifications (event_id);
create index if not exists idx_notifications_moment_id on public.notifications (moment_id);
create index if not exists idx_notifications_music_share_id on public.notifications (music_share_id);
create index if not exists idx_profile_super_likes_to_user_id on public.profile_super_likes (to_user_id);
create index if not exists idx_verification_requests_reviewer_id on public.verification_requests (reviewer_id);


-- SOURCE: supabase/migrations/20261216063710_consolidate_member_profile_and_payment_policies.sql
-- SHA: f742c23c6922006ab448a6f42b09ae57198bcd54
-- Consolidate duplicate SELECT policies so admin/member access is explicit.
drop policy if exists "Amora admins can read all membership payments" on public.membership_payments;
drop policy if exists "Members can read their own payments" on public.membership_payments;
create policy "Members and admins can read membership payments"
on public.membership_payments for select to authenticated
using (public.is_amora_admin() or user_id = (select auth.uid()));

drop policy if exists "Amora admins can read all membership subscriptions" on public.membership_subscriptions;
drop policy if exists "Members can read their own subscriptions" on public.membership_subscriptions;
create policy "Members and admins can read membership subscriptions"
on public.membership_subscriptions for select to authenticated
using (public.is_amora_admin() or user_id = (select auth.uid()));

drop policy if exists "Amora admins can read all skin purchases" on public.profile_skin_purchases;
drop policy if exists "Users can view their own skin purchases" on public.profile_skin_purchases;
create policy "Members and admins can read skin purchases"
on public.profile_skin_purchases for select to authenticated
using (public.is_amora_admin() or user_id = (select auth.uid()));

-- Keep profile visibility in one SELECT policy so maintenance and Discover
-- feature flags cannot be bypassed by another permissive policy.
drop policy if exists "amora_maintenance_gate" on public.profiles;
drop policy if exists "Users can view discoverable member profiles" on public.profiles;
drop policy if exists "amora_feature_discover_profiles" on public.profiles;
drop policy if exists "Users can update their own profile" on public.profiles;

create policy "Members can read permitted profiles"
on public.profiles for select to authenticated
using (
  id = (select auth.uid())
  or public.is_amora_admin()
  or (
    public.is_amora_app_available()
    and public.is_amora_feature_enabled('discover_enabled')
    and is_discoverable = true
    and visibility = any (array['public','members']::text[])
    and (
      coalesce(incognito_enabled,false) = false
      or exists (
        select 1 from public.profile_likes l
        where l.from_user_id = profiles.id
          and l.to_user_id = (select auth.uid())
      )
      or exists (
        select 1 from public.matches m
        where (m.user_a = profiles.id and m.user_b = (select auth.uid()))
           or (m.user_b = profiles.id and m.user_a = (select auth.uid()))
      )
    )
    and not exists (
      select 1 from public.user_blocks b
      where (b.blocker_id=profiles.id and b.blocked_user_id=(select auth.uid()))
         or (b.blocker_id=(select auth.uid()) and b.blocked_user_id=profiles.id)
    )
  )
);

create policy "Members can update own profile and admins can update profiles"
on public.profiles for update to authenticated
using (
  public.is_amora_app_available()
  and (id = (select auth.uid()) or public.is_amora_admin())
)
with check (
  public.is_amora_app_available()
  and (id = (select auth.uid()) or public.is_amora_admin())
);


-- SOURCE: supabase/migrations/20261216072844_prevent_duplicate_username_signup_failures.sql
-- SHA: 5cb8970d64589c9ff2a72e71493a9d94e09ec211
create or replace function public.is_amora_username_available(p_username text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select
    coalesce(p_username, '') ~ '^[A-Za-z0-9_]{3,20}$'
    and not exists (
      select 1
      from public.profiles p
      where lower(p.username) = lower(btrim(p_username))
    );
$function$;

revoke all on function public.is_amora_username_available(text) from public;
grant execute on function public.is_amora_username_available(text) to anon, authenticated;

create or replace function private.handle_new_amora_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_username text;
  v_display_name text;
  v_dob date;
  v_dob_text text;
  v_constraint_name text;
begin
  v_username := lower(btrim(coalesce(new.raw_user_meta_data ->> 'username', '')));
  v_display_name := btrim(coalesce(new.raw_user_meta_data ->> 'display_name', ''));
  v_dob_text := btrim(coalesce(new.raw_user_meta_data ->> 'date_of_birth', ''));

  if v_username !~ '^[a-z0-9_]{3,20}$' then
    raise exception 'Choose a username of 3–20 characters using letters, numbers, or underscores.';
  end if;

  if char_length(v_display_name) < 1 or char_length(v_display_name) > 40 then
    raise exception 'Display name must be between 1 and 40 characters.';
  end if;

  if v_dob_text !~ '^\\d{4}-\\d{2}-\\d{2}$' then
    raise exception 'Date of birth is required in YYYY-MM-DD format.';
  end if;

  begin
    v_dob := v_dob_text::date;
  exception when others then
    raise exception 'Enter a valid date of birth.';
  end;

  if v_dob > (current_date - interval '18 years')::date then
    raise exception 'Amora is for adults aged 18 and over.';
  end if;

  begin
    insert into public.profiles (id, username, display_name)
    values (new.id, v_username, v_display_name);
  exception when unique_violation then
    get stacked diagnostics v_constraint_name = constraint_name;
    if v_constraint_name = 'profiles_username_lower_unique' then
      raise exception using
        message = 'That username is already taken. Please choose another one.',
        errcode = '23505',
        constraint = 'profiles_username_lower_unique';
    end if;
    raise;
  end;

  insert into public.private_user_details (user_id, date_of_birth)
  values (new.id, v_dob);

  return new;
end;
$function$;


-- SOURCE: supabase/migrations/20261216072912_correct_signup_date_validation_regex.sql
-- SHA: 4cfe7ab39e70f498af88a81d14a2f5cec3e05ed0
create or replace function private.handle_new_amora_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_username text;
  v_display_name text;
  v_dob date;
  v_dob_text text;
  v_constraint_name text;
begin
  v_username := lower(btrim(coalesce(new.raw_user_meta_data ->> 'username', '')));
  v_display_name := btrim(coalesce(new.raw_user_meta_data ->> 'display_name', ''));
  v_dob_text := btrim(coalesce(new.raw_user_meta_data ->> 'date_of_birth', ''));

  if v_username !~ '^[a-z0-9_]{3,20}$' then
    raise exception 'Choose a username of 3–20 characters using letters, numbers, or underscores.';
  end if;

  if char_length(v_display_name) < 1 or char_length(v_display_name) > 40 then
    raise exception 'Display name must be between 1 and 40 characters.';
  end if;

  if v_dob_text !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then
    raise exception 'Date of birth is required in YYYY-MM-DD format.';
  end if;

  begin
    v_dob := v_dob_text::date;
  exception when others then
    raise exception 'Enter a valid date of birth.';
  end;

  if v_dob > (current_date - interval '18 years')::date then
    raise exception 'Amora is for adults aged 18 and over.';
  end if;

  begin
    insert into public.profiles (id, username, display_name)
    values (new.id, v_username, v_display_name);
  exception when unique_violation then
    get stacked diagnostics v_constraint_name = constraint_name;
    if v_constraint_name = 'profiles_username_lower_unique' then
      raise exception using
        message = 'That username is already taken. Please choose another one.',
        errcode = '23505',
        constraint = 'profiles_username_lower_unique';
    end if;
    raise;
  end;

  insert into public.private_user_details (user_id, date_of_birth)
  values (new.id, v_dob);

  return new;
end;
$function$;

-- This trigger-only SECURITY DEFINER function must never be callable as a client RPC.
alter function private.handle_new_amora_user() set search_path = '';
revoke all on function private.handle_new_amora_user() from public, anon, authenticated, service_role;


-- Owner-only Moment and comment moderation queue.
begin;
alter table public.moments
  add column if not exists moderated_by uuid references auth.users(id) on delete set null,
  add column if not exists moderated_at timestamptz,
  add column if not exists moderation_note text;
alter table public.moment_comments
  add column if not exists moderated_by uuid references auth.users(id) on delete set null,
  add column if not exists moderated_at timestamptz,
  add column if not exists moderation_note text;

create table if not exists public.amora_admin_content_moderation_audit (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid not null references auth.users(id) on delete restrict,
  content_type text not null check (content_type in ('moment','moment_comment')),
  content_id uuid not null,
  previous_status text not null,
  new_status text not null check (new_status in ('approved','rejected')),
  review_note text,
  created_at timestamptz not null default now()
);
create index if not exists amora_risk_flags_member_id_idx
  on public.amora_risk_flags(member_id);
create index if not exists amora_admin_content_moderation_audit_actor_id_idx
  on public.amora_admin_content_moderation_audit(actor_id);
create index if not exists amora_admin_content_moderation_audit_created_idx
  on public.amora_admin_content_moderation_audit(created_at desc);
alter table public.amora_admin_content_moderation_audit enable row level security;
revoke all on public.amora_admin_content_moderation_audit from public, anon, authenticated;
grant all on public.amora_admin_content_moderation_audit to service_role;

create or replace function public.admin_list_pending_moments()
returns table(moment_id uuid,user_id uuid,username text,display_name text,media_path text,media_type text,caption text,created_at timestamptz)
language plpgsql stable security definer set search_path = ''
as $admin_moments$
begin
  if not public.is_amora_admin() then raise exception 'Administrator access required' using errcode='42501'; end if;
  return query
  select m.id,m.user_id,p.username,p.display_name,m.media_path,m.media_type,m.caption,m.created_at
  from public.moments m
  left join public.profiles p on p.id=m.user_id
  where m.moderation_status='pending'
  order by m.created_at asc
  limit 100;
end;
$admin_moments$;

create or replace function public.admin_review_moment(p_moment_id uuid,p_decision text,p_review_note text default null)
returns void
language plpgsql security definer set search_path = ''
as $review_moment$
declare v_previous text;
begin
  if not public.is_amora_admin() then raise exception 'Administrator access required' using errcode='42501'; end if;
  if p_decision not in ('approved','rejected') then raise exception 'Decision must be approved or rejected'; end if;
  if p_review_note is not null and length(p_review_note)>500 then raise exception 'Review note is too long'; end if;
  update public.moments
     set moderation_status=p_decision,moderated_by=(select auth.uid()),moderated_at=now(),
         moderation_note=nullif(trim(p_review_note),'')
   where id=p_moment_id and moderation_status='pending'
   returning 'pending' into v_previous;
  if not found then raise exception 'Pending Moment not found'; end if;
  insert into public.amora_admin_content_moderation_audit(actor_id,content_type,content_id,previous_status,new_status,review_note)
  values((select auth.uid()),'moment',p_moment_id,v_previous,p_decision,nullif(trim(p_review_note),''));
end;
$review_moment$;

create or replace function public.admin_list_pending_moment_comments()
returns table(comment_id uuid,moment_id uuid,user_id uuid,username text,display_name text,content text,moment_caption text,created_at timestamptz)
language plpgsql stable security definer set search_path = ''
as $admin_moment_comments$
begin
  if not public.is_amora_admin() then raise exception 'Administrator access required' using errcode='42501'; end if;
  return query
  select c.id,c.moment_id,c.user_id,p.username,p.display_name,c.content,m.caption,c.created_at
  from public.moment_comments c
  join public.moments m on m.id=c.moment_id
  left join public.profiles p on p.id=c.user_id
  where c.moderation_status='pending' and m.moderation_status='approved'
  order by c.created_at asc
  limit 100;
end;
$admin_moment_comments$;

create or replace function public.admin_review_moment_comment(p_comment_id uuid,p_decision text,p_review_note text default null)
returns void
language plpgsql security definer set search_path = ''
as $review_moment_comment$
declare v_previous text;
begin
  if not public.is_amora_admin() then raise exception 'Administrator access required' using errcode='42501'; end if;
  if p_decision not in ('approved','rejected') then raise exception 'Decision must be approved or rejected'; end if;
  if p_review_note is not null and length(p_review_note)>500 then raise exception 'Review note is too long'; end if;
  update public.moment_comments
     set moderation_status=p_decision,moderated_by=(select auth.uid()),moderated_at=now(),
         moderation_note=nullif(trim(p_review_note),'')
   where id=p_comment_id and moderation_status='pending'
   returning 'pending' into v_previous;
  if not found then raise exception 'Pending Moment comment not found'; end if;
  insert into public.amora_admin_content_moderation_audit(actor_id,content_type,content_id,previous_status,new_status,review_note)
  values((select auth.uid()),'moment_comment',p_comment_id,v_previous,p_decision,nullif(trim(p_review_note),''));
end;
$review_moment_comment$;

create or replace function public.admin_list_content_moderation_audit(p_limit integer default 50)
returns table(id uuid,actor_id uuid,content_type text,content_id uuid,previous_status text,new_status text,review_note text,created_at timestamptz)
language plpgsql stable security definer set search_path = ''
as $admin_content_audit$
begin
  if not public.is_amora_admin() then raise exception 'Administrator access required' using errcode='42501'; end if;
  if p_limit is null or p_limit<1 or p_limit>100 then raise exception 'Limit must be between 1 and 100'; end if;
  return query select a.id,a.actor_id,a.content_type,a.content_id,a.previous_status,a.new_status,a.review_note,a.created_at
  from public.amora_admin_content_moderation_audit a
  order by a.created_at desc limit p_limit;
end;
$admin_content_audit$;

revoke all on function public.admin_list_pending_moments() from public,anon,authenticated,service_role;
revoke all on function public.admin_review_moment(uuid,text,text) from public,anon,authenticated,service_role;
revoke all on function public.admin_list_pending_moment_comments() from public,anon,authenticated,service_role;
revoke all on function public.admin_review_moment_comment(uuid,text,text) from public,anon,authenticated,service_role;
revoke all on function public.admin_list_content_moderation_audit(integer) from public,anon,authenticated,service_role;
grant execute on function public.admin_list_pending_moments() to authenticated;
grant execute on function public.admin_review_moment(uuid,text,text) to authenticated;
grant execute on function public.admin_list_pending_moment_comments() to authenticated;
grant execute on function public.admin_review_moment_comment(uuid,text,text) to authenticated;
grant execute on function public.admin_list_content_moderation_audit(integer) to authenticated;

drop policy if exists "Amora admins can review private Moment media" on storage.objects;
create policy "Amora admins can review private Moment media"
on storage.objects for select to authenticated
using (
  bucket_id='moments'
  and public.is_amora_admin()
  and exists(select 1 from public.moments m where m.media_path=objects.name)
);

-- Extend moderation to member-created social content.
alter table public.amora_community_posts
  add column if not exists moderation_status text not null default 'pending'
    check (moderation_status in ('pending','approved','rejected')),
  add column if not exists moderated_by uuid references auth.users(id) on delete set null,
  add column if not exists moderated_at timestamptz,
  add column if not exists moderation_note text;
alter table public.amora_events
  add column if not exists moderation_status text not null default 'pending'
    check (moderation_status in ('pending','approved','rejected')),
  add column if not exists moderated_by uuid references auth.users(id) on delete set null,
  add column if not exists moderated_at timestamptz,
  add column if not exists moderation_note text;
alter table public.amora_music_shares
  add column if not exists moderation_status text not null default 'pending'
    check (moderation_status in ('pending','approved','rejected')),
  add column if not exists moderated_by uuid references auth.users(id) on delete set null,
  add column if not exists moderated_at timestamptz,
  add column if not exists moderation_note text;

create index if not exists amora_community_posts_moderation_created_idx
  on public.amora_community_posts(moderation_status,created_at);
create index if not exists amora_events_moderation_created_idx
  on public.amora_events(moderation_status,created_at);
create index if not exists amora_music_shares_moderation_created_idx
  on public.amora_music_shares(moderation_status,created_at);

alter table public.amora_admin_content_moderation_audit
  drop constraint if exists amora_admin_content_moderation_audit_content_type_check;
alter table public.amora_admin_content_moderation_audit
  add constraint amora_admin_content_moderation_audit_content_type_check
  check (content_type in ('moment','moment_comment','community_post','event','music_share'));

drop policy if exists "Community members can view posts" on public.amora_community_posts;
create policy "Community members can view approved or own posts"
on public.amora_community_posts for select to authenticated
using (
  (moderation_status='approved' or user_id=(select auth.uid()))
  and exists(select 1 from public.amora_community_members m
    where m.community_id=amora_community_posts.community_id and m.user_id=(select auth.uid()))
);

drop policy if exists "Authenticated members can view upcoming events" on public.amora_events;
create policy "Members can view approved upcoming events or own events"
on public.amora_events for select to authenticated
using (
  status='planned' and starts_at>now()
  and (moderation_status='approved' or host_user_id=(select auth.uid()))
);

drop policy if exists "Members view music shares" on public.amora_music_shares;
create policy "Members view approved or own music shares"
on public.amora_music_shares for select to authenticated
using (
  (moderation_status='approved' or user_id=(select auth.uid()))
  and (
    user_id=(select auth.uid())
    or exists(select 1 from public.profiles p where p.id=user_id and p.is_discoverable=true and p.visibility in ('public','members'))
  )
);

create or replace function public.admin_list_pending_social_content()
returns table(content_type text,content_id uuid,owner_id uuid,username text,display_name text,title text,body text,created_at timestamptz)
language plpgsql stable security definer set search_path=''
as $admin_social_queue$
begin
  if not public.is_amora_admin() then raise exception 'Administrator access required' using errcode='42501'; end if;
  return query
    select 'community_post'::text,p.id,p.user_id,u.username,u.display_name,
      'Community post'::text,p.body,p.created_at
    from public.amora_community_posts p
    left join public.profiles u on u.id=p.user_id
    where p.moderation_status='pending'
    union all
    select 'event'::text,e.id,e.host_user_id,u.username,u.display_name,
      e.title,e.description,e.created_at
    from public.amora_events e
    left join public.profiles u on u.id=e.host_user_id
    where e.moderation_status='pending'
    union all
    select 'music_share'::text,m.id,m.user_id,u.username,u.display_name,
      m.title,concat(m.artist,case when m.note is null then '' else ' — '||m.note end),m.created_at
    from public.amora_music_shares m
    left join public.profiles u on u.id=m.user_id
    where m.moderation_status='pending'
    order by created_at asc
    limit 150;
end;
$admin_social_queue$;

create or replace function public.admin_review_social_content(
  p_content_type text,p_content_id uuid,p_decision text,p_review_note text default null
)
returns void
language plpgsql security definer set search_path=''
as $review_social_content$
declare v_previous text;
begin
  if not public.is_amora_admin() then raise exception 'Administrator access required' using errcode='42501'; end if;
  if p_decision not in ('approved','rejected') then raise exception 'Decision must be approved or rejected'; end if;
  if p_review_note is not null and length(p_review_note)>500 then raise exception 'Review note is too long'; end if;

  if p_content_type='community_post' then
    update public.amora_community_posts set moderation_status=p_decision,moderated_by=(select auth.uid()),
      moderated_at=now(),moderation_note=nullif(trim(p_review_note),'')
    where id=p_content_id and moderation_status='pending' returning 'pending' into v_previous;
  elsif p_content_type='event' then
    update public.amora_events set moderation_status=p_decision,moderated_by=(select auth.uid()),
      moderated_at=now(),moderation_note=nullif(trim(p_review_note),'')
    where id=p_content_id and moderation_status='pending' returning 'pending' into v_previous;
  elsif p_content_type='music_share' then
    update public.amora_music_shares set moderation_status=p_decision,moderated_by=(select auth.uid()),
      moderated_at=now(),moderation_note=nullif(trim(p_review_note),'')
    where id=p_content_id and moderation_status='pending' returning 'pending' into v_previous;
  else
    raise exception 'Unsupported social content type';
  end if;

  if not found then raise exception 'Pending social content not found'; end if;
  insert into public.amora_admin_content_moderation_audit(actor_id,content_type,content_id,previous_status,new_status,review_note)
  values((select auth.uid()),p_content_type,p_content_id,v_previous,p_decision,nullif(trim(p_review_note),''));
end;
$review_social_content$;

revoke all on function public.admin_list_pending_social_content() from public,anon,authenticated,service_role;
revoke all on function public.admin_review_social_content(text,uuid,text,text) from public,anon,authenticated,service_role;
grant execute on function public.admin_list_pending_social_content() to authenticated;
grant execute on function public.admin_review_social_content(text,uuid,text,text) to authenticated;


-- New communities also require moderation before being discoverable/joinable.
alter table public.amora_communities
  add column if not exists moderation_status text not null default 'pending'
    check (moderation_status in ('pending','approved','rejected')),
  add column if not exists moderated_by uuid references auth.users(id) on delete set null,
  add column if not exists moderated_at timestamptz,
  add column if not exists moderation_note text;
create index if not exists amora_communities_moderation_created_idx
  on public.amora_communities(moderation_status,created_at);

alter table public.amora_admin_content_moderation_audit
  drop constraint if exists amora_admin_content_moderation_audit_content_type_check;
alter table public.amora_admin_content_moderation_audit
  add constraint amora_admin_content_moderation_audit_content_type_check
  check (content_type in ('moment','moment_comment','community','community_post','event','music_share'));

drop policy if exists "Members can view active communities" on public.amora_communities;
create policy "Members can view approved or own communities"
on public.amora_communities for select to authenticated
using (
  is_active=true
  and (moderation_status='approved' or created_by=(select auth.uid()))
);

create or replace function public.join_amora_community(p_community_id uuid)
returns void
language plpgsql security definer set search_path=''
as $join_community$
declare v_user uuid := (select auth.uid()); v_allowed boolean;
begin
  if v_user is null then raise exception 'Sign in first.'; end if;
  select (c.is_active and (c.moderation_status='approved' or (c.moderation_status='pending' and c.created_by=v_user)))
    into v_allowed
  from public.amora_communities c where c.id=p_community_id;
  if coalesce(v_allowed,false) is not true then
    raise exception 'This community is not available to join.';
  end if;
  insert into public.amora_community_members(community_id,user_id)
  values(p_community_id,v_user) on conflict do nothing;
end;
$join_community$;

create or replace function public.admin_list_pending_social_content()
returns table(content_type text,content_id uuid,owner_id uuid,username text,display_name text,title text,body text,created_at timestamptz)
language plpgsql stable security definer set search_path=''
as $admin_social_queue$
begin
  if not public.is_amora_admin() then raise exception 'Administrator access required' using errcode='42501'; end if;
  return query
    select 'community'::text,c.id,c.created_by,u.username,u.display_name,
      c.name,c.description,c.created_at
    from public.amora_communities c
    left join public.profiles u on u.id=c.created_by
    where c.moderation_status='pending'
    union all
    select 'community_post'::text,p.id,p.user_id,u.username,u.display_name,
      'Community post'::text,p.body,p.created_at
    from public.amora_community_posts p
    left join public.profiles u on u.id=p.user_id
    where p.moderation_status='pending'
    union all
    select 'event'::text,e.id,e.host_user_id,u.username,u.display_name,
      e.title,e.description,e.created_at
    from public.amora_events e
    left join public.profiles u on u.id=e.host_user_id
    where e.moderation_status='pending'
    union all
    select 'music_share'::text,m.id,m.user_id,u.username,u.display_name,
      m.title,concat(m.artist,case when m.note is null then '' else ' — '||m.note end),m.created_at
    from public.amora_music_shares m
    left join public.profiles u on u.id=m.user_id
    where m.moderation_status='pending'
    order by created_at asc
    limit 150;
end;
$admin_social_queue$;

create or replace function public.admin_review_social_content(
  p_content_type text,p_content_id uuid,p_decision text,p_review_note text default null
)
returns void
language plpgsql security definer set search_path=''
as $review_social_content$
declare v_previous text;
begin
  if not public.is_amora_admin() then raise exception 'Administrator access required' using errcode='42501'; end if;
  if p_decision not in ('approved','rejected') then raise exception 'Decision must be approved or rejected'; end if;
  if p_review_note is not null and length(p_review_note)>500 then raise exception 'Review note is too long'; end if;

  if p_content_type='community' then
    update public.amora_communities set moderation_status=p_decision,moderated_by=(select auth.uid()),
      moderated_at=now(),moderation_note=nullif(trim(p_review_note),'')
    where id=p_content_id and moderation_status='pending' returning 'pending' into v_previous;
  elsif p_content_type='community_post' then
    update public.amora_community_posts set moderation_status=p_decision,moderated_by=(select auth.uid()),
      moderated_at=now(),moderation_note=nullif(trim(p_review_note),'')
    where id=p_content_id and moderation_status='pending' returning 'pending' into v_previous;
  elsif p_content_type='event' then
    update public.amora_events set moderation_status=p_decision,moderated_by=(select auth.uid()),
      moderated_at=now(),moderation_note=nullif(trim(p_review_note),'')
    where id=p_content_id and moderation_status='pending' returning 'pending' into v_previous;
  elsif p_content_type='music_share' then
    update public.amora_music_shares set moderation_status=p_decision,moderated_by=(select auth.uid()),
      moderated_at=now(),moderation_note=nullif(trim(p_review_note),'')
    where id=p_content_id and moderation_status='pending' returning 'pending' into v_previous;
  else
    raise exception 'Unsupported social content type';
  end if;

  if not found then raise exception 'Pending social content not found'; end if;
  insert into public.amora_admin_content_moderation_audit(actor_id,content_type,content_id,previous_status,new_status,review_note)
  values((select auth.uid()),p_content_type,p_content_id,v_previous,p_decision,nullif(trim(p_review_note),''));
end;
$review_social_content$;


-- RPCs must enforce moderation even when called directly with guessed IDs.
create or replace function public.rsvp_amora_event(p_event_id uuid)
returns void
language plpgsql security definer set search_path=''
as $rsvp_approved_event$
declare
  v_user uuid := (select auth.uid());
  v_event public.amora_events%rowtype;
  v_blocked boolean;
  v_existing text;
  v_going integer;
begin
  if v_user is null then raise exception 'Sign in first.'; end if;
  select * into v_event from public.amora_events
  where id=p_event_id for update;
  if not found or v_event.status<>'planned' or v_event.starts_at<=now()
     or v_event.moderation_status<>'approved' then
    raise exception 'This event is not available for RSVP.';
  end if;

  if v_event.host_user_id<>v_user then
    select exists(
      select 1 from public.user_blocks b
      where (b.blocker_id=v_user and b.blocked_user_id=v_event.host_user_id)
         or (b.blocker_id=v_event.host_user_id and b.blocked_user_id=v_user)
    ) into v_blocked;
    if v_blocked then raise exception 'You cannot join this event.'; end if;
  end if;

  select status into v_existing from public.amora_event_rsvps
  where event_id=p_event_id and user_id=v_user;
  if v_existing='going' then return; end if;

  select count(*)::integer into v_going from public.amora_event_rsvps
  where event_id=p_event_id and status='going';
  if v_event.capacity is not null and v_going>=v_event.capacity then raise exception 'This event is full.'; end if;

  insert into public.amora_event_rsvps(event_id,user_id,status)
  values(p_event_id,v_user,'going')
  on conflict(event_id,user_id) do update set status='going',updated_at=now();
end;
$rsvp_approved_event$;

create or replace function public.get_amora_event_rsvp_counts(p_event_ids uuid[])
returns table(event_id uuid,going_count bigint)
language sql stable security definer set search_path=''
as $event_rsvp_counts$
  select r.event_id,count(*)::bigint
  from public.amora_event_rsvps r
  join public.amora_events e on e.id=r.event_id
  where (select auth.uid()) is not null
    and r.status='going'
    and e.status='planned'
    and e.starts_at>now()
    and e.moderation_status='approved'
    and r.event_id=any(coalesce(p_event_ids,'{}'::uuid[]))
  group by r.event_id;
$event_rsvp_counts$;

create or replace function public.create_amora_community_post(p_community_id uuid,p_body text)
returns uuid
language plpgsql security definer set search_path=''
as $create_approved_community_post$
declare v_id uuid; v_user uuid := (select auth.uid());
begin
  if v_user is null then raise exception 'Sign in first.'; end if;
  if char_length(trim(coalesce(p_body,''))) not between 1 and 1000 then raise exception 'Post must be 1–1000 characters.'; end if;
  if not exists(
    select 1 from public.amora_communities c
    where c.id=p_community_id and c.is_active
      and (c.moderation_status='approved' or (c.moderation_status='pending' and c.created_by=v_user))
  ) then raise exception 'This community is not available for posting.'; end if;
  if not exists(select 1 from public.amora_community_members m where m.community_id=p_community_id and m.user_id=v_user) then
    raise exception 'Join this community before posting.';
  end if;
  insert into public.amora_community_posts(community_id,user_id,body)
  values(p_community_id,v_user,trim(p_body)) returning id into v_id;
  return v_id;
end;
$create_approved_community_post$;

commit;
