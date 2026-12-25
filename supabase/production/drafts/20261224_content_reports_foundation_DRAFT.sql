-- Production-specific content-report target and moderator review foundation.
-- DRAFT ONLY. Requires the report moderation/staff foundations and all social modules.
-- Existing member reports remain valid with NULL target_type/target_id.

do $preflight$
begin
  if to_regclass('public.member_reports') is null
     or to_regclass('public.member_report_reviews') is null
     or to_regclass('public.profiles') is null
     or to_regclass('public.amora_group_dates') is null
     or to_regclass('public.amora_group_date_members') is null
     or to_regclass('public.amora_communities') is null
     or to_regclass('public.amora_community_members') is null
     or to_regclass('public.amora_community_posts') is null
     or to_regclass('public.amora_events') is null
     or to_regclass('public.amora_music_shares') is null then
    raise exception 'Content reports require all member, moderation and social feature tables';
  end if;
  if to_regprocedure('public.is_amora_staff(text)') is null
     or to_regprocedure('public.admin_review_member_report(uuid,text,text)') is null
     or to_regprocedure('public.are_users_blocked(uuid,uuid)') is null
     or to_regprocedure('public.is_amora_feature_enabled(text)') is null then
    raise exception 'Content reports require staff, review, block and feature helpers';
  end if;
  if not exists (select 1 from information_schema.columns where table_schema='public' and table_name='member_reports' and column_name='reviewed_by')
     or not exists (select 1 from information_schema.columns where table_schema='public' and table_name='member_reports' and column_name='review_note') then
    raise exception 'Apply report moderation foundation before content reports';
  end if;
  if exists (select 1 from information_schema.columns where table_schema='public' and table_name='member_reports' and column_name in ('target_type','target_id')) then
    raise exception 'Content report target columns already exist; inspect before applying';
  end if;
  if not exists (
    select 1 from pg_policies
    where schemaname='public' and tablename='member_reports'
      and policyname='Members can submit reports about other users' and cmd='INSERT'
  ) then
    raise exception 'Expected member report insert policy was not found';
  end if;
end;
$preflight$;

begin;

alter table public.member_reports
  add column target_type text,
  add column target_id uuid,
  add constraint member_reports_target_check
  check (
    (target_type is null and target_id is null)
    or (
      target_type in ('community_post','event','group_date','music_share')
      and target_id is not null
    )
  );

create unique index member_reports_content_target_uidx
  on public.member_reports(reporter_id,target_type,target_id)
  where target_type is not null;

-- Keep the existing member-report client contract, but prevent direct client
-- inserts from manufacturing content targets. Content reports must use the
-- validating RPC below.
drop policy "Members can submit reports about other users" on public.member_reports;
create policy "Members can submit member reports"
on public.member_reports for insert to authenticated
with check (
  reporter_id=(select auth.uid())
  and reporter_id<>reported_user_id
  and target_type is null
  and target_id is null
);

create or replace function public.submit_amora_content_report(
  p_target_type text,
  p_target_id uuid,
  p_reason text,
  p_details text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_reporter uuid := (select auth.uid());
  v_reported uuid;
  v_community_id uuid;
  v_report_id uuid;
  v_details text := nullif(trim(coalesce(p_details,'')),'');
begin
  if v_reporter is null then
    raise exception 'Sign in to submit a report.' using errcode='42501';
  end if;
  if p_target_id is null or p_target_type is null or p_target_type not in ('community_post','event','group_date','music_share') then
    raise exception 'Choose valid content to report.' using errcode='22023';
  end if;
  if p_reason is null or p_reason not in ('fake_profile','harassment','inappropriate_content','spam','underage','scam','other') then
    raise exception 'Choose a valid report reason.' using errcode='22023';
  end if;
  if char_length(coalesce(v_details,''))>1000 then
    raise exception 'Report details are too long.' using errcode='22023';
  end if;

  if p_target_type='community_post' then
    if not public.is_amora_feature_enabled('communities_enabled') then
      raise exception 'Communities are unavailable.' using errcode='55000';
    end if;
    select p.user_id,p.community_id into v_reported,v_community_id
    from public.amora_community_posts p
    join public.amora_communities c on c.id=p.community_id and c.is_active
    where p.id=p_target_id;
    if not found or not exists (
      select 1 from public.amora_community_members m
      where m.community_id=v_community_id and m.user_id=v_reporter
    ) then
      raise exception 'You cannot report content you cannot access.' using errcode='42501';
    end if;

  elsif p_target_type='event' then
    if not public.is_amora_feature_enabled('events_enabled') then
      raise exception 'Events are unavailable.' using errcode='55000';
    end if;
    select e.host_user_id into v_reported
    from public.amora_events e
    where e.id=p_target_id and e.status='planned' and e.starts_at>now();
    if not found then
      raise exception 'You cannot report an unavailable event.' using errcode='P0002';
    end if;

  elsif p_target_type='group_date' then
    if not public.is_amora_feature_enabled('group_dates_enabled') then
      raise exception 'Group Dates are unavailable.' using errcode='55000';
    end if;
    select d.host_user_id into v_reported
    from public.amora_group_dates d
    where d.id=p_target_id and d.status='planned' and d.starts_at>now();
    if not found or not exists (
      select 1 from public.amora_group_date_members m
      where m.group_date_id=p_target_id and m.user_id=v_reporter
    ) then
      raise exception 'You cannot report a group date you cannot access.' using errcode='42501';
    end if;

  elsif p_target_type='music_share' then
    if not public.is_amora_feature_enabled('music_enabled') then
      raise exception 'Music Discovery is unavailable.' using errcode='55000';
    end if;
    select s.user_id into v_reported
    from public.amora_music_shares s
    join public.profiles p on p.id=s.user_id
    where s.id=p_target_id
      and p.is_discoverable=true
      and p.visibility in ('public','members');
    if not found then
      raise exception 'You cannot report a music share you cannot access.' using errcode='42501';
    end if;
  end if;

  if v_reported is null or v_reported=v_reporter then
    raise exception 'You cannot report your own content.' using errcode='42501';
  end if;
  if public.are_users_blocked(v_reporter,v_reported) then
    raise exception 'You cannot report content hidden by a block.' using errcode='42501';
  end if;

  insert into public.member_reports(
    reporter_id,reported_user_id,reason,details,status,target_type,target_id
  ) values (
    v_reporter,v_reported,p_reason,coalesce(v_details,''),'pending',p_target_type,p_target_id
  ) returning id into v_report_id;

  return v_report_id;
exception
  when unique_violation then
    raise exception 'You have already reported this content.' using errcode='23505';
end;
$fn$;

-- Keep the existing member-report queue focused on member-to-member reports.
-- Content-target reports are shown in the separate content moderation queue.
-- Preserve anonymized labels from the account-retention migration.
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
as $fn$
begin
  if not public.is_amora_staff('reports') then
    raise exception 'Administrator access required' using errcode='42501';
  end if;
  return query
  select r.id,r.reported_user_id,
    coalesce(reported.username,'deleted-member'),
    coalesce(reported.display_name,'Deleted member'),
    coalesce(reporter.username,'deleted-member'),
    coalesce(reporter.display_name,'Deleted member'),
    r.reason,r.details,r.status,r.created_at
  from public.member_reports r
  left join public.profiles reported on reported.id=r.reported_user_id
  left join public.profiles reporter on reporter.id=r.reporter_id
  where r.target_type is null
    and r.status in ('pending','reviewing')
  order by case when r.status='pending' then 0 else 1 end,r.created_at asc
  limit 100;
end;
$fn$;
revoke all on function public.admin_list_member_reports() from public,anon;
grant execute on function public.admin_list_member_reports() to authenticated;

create or replace function public.admin_list_content_reports()
returns table(
  report_id uuid,
  target_type text,
  target_id uuid,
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
as $fn$
begin
  if not public.is_amora_staff('reports') then
    raise exception 'Administrator access required' using errcode='42501';
  end if;
  return query
  select r.id,r.target_type,r.target_id,r.reported_user_id,
    coalesce(reported.username,'deleted-member'),
    coalesce(reported.display_name,'Deleted member'),
    coalesce(reporter.username,'deleted-member'),
    coalesce(reporter.display_name,'Deleted member'),
    r.reason,r.details,r.status,r.created_at
  from public.member_reports r
  left join public.profiles reported on reported.id=r.reported_user_id
  left join public.profiles reporter on reporter.id=r.reporter_id
  where r.target_type is not null
    and r.status in ('pending','reviewing')
  order by r.created_at desc
  limit 100;
end;
$fn$;

create or replace function public.admin_get_reported_content(p_report_id uuid)
returns table(
  target_type text,
  content_title text,
  content_body text,
  content_link text,
  context text
)
language plpgsql
stable
security definer
set search_path = ''
as $fn$
declare
  v_type text;
  v_target uuid;
  v_title text;
  v_body text;
  v_link text;
  v_context text;
begin
  if not public.is_amora_staff('reports') then
    raise exception 'Administrator access required' using errcode='42501';
  end if;
  select r.target_type,r.target_id into v_type,v_target
  from public.member_reports r
  where r.id=p_report_id and r.target_type is not null;
  if not found then
    raise exception 'Content report not found.' using errcode='P0002';
  end if;

  if v_type='community_post' then
    select c.name,p.body,'Community post' into v_title,v_body,v_context
    from public.amora_community_posts p
    join public.amora_communities c on c.id=p.community_id
    where p.id=v_target;
  elsif v_type='event' then
    select e.title,e.description,concat_ws(' · ',e.venue,e.starts_at::text)
      into v_title,v_body,v_context
    from public.amora_events e where e.id=v_target;
  elsif v_type='group_date' then
    select d.title,d.description,concat_ws(' · ',d.venue,d.starts_at::text)
      into v_title,v_body,v_context
    from public.amora_group_dates d where d.id=v_target;
  elsif v_type='music_share' then
    select s.title || ' — ' || s.artist,s.note,s.music_url,'Music share'
      into v_title,v_body,v_link,v_context
    from public.amora_music_shares s where s.id=v_target;
  end if;

  return query select v_type,coalesce(v_title,'Content unavailable or deleted'),
    coalesce(v_body,''),v_link,coalesce(v_context,'');
end;
$fn$;

revoke all on function public.submit_amora_content_report(text,uuid,text,text) from public,anon;
revoke all on function public.admin_list_content_reports() from public,anon;
revoke all on function public.admin_get_reported_content(uuid) from public,anon;
grant execute on function public.submit_amora_content_report(text,uuid,text,text) to authenticated;
grant execute on function public.admin_list_content_reports() to authenticated;
grant execute on function public.admin_get_reported_content(uuid) to authenticated;

comment on column public.member_reports.target_type is
  'Optional content target type; null for ordinary member reports.';
comment on column public.member_reports.target_id is
  'Optional social content identifier; cleared on account deletion under the retention policy.';

commit;
