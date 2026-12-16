-- AmoraConnect: phone verification display uses Supabase Auth phone_confirmed_at;
-- suspicious-account signals are generated from member reports for human review.
-- Apply only to a separate development database during pre-launch.
begin;

create table if not exists public.amora_risk_flags (
  id uuid primary key default gen_random_uuid(),
  member_id uuid not null references auth.users(id) on delete cascade,
  signal_code text not null check (signal_code in ('underage_report','multiple_independent_reports')),
  severity text not null check (severity in ('medium','high')),
  report_count integer not null default 1 check (report_count > 0),
  signal_summary text not null,
  status text not null default 'open' check (status in ('open','reviewed','action_required')),
  created_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewer_id uuid references auth.users(id) on delete set null,
  review_note text
);

create unique index if not exists amora_one_open_risk_signal_per_member
on public.amora_risk_flags(member_id, signal_code) where status = 'open';
create index if not exists amora_risk_flags_open_recent
on public.amora_risk_flags(status, created_at desc);
alter table public.amora_risk_flags enable row level security;
revoke all on public.amora_risk_flags from anon, authenticated;

create or replace function public.capture_amora_report_risk_signal()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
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
$$;
revoke all on function public.capture_amora_report_risk_signal() from public, anon, authenticated;

drop trigger if exists amora_capture_report_risk_signal on public.member_reports;
create trigger amora_capture_report_risk_signal
after insert on public.member_reports
for each row execute function public.capture_amora_report_risk_signal();

create or replace function public.admin_list_risk_flags()
returns table(flag_id uuid, member_id uuid, username text, display_name text, signal_code text, signal_label text, severity text, report_count integer, signal_summary text, created_at timestamptz)
language plpgsql stable security definer set search_path = ''
as $$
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
$$;
revoke all on function public.admin_list_risk_flags() from public, anon;
grant execute on function public.admin_list_risk_flags() to authenticated;

create or replace function public.admin_review_risk_flag(p_flag_id uuid, p_decision text, p_review_note text default null)
returns void language plpgsql security definer set search_path = ''
as $$
begin
  if not public.is_amora_admin() then raise exception 'Administrator access required' using errcode = '42501'; end if;
  if p_decision not in ('reviewed','action_required') then raise exception 'Invalid review decision'; end if;
  if p_review_note is not null and length(p_review_note) > 500 then raise exception 'Review note is too long'; end if;
  update public.amora_risk_flags set status = p_decision, reviewed_at = now(), reviewer_id = (select auth.uid()), review_note = nullif(trim(p_review_note),'')
  where id = p_flag_id and status = 'open';
  if not found then raise exception 'Open risk signal not found'; end if;
end;
$$;
revoke all on function public.admin_review_risk_flag(uuid,text,text) from public, anon;
grant execute on function public.admin_review_risk_flag(uuid,text,text) to authenticated;

commit;
