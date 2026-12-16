-- AmoraConnect member report moderation centre.
-- Apply only to a separate development database before any production rollout.
begin;

alter table public.member_reports
  add column if not exists reviewed_by uuid references auth.users(id) on delete set null,
  add column if not exists review_note text;

alter table public.member_reports
  drop constraint if exists member_reports_review_note_check;
alter table public.member_reports
  add constraint member_reports_review_note_check
  check (review_note is null or char_length(review_note) <= 500);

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
$$;
revoke all on function public.admin_list_member_reports() from public, anon;
grant execute on function public.admin_list_member_reports() to authenticated;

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
$$;
revoke all on function public.admin_review_member_report(uuid,text,text) from public, anon;
grant execute on function public.admin_review_member_report(uuid,text,text) to authenticated;

-- The member report form writes through the authenticated client. RLS limits
-- reads to the reporter and inserts to reports created by that reporter.
revoke all on public.member_reports from anon;
revoke truncate, references, trigger on public.member_reports from authenticated;
grant select, insert on public.member_reports to authenticated;

commit;
