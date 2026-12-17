-- AmoraConnect social content reporting and scoped moderation queue.
-- Draft only. Depends on communities/events/music schema and admin/staff
-- authorization foundations (candidate bundles 02, 04 and 07).
-- No production DDL has been executed.

begin;

create table if not exists public.amora_social_content_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid null references auth.users(id) on delete set null,
  reported_user_id uuid null references auth.users(id) on delete set null,
  subject_type text not null check (subject_type in ('community','community_post','event','music_share')),
  subject_id uuid not null,
  reason text not null check (reason in (
    'harassment','hate_or_abuse','sexual_content','spam_or_scam',
    'misinformation','unsafe_meetup','other'
  )),
  details text null check (details is null or char_length(details) <= 500),
  status text not null default 'pending' check (status in ('pending','reviewing','resolved','dismissed')),
  reviewer_id uuid null references auth.users(id) on delete set null,
  review_note text null check (review_note is null or char_length(review_note) <= 500),
  created_at timestamptz not null default now(),
  reviewed_at timestamptz null
);

create unique index if not exists amora_social_content_reports_one_open_per_reporter_idx
  on public.amora_social_content_reports(reporter_id,subject_type,subject_id)
  where status in ('pending','reviewing') and reporter_id is not null;

create index if not exists amora_social_content_reports_queue_idx
  on public.amora_social_content_reports(status,created_at asc);

create table if not exists public.amora_social_content_report_audit (
  id uuid primary key default gen_random_uuid(),
  report_id uuid null references public.amora_social_content_reports(id) on delete set null,
  actor_id uuid null references auth.users(id) on delete set null,
  previous_status text not null,
  new_status text not null,
  review_note text null,
  created_at timestamptz not null default now()
);

alter table public.amora_social_content_reports enable row level security;
alter table public.amora_social_content_report_audit enable row level security;
revoke all on public.amora_social_content_reports,public.amora_social_content_report_audit from public,anon,authenticated;
grant all on public.amora_social_content_reports,public.amora_social_content_report_audit to service_role;

create or replace function public.report_amora_social_content(
  p_subject_type text,
  p_subject_id uuid,
  p_reason text,
  p_details text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_reporter uuid := (select auth.uid());
  v_owner uuid;
  v_report_id uuid;
begin
  if v_reporter is null then
    raise exception 'Sign in to report content' using errcode='42501';
  end if;
  if p_subject_type is null or p_subject_type not in ('community','community_post','event','music_share') then
    raise exception 'Unsupported content type';
  end if;
  if p_reason is null or p_reason not in ('harassment','hate_or_abuse','sexual_content','spam_or_scam','misinformation','unsafe_meetup','other') then
    raise exception 'Choose a valid report reason';
  end if;
  if p_details is not null and char_length(p_details)>500 then
    raise exception 'Report details must be 500 characters or fewer';
  end if;

  if p_subject_type='community' then
    select c.created_by into v_owner from public.amora_communities c
    where c.id=p_subject_id and c.is_active;
  elsif p_subject_type='community_post' then
    select p.user_id into v_owner from public.amora_community_posts p
    where p.id=p_subject_id;
  elsif p_subject_type='event' then
    select e.host_user_id into v_owner from public.amora_events e
    where e.id=p_subject_id and e.status='planned';
  elsif p_subject_type='music_share' then
    select m.user_id into v_owner from public.amora_music_shares m
    where m.id=p_subject_id;
  end if;

  if not found then raise exception 'This content is no longer available'; end if;
  if v_owner=v_reporter then raise exception 'You cannot report your own content'; end if;
  if exists(
    select 1 from public.amora_social_content_reports r
    where r.reporter_id=v_reporter and r.subject_type=p_subject_type
      and r.subject_id=p_subject_id and r.status in ('pending','reviewing')
  ) then
    raise exception 'You have already reported this content';
  end if;

  begin
    insert into public.amora_social_content_reports(
      reporter_id,reported_user_id,subject_type,subject_id,reason,details
    ) values (
      v_reporter,v_owner,p_subject_type,p_subject_id,p_reason,nullif(trim(p_details),'')
    ) returning id into v_report_id;
  exception when unique_violation then
    raise exception 'You have already reported this content';
  end;
  return v_report_id;
end;
$function$;

create or replace function public.admin_list_social_content_reports()
returns table(
  report_id uuid,
  subject_type text,
  subject_id uuid,
  subject_label text,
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
as $function$
begin
  if not public.is_amora_admin()
     and not public.is_amora_staff_scope('moderation') then
    raise exception 'Moderation permission required' using errcode='42501';
  end if;
  return query
    select r.id,r.subject_type,r.subject_id,
      case r.subject_type
        when 'community' then (select c.name from public.amora_communities c where c.id=r.subject_id)
        when 'community_post' then (select left(p.body,180) from public.amora_community_posts p where p.id=r.subject_id)
        when 'event' then (select e.title from public.amora_events e where e.id=r.subject_id)
        when 'music_share' then (select m.title || ' — ' || m.artist from public.amora_music_shares m where m.id=r.subject_id)
      end,
      r.reported_user_id,reported.username,reported.display_name,reporter.username,reporter.display_name,
      r.reason,r.details,r.status,r.created_at
    from public.amora_social_content_reports r
    left join public.profiles reported on reported.id=r.reported_user_id
    left join public.profiles reporter on reporter.id=r.reporter_id
    where r.status in ('pending','reviewing')
    order by r.created_at asc
    limit 200;
end;
$function$;

create or replace function public.admin_review_social_content_report(
  p_report_id uuid,
  p_status text,
  p_review_note text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_previous text;
begin
  if not public.is_amora_admin()
     and not public.is_amora_staff_scope('moderation') then
    raise exception 'Moderation permission required' using errcode='42501';
  end if;
  if p_status is null or p_status not in ('reviewing','resolved','dismissed') then
    raise exception 'Invalid report status';
  end if;
  if p_review_note is not null and char_length(p_review_note)>500 then
    raise exception 'Review note is too long';
  end if;

  select status into v_previous
  from public.amora_social_content_reports
  where id=p_report_id and status in ('pending','reviewing')
  for update;
  if v_previous is null then raise exception 'Open content report not found'; end if;

  update public.amora_social_content_reports
  set status=p_status,reviewer_id=(select auth.uid()),
      review_note=nullif(trim(p_review_note),''),reviewed_at=now()
  where id=p_report_id;

  insert into public.amora_social_content_report_audit(
    report_id,actor_id,previous_status,new_status,review_note
  ) values(
    p_report_id,(select auth.uid()),v_previous,p_status,nullif(trim(p_review_note),'')
  );
end;
$function$;

revoke all on function public.report_amora_social_content(text,uuid,text,text) from public,anon;
revoke all on function public.admin_list_social_content_reports() from public,anon,service_role;
revoke all on function public.admin_review_social_content_report(uuid,text,text) from public,anon,service_role;
grant execute on function public.report_amora_social_content(text,uuid,text,text) to authenticated;
grant execute on function public.admin_list_social_content_reports() to authenticated;
grant execute on function public.admin_review_social_content_report(uuid,text,text) to authenticated;

commit;
