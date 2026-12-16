-- DEVELOPMENT-ONLY FUNCTION SNAPSHOT
-- Captured from Supabase project lirnvuitsjiwpumaugev on 2026-12-16.
-- Contains current public function definitions to support local static preflight.
-- This is NOT an ordered migration and does not recreate tables, grants, policies,
-- triggers, storage configuration, extensions, or auth settings.
-- Do not apply this file to production. Reconcile the ordered migration history first.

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
$function$


CREATE OR REPLACE FUNCTION public.admin_get_global_settings()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare result jsonb;
begin
 if not public.is_amora_admin() then raise exception 'Owner administrator access required' using errcode='42501'; end if;
 select coalesce(jsonb_object_agg(setting_key,setting_value),'{}'::jsonb) into result from public.amora_global_settings;
 return result;
end;
$function$


CREATE OR REPLACE FUNCTION public.admin_get_payment_overview()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_result jsonb;
begin
  if not public.is_amora_admin() then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;
  select jsonb_build_object(
    'currency','KES',
    'all_time_successful_kes',coalesce(sum(p.amount_kes) filter(where p.status='successful'),0),
    'month_successful_kes',coalesce(sum(p.amount_kes) filter(where p.status='successful' and p.paid_at >= date_trunc('month',now())),0),
    'successful_count',count(*) filter(where p.status='successful'),
    'pending_count',count(*) filter(where p.status='pending'),
    'failed_count',count(*) filter(where p.status='failed'),
    'refunded_count',count(*) filter(where p.status='refunded'),
    'recent_payments',coalesce((
      select jsonb_agg(jsonb_build_object(
        'reference',r.reference,'plan',r.plan,'amount_kes',r.amount_kes,
        'status',r.status,'created_at',r.created_at,'paid_at',r.paid_at,
        'username',r.username,'display_name',r.display_name
      ) order by r.created_at desc)
      from (
        select mp.reference,mp.plan,mp.amount_kes,mp.status,mp.created_at,mp.paid_at,
               pr.username,pr.display_name
        from public.membership_payments mp
        left join public.profiles pr on pr.id=mp.user_id
        order by mp.created_at desc limit 25
      ) r
    ),'[]'::jsonb)
  ) into v_result from public.membership_payments p;
  return v_result;
end;
$function$


CREATE OR REPLACE FUNCTION public.admin_list_activity_log(p_limit integer DEFAULT 50)
 RETURNS TABLE(activity_id uuid, actor_id uuid, action text, ticket_id uuid, previous_status text, new_status text, created_at timestamp with time zone)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not public.is_amora_admin() then raise exception 'Administrator access required' using errcode='42501'; end if;
  if p_limit is null or p_limit<1 or p_limit>100 then raise exception 'Limit must be between 1 and 100'; end if;
  return query select l.id,l.actor_id,l.action,l.ticket_id,l.previous_status,l.new_status,l.created_at
    from public.amora_admin_activity_log l order by l.created_at desc limit p_limit;
end;
$function$


CREATE OR REPLACE FUNCTION public.admin_list_member_reports()
 RETURNS TABLE(report_id uuid, reported_user_id uuid, reported_username text, reported_display_name text, reporter_username text, reporter_display_name text, reason text, details text, status text, created_at timestamp with time zone)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not public.is_amora_admin() then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;

  return query
  select r.id, r.reported_user_id, reported.username, reported.display_name,
         reporter.username, reporter.display_name, r.reason, r.details, r.status, r.created_at
  from public.member_reports r
  left join public.profiles reported on reported.id = r.reported_user_id
  left join public.profiles reporter on reporter.id = r.reporter_id
  where r.status in ('pending','reviewing')
  order by r.created_at asc;
end;
$function$


CREATE OR REPLACE FUNCTION public.admin_list_risk_flags()
 RETURNS TABLE(flag_id uuid, member_id uuid, username text, display_name text, signal_code text, signal_label text, severity text, report_count integer, signal_summary text, created_at timestamp with time zone)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not public.is_amora_admin() then raise exception 'Administrator access required' using errcode = '42501'; end if;
  return query
  select f.id, f.member_id, p.username, p.display_name, f.signal_code,
    case f.signal_code when 'underage_report' then 'Underage safety concern' else 'Multiple independent reports' end,
    f.severity, f.report_count, f.signal_summary, f.created_at
  from public.amora_risk_flags f
  left join public.profiles p on p.id = f.member_id
  where f.status = 'open'
  order by case f.severity when 'high' then 0 else 1 end, f.created_at asc;
end;
$function$


CREATE OR REPLACE FUNCTION public.admin_list_staff_permission_audit(p_limit integer DEFAULT 50)
 RETURNS TABLE(id uuid, target_user_id uuid, actor_id uuid, action text, role text, permissions text[], created_at timestamp with time zone)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if not public.is_amora_admin() then raise exception 'Owner administrator access required' using errcode='42501'; end if;
 if p_limit is null or p_limit<1 or p_limit>100 then raise exception 'Limit must be between 1 and 100'; end if;
 return query select a.id,a.target_user_id,a.actor_id,a.action,a.role,a.permissions,a.created_at
 from public.amora_admin_staff_permission_audit a order by a.created_at desc limit p_limit;
end;
$function$


CREATE OR REPLACE FUNCTION public.admin_list_staff_permissions()
 RETURNS TABLE(user_id uuid, role text, permissions text[], granted_by uuid, created_at timestamp with time zone, updated_at timestamp with time zone)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if not public.is_amora_admin() then raise exception 'Owner administrator access required' using errcode='42501'; end if;
 return query select s.user_id,s.role,s.permissions,s.granted_by,s.created_at,s.updated_at
 from public.amora_admin_staff_permissions s order by s.created_at desc;
end;
$function$


CREATE OR REPLACE FUNCTION public.admin_list_support_tickets(p_status text DEFAULT 'all'::text)
 RETURNS TABLE(ticket_id uuid, member_id uuid, category text, subject text, message text, ticket_status text, staff_reply text, created_at timestamp with time zone, updated_at timestamp with time zone, member_username text, member_display_name text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$


CREATE OR REPLACE FUNCTION public.admin_list_verification_requests()
 RETURNS TABLE(request_id uuid, member_id uuid, selfie_path text, submitted_at timestamp with time zone, member_username text, member_display_name text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not public.is_amora_admin() then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;

  return query
    select v.id, v.user_id, v.selfie_path, v.submitted_at,
           p.username, p.display_name
    from public.verification_requests v
    left join public.profiles p on p.id = v.user_id
    where v.status = 'pending'
    order by v.submitted_at asc;
end;
$function$


CREATE OR REPLACE FUNCTION public.admin_reply_support_ticket(p_ticket_id uuid, p_reply text, p_status text DEFAULT 'in_progress'::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$


CREATE OR REPLACE FUNCTION public.admin_review_member_report(p_report_id uuid, p_status text, p_review_note text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not public.is_amora_admin() then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;
  if p_status not in ('reviewing','resolved','dismissed') then
    raise exception 'Invalid report decision';
  end if;
  if p_review_note is not null and char_length(p_review_note) > 500 then
    raise exception 'Review note is too long';
  end if;

  update public.member_reports
  set status = p_status,
      reviewed_at = case when p_status in ('resolved','dismissed') then now() else reviewed_at end,
      reviewed_by = (select auth.uid()),
      review_note = nullif(trim(p_review_note), '')
  where id = p_report_id and status in ('pending','reviewing');

  if not found then
    raise exception 'Pending report not found';
  end if;
end;
$function$


CREATE OR REPLACE FUNCTION public.admin_review_risk_flag(p_flag_id uuid, p_decision text, p_review_note text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not public.is_amora_admin() then raise exception 'Administrator access required' using errcode = '42501'; end if;
  if p_decision not in ('reviewed','action_required') then raise exception 'Invalid review decision'; end if;
  if p_review_note is not null and length(p_review_note) > 500 then raise exception 'Review note is too long'; end if;
  update public.amora_risk_flags set status = p_decision, reviewed_at = now(), reviewer_id = (select auth.uid()), review_note = nullif(trim(p_review_note),'')
  where id = p_flag_id and status = 'open';
  if not found then raise exception 'Open risk signal not found'; end if;
end;
$function$


CREATE OR REPLACE FUNCTION public.admin_review_verification_request(p_request_id uuid, p_decision text, p_review_note text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_user_id uuid;
begin
  if not public.is_amora_admin() then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;
  if p_decision not in ('approved', 'rejected') then
    raise exception 'Decision must be approved or rejected';
  end if;
  if p_review_note is not null and length(p_review_note) > 500 then
    raise exception 'Review note is too long';
  end if;

  update public.verification_requests
     set status = p_decision,
         reviewed_at = now(),
         reviewer_id = (select auth.uid()),
         review_note = nullif(trim(p_review_note), '')
   where id = p_request_id and status = 'pending'
   returning user_id into v_user_id;

  if v_user_id is null then
    raise exception 'Pending verification request not found';
  end if;

  update public.profiles
     set is_verified = (p_decision = 'approved'),
         updated_at = now()
   where id = v_user_id;
end;
$function$


CREATE OR REPLACE FUNCTION public.admin_revoke_staff_permissions(p_user_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if not public.is_amora_admin() then raise exception 'Owner administrator access required' using errcode='42501'; end if;
 if p_user_id is null then raise exception 'Staff user ID is required'; end if;
 delete from public.amora_admin_staff_permissions where user_id=p_user_id;
end;
$function$


CREATE OR REPLACE FUNCTION public.admin_set_global_settings(p_settings jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare entry record;
begin
 if not public.is_amora_admin() then
  raise exception 'Owner administrator access required' using errcode='42501';
 end if;
 if p_settings is null or jsonb_typeof(p_settings)<>'object' then
  raise exception 'Settings must be a JSON object';
 end if;
 if (select count(*) from jsonb_each(p_settings))>8 then
  raise exception 'Too many settings supplied';
 end if;
 for entry in select key,value from jsonb_each(p_settings) loop
  if entry.key not in (
    'discover_enabled','moments_enabled','communities_enabled',
    'group_dates_enabled','events_enabled','music_enabled',
    'premium_memberships_enabled','maintenance_mode'
  ) or jsonb_typeof(entry.value)<>'boolean' then
    raise exception 'Invalid setting: %',entry.key;
  end if;
  insert into public.amora_global_settings(setting_key,setting_value,updated_by,updated_at)
  values(entry.key,(entry.value #>> '{}')::boolean,(select auth.uid()),now())
  on conflict(setting_key) do update
    set setting_value=excluded.setting_value,updated_by=excluded.updated_by,updated_at=now();
 end loop;
end;
$function$


CREATE OR REPLACE FUNCTION public.admin_set_staff_permissions(p_user_id uuid, p_role text, p_permissions text[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_permissions text[];
begin
 if not public.is_amora_admin() then raise exception 'Owner administrator access required' using errcode='42501'; end if;
 if p_user_id is null or p_user_id=(select auth.uid()) then raise exception 'Choose another member account for staff access'; end if;
 if p_role is null or p_role not in ('moderator','support','trust_safety') then raise exception 'Invalid staff role'; end if;
 if p_permissions is null or cardinality(p_permissions)<1 or cardinality(p_permissions)>6 then raise exception 'Choose between one and six permission scopes'; end if;
 if exists(select 1 from unnest(p_permissions) p where p not in ('support','moderation','verification','member_lookup','payments_view','health_view')) then
  raise exception 'One or more permission scopes are not allowed';
 end if;
 select array_agg(distinct p order by p) into v_permissions from unnest(p_permissions) p;
 insert into public.amora_admin_staff_permissions(user_id,role,permissions,granted_by)
 values(p_user_id,p_role,v_permissions,(select auth.uid()))
 on conflict(user_id) do update set role=excluded.role,permissions=excluded.permissions,granted_by=excluded.granted_by,updated_at=now();
end;
$function$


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
$function$


CREATE OR REPLACE FUNCTION public.amora_list_owned_storage_objects(p_user_id uuid)
 RETURNS TABLE(bucket_id text, name text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'storage', 'public'
AS $function$
begin
  if current_setting('request.jwt.claim.role', true) is distinct from 'service_role' then
    raise exception 'forbidden';
  end if;

  return query
    select o.bucket_id, o.name
    from storage.objects as o
    where o.owner_id = p_user_id::text
       or o.owner = p_user_id
    order by o.bucket_id, o.name;
end;
$function$


CREATE OR REPLACE FUNCTION public.are_users_blocked(user_one uuid, user_two uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$ select private.are_users_blocked(user_one,user_two); $function$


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
$function$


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
$function$


CREATE OR REPLACE FUNCTION public.capture_amora_report_risk_signal()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_distinct_reporters integer;
  v_signal text;
  v_severity text;
  v_summary text;
begin
  select count(distinct r.reporter_id)::integer into v_distinct_reporters
  from public.member_reports r
  where r.reported_user_id = new.reported_user_id
    and r.created_at >= now() - interval '24 hours';

  if new.reason = 'underage' then
    v_signal := 'underage_report';
    v_severity := 'high';
    v_summary := 'An underage concern was reported. A moderator must assess it promptly.';
  elsif v_distinct_reporters >= 3 then
    v_signal := 'multiple_independent_reports';
    v_severity := case when v_distinct_reporters >= 5 then 'high' else 'medium' end;
    v_summary := v_distinct_reporters::text || ' distinct members reported this account within 24 hours. Review the reports before taking action.';
  else
    return new;
  end if;

  insert into public.amora_risk_flags(member_id, signal_code, severity, report_count, signal_summary)
  values (new.reported_user_id, v_signal, v_severity, greatest(v_distinct_reporters, 1), v_summary)
  on conflict (member_id, signal_code) where status = 'open'
  do update set report_count = excluded.report_count,
                severity = excluded.severity,
                signal_summary = excluded.signal_summary;
  return new;
end;
$function$


CREATE OR REPLACE FUNCTION public.capture_amora_staff_permission_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_action text; v_user uuid; v_role text; v_permissions text[];
begin
 if tg_op='INSERT' then
  v_action:='granted'; v_user:=new.user_id; v_role:=new.role; v_permissions:=new.permissions;
 elsif tg_op='UPDATE' then
  v_action:='updated'; v_user:=new.user_id; v_role:=new.role; v_permissions:=new.permissions;
 else
  v_action:='revoked'; v_user:=old.user_id; v_role:=old.role; v_permissions:=old.permissions;
 end if;
 insert into public.amora_admin_staff_permission_audit(target_user_id,actor_id,action,role,permissions)
 values(v_user,(select auth.uid()),v_action,v_role,coalesce(v_permissions,'{}'::text[]));
 if tg_op='DELETE' then return old; end if;
 return new;
end;
$function$


CREATE OR REPLACE FUNCTION public.capture_amora_support_admin_activity()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  insert into public.amora_admin_activity_log(actor_id,action,ticket_id,previous_status,new_status,created_at)
  values(new.actor_id,new.action,new.ticket_id,new.previous_status,new.new_status,new.created_at);
  return new;
end;
$function$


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
end; $function$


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
$function$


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
end;$function$


CREATE OR REPLACE FUNCTION public.create_match_after_profile_like()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  first_user uuid;
  second_user uuid;
begin
  if exists (
    select 1 from public.profile_likes reverse_like
    where reverse_like.from_user_id = new.to_user_id
      and reverse_like.to_user_id = new.from_user_id
  ) then
    if new.from_user_id < new.to_user_id then
      first_user := new.from_user_id;
      second_user := new.to_user_id;
    else
      first_user := new.to_user_id;
      second_user := new.from_user_id;
    end if;

    insert into public.matches (user_a, user_b)
    values (first_user, second_user)
    on conflict (user_a, user_b) do nothing;
  end if;

  return new;
end;
$function$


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
end;$function$


CREATE OR REPLACE FUNCTION public.enforce_profile_skin_membership()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  v_plan text := 'free';
  v_allowed boolean := false;
begin
  if new.skin_id = 'obsidian-diamond' then
    select exists (
      select 1 from public.profile_skin_purchases p
      where p.user_id = new.user_id
        and p.skin_id = 'obsidian-diamond'
        and p.status = 'successful'
    ) into v_allowed;
  else
    select s.plan into v_plan
    from public.membership_subscriptions s
    where s.user_id = new.user_id
      and s.status = 'active'
      and (s.current_period_start is null or s.current_period_start <= now())
      and (s.current_period_end is null or s.current_period_end > now())
    order by s.current_period_end desc nulls first, s.created_at desc
    limit 1;
    v_plan := coalesce(v_plan, 'free');
    v_allowed := case
      when new.skin_id in ('classic-crown','modern-edge','star-glow','cherry-blossom','golden-star','ice-crystal') then true
      when new.skin_id in ('pink-hearts','rose-dream','love-glow','neon-heart','purple-galaxy','velvet-bloom','liquid-chrome','aurora-glass') then v_plan in ('plus','vip','premium')
      when new.skin_id in ('royal-gold','dark-queen','golden-heart','neon-crown','fire-glow','black-luxury','rose-gold','neon-pulse') then v_plan in ('vip','premium')
      when new.skin_id in ('crystal-aura','galaxy-dream','fire-phoenix','angel-wings','diamond-royale','aurora','celestial') then v_plan = 'premium'
      else false
    end;
  end if;

  if not v_allowed then
    raise exception 'This profile skin is not included with your active membership or purchase.';
  end if;
  new.updated_at := now();
  return new;
end;
$function$


CREATE OR REPLACE FUNCTION public.finish_amora_speed_date(p_session_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_user uuid := (select auth.uid());
  v_session public.amora_speed_date_sessions%rowtype;
begin
  if v_user is null then raise exception 'Please sign in first.'; end if;
  select * into v_session from public.amora_speed_date_sessions
  where id=p_session_id for update;
  if not found or (v_session.participant_a<>v_user and v_session.participant_b<>v_user) then
    raise exception 'Speed date session not found.';
  end if;
  if v_session.status='awaiting_decision' then return true; end if;
  if v_session.status<>'active' then return false; end if;
  update public.amora_speed_date_sessions
  set status='awaiting_decision',
      ends_at=least(ends_at,now()),
      decision_expires_at=now()+interval '2 minutes'
  where id=p_session_id;
  return true;
end;
$function$


CREATE OR REPLACE FUNCTION public.get_amora_astrology_compatibility(p_user_ids uuid[])
 RETURNS TABLE(user_id uuid, zodiac_sign text, is_compatible boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$


CREATE OR REPLACE FUNCTION public.get_amora_boosted_profile_ids()
 RETURNS TABLE(user_id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select distinct b.user_id
  from public.amora_profile_boosts b
  join public.profiles p on p.id=b.user_id
  where (select auth.uid()) is not null
    and public.is_amora_app_available()
    and (public.is_amora_admin() or public.is_amora_feature_enabled('discover_enabled'))
    and b.starts_at<=now() and b.ends_at>now()
    and p.is_discoverable=true
    and coalesce(p.incognito_enabled,false)=false
    and p.visibility in ('public','members')
    and b.user_id<>(select auth.uid())
    and not exists (
      select 1 from public.user_blocks x
      where (x.blocker_id=b.user_id and x.blocked_user_id=(select auth.uid()))
         or (x.blocker_id=(select auth.uid()) and x.blocked_user_id=b.user_id)
    )
    and not exists(select 1 from public.profile_likes l where l.from_user_id=(select auth.uid()) and l.to_user_id=b.user_id)
    and not exists(select 1 from public.profile_passes x where x.from_user_id=(select auth.uid()) and x.to_user_id=b.user_id);
$function$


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
$function$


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
  v_priority_limit integer;
  v_likes_used integer;
  v_super_used integer;
  v_priority_used integer;
  v_undo_used integer;
  v_boost_used integer;
  v_boost_until timestamptz;
  v_today date := (now() at time zone 'utc')::date;
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if v_user is null then raise exception 'Please log in to view membership benefits.'; end if;

  v_plan := public.amora_current_membership_plan();
  v_likes_limit := case v_plan when 'plus' then 100 when 'vip' then 200 when 'premium' then null else 25 end;
  v_super_limit := case v_plan when 'plus' then 3 when 'vip' then 5 when 'premium' then 10 else 1 end;
  v_priority_limit := case v_plan when 'vip' then 3 when 'premium' then 5 else 0 end;
  v_undo_limit := case v_plan when 'plus' then 5 when 'vip' then 10 when 'premium' then null else 1 end;
  v_boost_limit := case v_plan when 'vip' then 1 when 'premium' then 4 else 0 end;

  select count(*)::integer into v_likes_used
  from public.profile_likes l
  where l.from_user_id = v_user
    and l.created_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc';

  select count(*)::integer into v_super_used
  from public.profile_super_likes s
  where s.from_user_id = v_user
    and s.created_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc';

  select count(*)::integer into v_priority_used
  from public.profile_likes l
  where l.from_user_id = v_user
    and l.is_priority = true
    and l.created_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc';

  select coalesce(u.used_count,0) into v_undo_used
  from public.member_entitlement_usage u
  where u.user_id = v_user and u.action = 'undo_pass' and u.period_start = v_today;
  v_undo_used := coalesce(v_undo_used,0);

  select count(*)::integer into v_boost_used
  from public.amora_profile_boosts b
  where b.user_id = v_user
    and b.created_at >= date_trunc('month', now() at time zone 'utc') at time zone 'utc';

  select max(b.ends_at) into v_boost_until
  from public.amora_profile_boosts b
  where b.user_id = v_user and b.ends_at > now();

  return jsonb_build_object(
    'plan', v_plan,
    'daily_likes_limit', v_likes_limit,
    'daily_likes_used', coalesce(v_likes_used,0),
    'daily_super_likes_limit', v_super_limit,
    'daily_super_likes_used', coalesce(v_super_used,0),
    'daily_priority_likes_limit', v_priority_limit,
    'daily_priority_likes_used', coalesce(v_priority_used,0),
    'daily_undo_limit', v_undo_limit,
    'daily_undo_used', v_undo_used,
    'monthly_boost_limit', v_boost_limit,
    'monthly_boost_used', coalesce(v_boost_used,0),
    'boost_active_until', v_boost_until,
    'resets_at_utc', (date_trunc('day', now() at time zone 'utc') + interval '1 day') at time zone 'utc'
  );
end;
$function$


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
$function$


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
$function$


CREATE OR REPLACE FUNCTION public.get_amora_likes_received()
 RETURNS TABLE(id uuid, display_name text, username text, avatar_url text, country text, is_super_like boolean, liked_at timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select p.id,p.display_name,p.username,p.avatar_url,p.country,
         (s.id is not null) as is_super_like,l.created_at
  from public.profile_likes l
  join public.profiles p on p.id=l.from_user_id
  left join public.profile_super_likes s on s.from_user_id=l.from_user_id and s.to_user_id=l.to_user_id
  where public.is_amora_app_available()
    and (public.is_amora_admin() or public.is_amora_feature_enabled('discover_enabled'))
    and l.to_user_id=(select auth.uid())
    and p.is_discoverable=true
    and p.visibility in ('public','members')
    and not exists (
      select 1 from public.user_blocks b
      where (b.blocker_id=l.from_user_id and b.blocked_user_id=(select auth.uid()))
         or (b.blocker_id=(select auth.uid()) and b.blocked_user_id=l.from_user_id)
    )
  order by l.created_at desc limit 50;
$function$


CREATE OR REPLACE FUNCTION public.get_amora_likes_received_priority()
 RETURNS TABLE(id uuid, display_name text, username text, avatar_url text, country text, is_super_like boolean, is_priority boolean, liked_at timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select p.id, p.display_name, p.username, p.avatar_url, p.country,
         (s.id is not null) as is_super_like,
         l.is_priority,
         l.created_at
  from public.profile_likes l
  join public.profiles p on p.id = l.from_user_id
  left join public.profile_super_likes s
    on s.from_user_id = l.from_user_id and s.to_user_id = l.to_user_id
  where public.is_amora_app_available()
    and (public.is_amora_admin() or public.is_amora_feature_enabled('discover_enabled'))
    and l.to_user_id = (select auth.uid())
    and p.is_discoverable = true
    and p.visibility in ('public','members')
    and not exists (
      select 1 from public.user_blocks b
      where (b.blocker_id = l.from_user_id and b.blocked_user_id = (select auth.uid()))
         or (b.blocker_id = (select auth.uid()) and b.blocked_user_id = l.from_user_id)
    )
  order by (s.id is not null) desc, l.is_priority desc, l.created_at desc
  limit 50;
$function$


CREATE OR REPLACE FUNCTION public.get_amora_nearby(p_radius_km integer DEFAULT 50)
 RETURNS TABLE(id uuid, display_name text, username text, avatar_url text, country text, distance_km integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with mine as (
    select latitude, longitude
    from public.member_discovery_locations
    where user_id = (select auth.uid())
      and public.is_amora_app_available()
      and (public.is_amora_admin() or public.is_amora_feature_enabled('discover_enabled'))
  ), distances as (
    select p.id, p.display_name, p.username, p.avatar_url, p.country,
      6371 * 2 * asin(sqrt(
        power(sin(radians(l.latitude - mine.latitude) / 2), 2) +
        cos(radians(mine.latitude)) * cos(radians(l.latitude)) *
        power(sin(radians(l.longitude - mine.longitude) / 2), 2)
      )) as exact_distance
    from mine
    join public.member_discovery_locations l on l.share_approximate = true and l.user_id <> (select auth.uid())
    join public.profiles p on p.id = l.user_id
      and p.is_discoverable = true
      and coalesce(p.incognito_enabled, false) = false
      and p.visibility in ('public','members')
    where not exists (
      select 1 from public.user_blocks b
      where (b.blocker_id = l.user_id and b.blocked_user_id = (select auth.uid()))
         or (b.blocker_id = (select auth.uid()) and b.blocked_user_id = l.user_id)
    )
      and not exists (select 1 from public.profile_likes x where x.from_user_id = (select auth.uid()) and x.to_user_id = l.user_id)
      and not exists (select 1 from public.profile_passes x where x.from_user_id = (select auth.uid()) and x.to_user_id = l.user_id)
  )
  select d.id, d.display_name, d.username, d.avatar_url, d.country,
         (round(d.exact_distance / 5.0) * 5)::integer
  from distances d
  where d.exact_distance <= greatest(1, least(coalesce(p_radius_km,50),200))
  order by d.exact_distance asc limit 50;
$function$


CREATE OR REPLACE FUNCTION public.get_amora_public_settings()
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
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
$function$


CREATE OR REPLACE FUNCTION public.get_amora_recommendations()
 RETURNS TABLE(id uuid, username text, display_name text, bio text, avatar_url text, country text, is_verified boolean, compatibility_score integer, shared_interests text[], match_reasons text[], is_daily_pick boolean, gender text, age integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
with me as (
  select m.*,
         l.latitude as my_latitude,
         l.longitude as my_longitude,
         coalesce(l.share_approximate, false) as my_shares_location,
         case when m.birth_date is null then null
              else extract(year from age(current_date, m.birth_date))::integer end as my_age
  from public.member_match_profiles m
  left join public.member_discovery_locations l on l.user_id = m.user_id
  where m.user_id = (select auth.uid())
    and public.is_amora_app_available()
    and (public.is_amora_admin() or public.is_amora_feature_enabled('discover_enabled'))
), candidates as (
  select p.id, p.username, p.display_name, p.bio, p.avatar_url, p.country, p.is_verified,
         coalesce(m.interests, '{}'::text[]) as interests,
         coalesce(m.lifestyle_tags, '{}'::text[]) as lifestyle_tags,
         coalesce(m.personality_answers, '{}'::jsonb) as personality_answers,
         m.gender,
         case when m.birth_date is null then null
              else extract(year from age(current_date, m.birth_date))::integer end as age,
         m.relationship_intention, m.preferred_intentions,
         m.preferred_min_age, m.preferred_max_age,
         l.latitude as candidate_latitude, l.longitude as candidate_longitude,
         coalesce(l.share_approximate, false) as candidate_shares_location
  from public.profiles p
  left join public.member_match_profiles m on m.user_id = p.id
  left join public.member_discovery_locations l on l.user_id = p.id
  cross join me
  where p.id <> (select auth.uid())
    and p.is_discoverable = true
    and coalesce(p.incognito_enabled, false) = false
    and p.visibility in ('public','members')
    and (m.gender is null or m.gender = any(me.preferred_genders))
    and (me.gender is null or m.preferred_genders is null or me.gender = any(m.preferred_genders))
    and (m.birth_date is null or extract(year from age(current_date, m.birth_date))::integer
         between me.preferred_min_age and me.preferred_max_age)
    and (me.my_age is null or m.birth_date is null or
         me.my_age between coalesce(m.preferred_min_age, 18) and coalesce(m.preferred_max_age, 99))
    and (
      me.preferred_max_distance_km is null
      or l.latitude is null or l.longitude is null
      or me.my_latitude is null or me.my_longitude is null
      or not me.my_shares_location or not coalesce(l.share_approximate, false)
      or 6371.0 * acos(least(1.0, greatest(-1.0,
          sin(radians(me.my_latitude)) * sin(radians(l.latitude)) +
          cos(radians(me.my_latitude)) * cos(radians(l.latitude)) *
          cos(radians(l.longitude - me.my_longitude))
      ))) <= me.preferred_max_distance_km
    )
    and not exists (select 1 from public.profile_likes x where x.from_user_id = (select auth.uid()) and x.to_user_id = p.id)
    and not exists (select 1 from public.profile_passes x where x.from_user_id = (select auth.uid()) and x.to_user_id = p.id)
    and not exists (select 1 from public.user_blocks b where
      (b.blocker_id = (select auth.uid()) and b.blocked_user_id = p.id)
      or (b.blocker_id = p.id and b.blocked_user_id = (select auth.uid())))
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
  select s.*, row_number() over(order by coalesce(s.score,0) desc,
    md5(s.id::text || current_date::text || (select auth.uid())::text)) as recommendation_rank
  from scored s
)
select r.id, r.username, r.display_name, r.bio, r.avatar_url, r.country, r.is_verified,
       coalesce(r.score,0), coalesce(r.common_interests,'{}'::text[]),
       coalesce(r.reasons,'{}'::text[]), r.recommendation_rank <= 5, r.gender, r.age
from ranked r
order by coalesce(r.score,0) desc, r.recommendation_rank;
$function$


CREATE OR REPLACE FUNCTION public.get_amora_speed_date_status()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_user uuid := (select auth.uid());
  v_session public.amora_speed_date_sessions%rowtype;
  v_partner uuid;
  v_partner_name text;
  v_partner_avatar text;
  v_has_session boolean := false;
begin
  if v_user is null then raise exception 'Please sign in first.'; end if;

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
$function$


CREATE OR REPLACE FUNCTION public.get_amora_staff_access()
 RETURNS text[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select coalesce((
  select s.permissions from public.amora_admin_staff_permissions s
  where s.user_id=(select auth.uid())
 ),'{}'::text[]);
$function$


CREATE OR REPLACE FUNCTION public.get_amora_visible_profile_memberships(p_user_ids uuid[])
 RETURNS TABLE(user_id uuid, plan text)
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
  select ap.user_id,ap.plan
  from active_plans ap
  join public.profiles p on p.id=ap.user_id
  where public.is_amora_app_available()
    and ap.user_id=any(coalesce(p_user_ids,array[]::uuid[]))
    and (
      ap.user_id=(select auth.uid())
      or public.is_amora_admin()
      or (
        p.is_discoverable=true and p.visibility in ('public','members')
        and (
          coalesce(p.incognito_enabled,false)=false
          or exists(select 1 from public.profile_likes l where l.from_user_id=ap.user_id and l.to_user_id=(select auth.uid()))
          or exists(select 1 from public.matches m where (m.user_a=ap.user_id and m.user_b=(select auth.uid())) or (m.user_b=ap.user_id and m.user_a=(select auth.uid())))
        )
      )
    );
$function$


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
 join public.profiles p on p.id=sel.user_id
 left join active_plans ap on ap.user_id=sel.user_id
 where public.is_amora_app_available()
   and sel.user_id=any(coalesce(p_user_ids,array[]::uuid[]))
   and (
     sel.user_id=(select auth.uid())
     or public.is_amora_admin()
     or (
       p.is_discoverable=true and p.visibility in ('public','members')
       and (
         coalesce(p.incognito_enabled,false)=false
         or exists(select 1 from public.profile_likes l where l.from_user_id=sel.user_id and l.to_user_id=(select auth.uid()))
         or exists(select 1 from public.matches m where (m.user_a=sel.user_id and m.user_b=(select auth.uid())) or (m.user_b=sel.user_id and m.user_a=(select auth.uid())))
       )
     )
   )
   and (
    sel.skin_id in ('classic-crown','modern-edge','star-glow','cherry-blossom','golden-star','ice-crystal')
    or (sel.skin_id in ('pink-hearts','rose-dream','love-glow','neon-heart','purple-galaxy','velvet-bloom','liquid-chrome','aurora-glass') and coalesce(ap.plan,'free') in ('plus','vip','premium'))
    or (sel.skin_id in ('royal-gold','dark-queen','golden-heart','neon-crown','fire-glow','black-luxury','rose-gold','neon-pulse') and coalesce(ap.plan,'free') in ('vip','premium'))
    or (sel.skin_id in ('crystal-aura','galaxy-dream','fire-phoenix','angel-wings','diamond-royale','aurora','celestial') and ap.plan='premium')
    or (sel.skin_id='obsidian-diamond' and (public.is_amora_admin() or exists (
      select 1 from public.profile_skin_purchases psp
      where psp.user_id=sel.user_id and psp.skin_id='obsidian-diamond' and psp.status='successful'
    )))
   );
$function$


CREATE OR REPLACE FUNCTION public.is_amora_admin()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (
    select 1 from public.amora_admins a
    where a.user_id = (select auth.uid())
  );
$function$


CREATE OR REPLACE FUNCTION public.is_amora_app_available()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select public.is_amora_admin()
     or not public.is_amora_feature_enabled('maintenance_mode');
$function$


CREATE OR REPLACE FUNCTION public.is_amora_feature_enabled(p_feature text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$


CREATE OR REPLACE FUNCTION public.is_amora_staff_scope(p_scope text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select p_scope in ('support','moderation','verification','member_lookup','payments_view','health_view')
   and exists (
    select 1 from public.amora_admin_staff_permissions s
    where s.user_id=(select auth.uid())
      and p_scope=any(s.permissions)
   );
$function$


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
end; $function$


CREATE OR REPLACE FUNCTION public.join_amora_speed_date_queue()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_user uuid := (select auth.uid());
  v_candidate uuid;
  v_session public.amora_speed_date_sessions%rowtype;
begin
  if v_user is null then raise exception 'Please sign in to join Speed Dating.'; end if;
  if not public.is_amora_app_available() or not public.is_amora_feature_enabled('discover_enabled') then
    raise exception 'Speed Dating is temporarily unavailable.' using errcode='55000';
  end if;
  if not exists (
    select 1 from public.profiles p
    join public.private_user_details d on d.user_id = p.id
    where p.id = v_user
      and p.is_discoverable = true
      and coalesce(p.incognito_enabled,false) = false
      and p.visibility in ('public','members')
      and d.date_of_birth <= (current_date - interval '18 years')::date
  ) then
    raise exception 'Complete an eligible 18+ discoverable profile before joining Speed Dating.';
  end if;
  if not exists (select 1 from public.member_match_profiles m where m.user_id = v_user) then
    raise exception 'Complete your dating preferences before joining Speed Dating.';
  end if;

  perform pg_advisory_xact_lock(hashtextextended('amora-speed-date-queue', 0));

  select * into v_session
  from public.amora_speed_date_sessions s
  where s.status in ('active','awaiting_decision')
    and (s.participant_a = v_user or s.participant_b = v_user)
  order by s.created_at desc limit 1;
  if found then
    return jsonb_build_object('state','session','session_id',v_session.id,
      'status',v_session.status,'ends_at',v_session.ends_at);
  end if;

  delete from public.amora_speed_date_queue where expires_at <= now();

  with compatible as (select r.id from public.get_amora_recommendations() r)
  select q.user_id into v_candidate
  from public.amora_speed_date_queue q
  join compatible c on c.id=q.user_id
  join public.profiles p on p.id=q.user_id
  join public.private_user_details d on d.user_id=q.user_id
  join public.member_match_profiles mp on mp.user_id=q.user_id
  where q.user_id<>v_user and q.expires_at>now()
    and p.is_discoverable=true and coalesce(p.incognito_enabled,false)=false
    and p.visibility in ('public','members')
    and d.date_of_birth <= (current_date - interval '18 years')::date
    and not exists (
      select 1 from public.user_blocks b
      where (b.blocker_id=v_user and b.blocked_user_id=q.user_id)
         or (b.blocker_id=q.user_id and b.blocked_user_id=v_user)
    )
    and not exists (
      select 1 from public.amora_speed_date_sessions old
      where old.participant_a=least(v_user,q.user_id)
        and old.participant_b=greatest(v_user,q.user_id)
        and old.status in ('matched','passed')
    )
    and not exists (
      select 1 from public.amora_speed_date_sessions active
      where active.status in ('active','awaiting_decision')
        and (active.participant_a=q.user_id or active.participant_b=q.user_id)
    )
  order by q.joined_at
  for update of q skip locked limit 1;

  if v_candidate is not null then
    insert into public.amora_speed_date_sessions(participant_a,participant_b)
    values(v_candidate,v_user) returning * into v_session;
    delete from public.amora_speed_date_queue where user_id in(v_candidate,v_user);
    return jsonb_build_object('state','session','session_id',v_session.id,
      'status',v_session.status,'ends_at',v_session.ends_at);
  end if;

  insert into public.amora_speed_date_queue(user_id,joined_at,expires_at)
  values(v_user,now(),now()+interval '5 minutes')
  on conflict(user_id) do update set joined_at=excluded.joined_at,expires_at=excluded.expires_at;
  return jsonb_build_object('state','waiting','expires_at',now()+interval '5 minutes');
end;
$function$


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
end; $function$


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
$function$


CREATE OR REPLACE FUNCTION public.leave_amora_speed_date()
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_user uuid := (select auth.uid());
begin
  if v_user is null then raise exception 'Please sign in first.'; end if;
  perform pg_advisory_xact_lock(hashtextextended('amora-speed-date-queue', 0));
  delete from public.amora_speed_date_queue where user_id=v_user;
  update public.amora_speed_date_sessions
  set status='cancelled'
  where status in ('active','awaiting_decision')
    and (participant_a=v_user or participant_b=v_user);
  return true;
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
$function$


CREATE OR REPLACE FUNCTION public.process_amora_membership_payment(p_reference text, p_paid_at timestamp with time zone)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_payment record;
  v_subscription_id uuid;
  v_expected_amount integer;
  v_paid_at timestamptz := coalesce(p_paid_at, now());
begin
  select p.id, p.user_id, p.plan, p.amount_kes, p.currency, p.status
    into v_payment
  from public.membership_payments p
  where p.reference = p_reference
  for update;

  if not found then raise exception 'Payment reference not found'; end if;
  if v_payment.status = 'successful' then return false; end if;
  if v_payment.status <> 'pending' then raise exception 'Payment is not pending'; end if;
  v_expected_amount := case v_payment.plan
    when 'plus' then 299
    when 'vip' then 499
    when 'premium' then 799
    else -1
  end;
  if v_payment.currency <> 'KES' or v_payment.amount_kes <> v_expected_amount then
    raise exception 'Payment amount or currency does not match the membership plan';
  end if;

  select s.id into v_subscription_id
  from public.membership_subscriptions s
  where s.user_id = v_payment.user_id
    and s.status = 'active'
    and (s.current_period_end is null or s.current_period_end > v_paid_at)
  order by s.current_period_end desc nulls first, s.created_at desc
  limit 1
  for update;

  if v_subscription_id is not null then
    update public.membership_subscriptions
    set plan = v_payment.plan,
        status = 'active',
        current_period_start = v_paid_at,
        current_period_end = v_paid_at + interval '30 days',
        updated_at = now()
    where id = v_subscription_id;
  else
    insert into public.membership_subscriptions (
      user_id, plan, status, current_period_start, current_period_end
    ) values (
      v_payment.user_id, v_payment.plan, 'active', v_paid_at, v_paid_at + interval '30 days'
    );
  end if;

  update public.membership_payments
  set status = 'successful', paid_at = v_paid_at
  where id = v_payment.id and status = 'pending';

  if not found then raise exception 'Payment was already processed'; end if;
  return true;
end;
$function$


CREATE OR REPLACE FUNCTION public.protect_profile_verified_flag()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if new.is_verified is distinct from old.is_verified
     and (select auth.uid()) is not null
     and not public.is_amora_admin() then
    raise exception 'Only Amora administrators can change verification status'
      using errcode = '42501';
  end if;
  return new;
end;
$function$


CREATE OR REPLACE FUNCTION public.remove_match_after_block()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  delete from public.profile_likes l
  where (l.from_user_id = new.blocker_id and l.to_user_id = new.blocked_user_id)
     or (l.from_user_id = new.blocked_user_id and l.to_user_id = new.blocker_id);

  delete from public.matches m
  where (m.user_a = new.blocker_id and m.user_b = new.blocked_user_id)
     or (m.user_a = new.blocked_user_id and m.user_b = new.blocker_id);

  return new;
end;
$function$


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
  if p_response='accepted' and not public.is_amora_admin()
     and not public.is_amora_feature_enabled('group_dates_enabled') then
    raise exception 'Group Dates are temporarily unavailable.' using errcode='55000';
  end if;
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


CREATE OR REPLACE FUNCTION public.respond_amora_speed_date(p_session_id uuid, p_like boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_user uuid := (select auth.uid());
  v_session public.amora_speed_date_sessions%rowtype;
  v_match_id uuid;
begin
  if v_user is null then raise exception 'Please sign in first.'; end if;
  select * into v_session from public.amora_speed_date_sessions
  where id=p_session_id for update;
  if not found or (v_session.participant_a<>v_user and v_session.participant_b<>v_user) then
    raise exception 'Speed date session not found.';
  end if;
  if v_session.status<>'awaiting_decision' then
    raise exception 'Finish your video date before choosing Like or Pass.';
  end if;
  if v_session.decision_expires_at is not null and v_session.decision_expires_at<=now() then
    raise exception 'The Speed Dating decision window has expired.';
  end if;
  if exists (
    select 1 from public.user_blocks b
    where (b.blocker_id=v_session.participant_a and b.blocked_user_id=v_session.participant_b)
       or (b.blocker_id=v_session.participant_b and b.blocked_user_id=v_session.participant_a)
  ) then
    raise exception 'This speed date is no longer available.';
  end if;

  if v_user=v_session.participant_a then
    update public.amora_speed_date_sessions
    set participant_a_liked=p_like,
        status=case when p_like then 'awaiting_decision' else 'passed' end,
        decision_expires_at=case when p_like then coalesce(decision_expires_at,now()+interval '2 minutes') else null end
    where id=p_session_id returning * into v_session;
  else
    update public.amora_speed_date_sessions
    set participant_b_liked=p_like,
        status=case when p_like then 'awaiting_decision' else 'passed' end,
        decision_expires_at=case when p_like then coalesce(decision_expires_at,now()+interval '2 minutes') else null end
    where id=p_session_id returning * into v_session;
  end if;

  if v_session.participant_a_liked is true and v_session.participant_b_liked is true then
    insert into public.matches(user_a,user_b)
    values (least(v_session.participant_a,v_session.participant_b),greatest(v_session.participant_a,v_session.participant_b))
    on conflict (user_a,user_b) do nothing;
    select m.id into v_match_id from public.matches m
    where m.user_a=least(v_session.participant_a,v_session.participant_b)
      and m.user_b=greatest(v_session.participant_a,v_session.participant_b)
    limit 1;
    insert into public.conversations(match_id) values (v_match_id)
    on conflict (match_id) do nothing;
    update public.amora_speed_date_sessions
    set status='matched',match_id=v_match_id,decision_expires_at=null
    where id=p_session_id;
    return jsonb_build_object('status','matched','match_id',v_match_id);
  end if;

  if not p_like then
    update public.amora_speed_date_sessions set status='passed' where id=p_session_id;
    return jsonb_build_object('status','passed');
  end if;

  return jsonb_build_object('status','awaiting_decision');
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
$function$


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
  if not exists (select 1 from public.profiles p where p.id = p_to_user_id and p.is_discoverable = true and coalesce(p.incognito_enabled, false) = false and p.visibility in ('public','members')) then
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


CREATE OR REPLACE FUNCTION public.send_amora_priority_like(p_to_user_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_user uuid := (select auth.uid());
  v_plan text;
  v_like_limit integer;
  v_like_used integer;
  v_priority_limit integer;
  v_priority_used integer;
begin
  if not public.is_amora_admin() and not public.is_amora_feature_enabled('discover_enabled') then
    raise exception 'Discover is temporarily unavailable.' using errcode='55000';
  end if;
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if v_user is null then raise exception 'Please log in first.'; end if;
  if p_to_user_id is null or p_to_user_id = v_user then
    raise exception 'You cannot Priority Like this profile.';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(v_user::text, 0));

  if exists (
    select 1 from public.profile_likes
    where from_user_id = v_user and to_user_id = p_to_user_id
  ) then
    raise exception 'You have already liked this member.';
  end if;

  if not exists (
    select 1 from public.profiles p
    where p.id = p_to_user_id
      and p.is_discoverable = true
      and coalesce(p.incognito_enabled, false) = false
      and p.visibility in ('public','members')
  ) then
    raise exception 'This profile is not available.';
  end if;

  if exists (
    select 1 from public.user_blocks b
    where (b.blocker_id = v_user and b.blocked_user_id = p_to_user_id)
       or (b.blocker_id = p_to_user_id and b.blocked_user_id = v_user)
  ) then
    raise exception 'This profile is not available.';
  end if;

  v_plan := public.amora_current_membership_plan();
  v_priority_limit := case v_plan when 'vip' then 3 when 'premium' then 5 else 0 end;
  if v_priority_limit = 0 then
    raise exception 'Priority Likes are available with VIP and Premium memberships.';
  end if;

  select count(*)::integer into v_priority_used
  from public.profile_likes
  where from_user_id = v_user
    and is_priority = true
    and created_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc';

  if v_priority_used >= v_priority_limit then
    raise exception 'You have used all your Priority Likes for today. Your limit resets at midnight UTC.';
  end if;

  v_like_limit := case v_plan when 'plus' then 100 when 'vip' then 200 when 'premium' then null else 25 end;
  select count(*)::integer into v_like_used
  from public.profile_likes
  where from_user_id = v_user
    and created_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc';

  if v_like_limit is not null and v_like_used >= v_like_limit then
    raise exception 'You have reached daily like limit for your plan.';
  end if;

  insert into public.profile_likes(from_user_id, to_user_id, is_priority)
  values (v_user, p_to_user_id, true);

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
  if not exists (
    select 1 from public.profiles p where p.id = p_to_user_id
      and p.is_discoverable = true
      and coalesce(p.incognito_enabled, false) = false
      and p.visibility in ('public','members')
  ) then raise exception 'This profile is not available.'; end if;
  if exists (select 1 from public.user_blocks b where (b.blocker_id = v_user and b.blocked_user_id = p_to_user_id) or (b.blocker_id = p_to_user_id and b.blocked_user_id = v_user)) then
    raise exception 'This profile is not available.';
  end if;
  v_plan := public.amora_current_membership_plan();
  v_super_limit := case v_plan when 'plus' then 3 when 'vip' then 5 when 'premium' then 10 else 1 end;
  v_like_limit := case v_plan when 'plus' then 100 when 'vip' then 200 when 'premium' then null else 25 end;
  select count(*)::integer into v_super_used from public.profile_super_likes
  where from_user_id = v_user and created_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc';
  if v_super_used >= v_super_limit then raise exception 'You have used all your Super Likes for today. Your limit resets at midnight UTC.'; end if;
  select count(*)::integer into v_like_used from public.profile_likes
  where from_user_id = v_user and created_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc';
  if v_like_limit is not null and v_like_used >= v_like_limit then raise exception 'You have reached daily like limit for your plan.'; end if;
  insert into public.profile_super_likes(from_user_id,to_user_id) values (v_user,p_to_user_id);
  insert into public.profile_likes(from_user_id,to_user_id) values (v_user,p_to_user_id);
  return true;
end;
$function$


CREATE OR REPLACE FUNCTION public.set_amora_nearby_sharing(p_share boolean)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  update public.member_discovery_locations
  set share_approximate = coalesce(p_share,false), updated_at = now()
  where user_id = (select auth.uid());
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
$function$

