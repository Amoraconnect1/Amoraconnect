-- AmoraConnect scoped staff access for moderation and verification.
-- Draft only. Depends on candidate bundle 04 staff permission functions/tables,
-- bundle 01 member report/risk/verification objects, and bundle 07 content moderation.
-- No production DDL has been executed.

begin;

create or replace function public.admin_list_member_reports()
returns table(
  report_id uuid,
  reported_user_id uuid,
  reported_username text,
  reported_display_name text,
  reporter_username text,
  reporter_display_name text,
  reason text,
  details text,
  status text,
  created_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.is_amora_admin() and not public.is_amora_staff_scope('moderation') then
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
$$;

create or replace function public.admin_review_member_report(
  p_report_id uuid,
  p_status text,
  p_review_note text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_amora_admin() and not public.is_amora_staff_scope('moderation') then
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
$$;

create or replace function public.admin_list_risk_flags()
returns table(flag_id uuid, member_id uuid, username text, display_name text, signal_code text, signal_label text, severity text, report_count integer, signal_summary text, created_at timestamptz)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if not public.is_amora_admin() and not public.is_amora_staff_scope('moderation') then raise exception 'Administrator access required' using errcode = '42501'; end if;
  return query
  select f.id, f.member_id, p.username, p.display_name, f.signal_code,
    case f.signal_code when 'underage_report' then 'Underage safety concern' else 'Multiple independent reports' end,
    f.severity, f.report_count, f.signal_summary, f.created_at
  from public.amora_risk_flags f
  left join public.profiles p on p.id = f.member_id
  where f.status = 'open'
  order by case f.severity when 'high' then 0 else 1 end, f.created_at asc;
end;
$$;

create or replace function public.admin_review_risk_flag(p_flag_id uuid, p_decision text, p_review_note text default null)
returns void language plpgsql security definer set search_path = ''
as $$
begin
  if not public.is_amora_admin() and not public.is_amora_staff_scope('moderation') then raise exception 'Administrator access required' using errcode = '42501'; end if;
  if p_decision not in ('reviewed','action_required') then raise exception 'Invalid review decision'; end if;
  if p_review_note is not null and length(p_review_note) > 500 then raise exception 'Review note is too long'; end if;
  update public.amora_risk_flags set status = p_decision, reviewed_at = now(), reviewer_id = (select auth.uid()), review_note = nullif(trim(p_review_note),'')
  where id = p_flag_id and status = 'open';
  if not found then raise exception 'Open risk signal not found'; end if;
end;
$$;

create or replace function public.admin_list_pending_moments()
returns table(moment_id uuid,user_id uuid,username text,display_name text,media_path text,media_type text,caption text,created_at timestamptz)
language plpgsql stable security definer set search_path = ''
as $admin_moments$
begin
  if not public.is_amora_admin() and not public.is_amora_staff_scope('moderation') then raise exception 'Administrator access required' using errcode='42501'; end if;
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
  if not public.is_amora_admin() and not public.is_amora_staff_scope('moderation') then raise exception 'Administrator access required' using errcode='42501'; end if;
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
  if not public.is_amora_admin() and not public.is_amora_staff_scope('moderation') then raise exception 'Administrator access required' using errcode='42501'; end if;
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
  if not public.is_amora_admin() and not public.is_amora_staff_scope('moderation') then raise exception 'Administrator access required' using errcode='42501'; end if;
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
  if not public.is_amora_admin() and not public.is_amora_staff_scope('moderation') then raise exception 'Administrator access required' using errcode='42501'; end if;
  if p_limit is null or p_limit<1 or p_limit>100 then raise exception 'Limit must be between 1 and 100'; end if;
  return query select a.id,a.actor_id,a.content_type,a.content_id,a.previous_status,a.new_status,a.review_note,a.created_at
  from public.amora_admin_content_moderation_audit a
  order by a.created_at desc limit p_limit;
end;
$admin_content_audit$;

create or replace function public.admin_list_pending_social_content()
returns table(content_type text,content_id uuid,owner_id uuid,username text,display_name text,title text,body text,created_at timestamptz)
language plpgsql stable security definer set search_path=''
as $admin_social_queue$
begin
  if not public.is_amora_admin() and not public.is_amora_staff_scope('moderation') then raise exception 'Administrator access required' using errcode='42501'; end if;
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
  if not public.is_amora_admin() and not public.is_amora_staff_scope('moderation') then raise exception 'Administrator access required' using errcode='42501'; end if;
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

create or replace function public.admin_list_verification_requests()
returns table (
  request_id uuid,
  member_id uuid,
  selfie_path text,
  submitted_at timestamptz,
  member_username text,
  member_display_name text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.is_amora_admin() and not public.is_amora_staff_scope('verification') then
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
$$;

create or replace function public.admin_review_verification_request(
  p_request_id uuid,
  p_decision text,
  p_review_note text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid;
begin
  if not public.is_amora_admin() and not public.is_amora_staff_scope('verification') then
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
$$;

revoke all on function public.admin_list_member_reports() from public, anon, service_role;
grant execute on function public.admin_list_member_reports() to authenticated;
revoke all on function public.admin_review_member_report(uuid,text,text) from public, anon, service_role;
grant execute on function public.admin_review_member_report(uuid,text,text) to authenticated;
revoke all on function public.admin_list_risk_flags() from public, anon, service_role;
grant execute on function public.admin_list_risk_flags() to authenticated;
revoke all on function public.admin_review_risk_flag(uuid,text,text) from public, anon, service_role;
grant execute on function public.admin_review_risk_flag(uuid,text,text) to authenticated;
revoke all on function public.admin_list_pending_moments() from public, anon, service_role;
grant execute on function public.admin_list_pending_moments() to authenticated;
revoke all on function public.admin_review_moment(uuid,text,text) from public, anon, service_role;
grant execute on function public.admin_review_moment(uuid,text,text) to authenticated;
revoke all on function public.admin_list_pending_moment_comments() from public, anon, service_role;
grant execute on function public.admin_list_pending_moment_comments() to authenticated;
revoke all on function public.admin_review_moment_comment(uuid,text,text) from public, anon, service_role;
grant execute on function public.admin_review_moment_comment(uuid,text,text) to authenticated;
revoke all on function public.admin_list_content_moderation_audit(integer) from public, anon, service_role;
grant execute on function public.admin_list_content_moderation_audit(integer) to authenticated;
revoke all on function public.admin_list_pending_social_content() from public, anon, service_role;
grant execute on function public.admin_list_pending_social_content() to authenticated;
revoke all on function public.admin_review_social_content(text,uuid,text,text) from public, anon, service_role;
grant execute on function public.admin_review_social_content(text,uuid,text,text) to authenticated;
revoke all on function public.admin_list_verification_requests() from public, anon, service_role;
grant execute on function public.admin_list_verification_requests() to authenticated;
revoke all on function public.admin_review_verification_request(uuid,text,text) from public, anon, service_role;
grant execute on function public.admin_review_verification_request(uuid,text,text) to authenticated;

drop policy if exists "Amora admins can review private Moment media" on storage.objects;
create policy "Amora admins and moderators can review private Moment media"
on storage.objects for select to authenticated
using (
  bucket_id='moments'
  and (
    public.is_amora_admin()
    or public.is_amora_staff_scope('moderation')
  )
);

commit;


-- Verification-scoped staff may review private verification selfies and
-- set the verified flag only through the guarded review RPC.
drop policy if exists "Amora admins can read verification selfies" on storage.objects;
create policy "Amora admins and verification staff can read verification selfies"
on storage.objects for select to authenticated
using (
  bucket_id='verification-selfies'
  and (
    public.is_amora_admin()
    or public.is_amora_staff_scope('verification')
  )
);

create or replace function public.protect_profile_verified_flag()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.is_verified is distinct from old.is_verified
     and (select auth.uid()) is not null
     and not public.is_amora_admin()
     and not public.is_amora_staff_scope('verification') then
    raise exception 'Only authorized verification staff can change verification status'
      using errcode = '42501';
  end if;
  return new;
end;
$$;
