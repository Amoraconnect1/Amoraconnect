-- AmoraConnect production-specific safety moderation and blocking.
-- DRAFT ONLY. Dependencies:
--   1) shared profile foundation adds member_reports.reviewed_by/review_note;
--   2) identity foundation provisions public.is_amora_admin();
--   3) core production member_reports/user_blocks/matches/profile_likes tables exist.
-- Do not execute before tests and owner approval.

begin;

do $preflight$
begin
  if to_regclass('public.member_reports') is null
     or to_regclass('public.user_blocks') is null
     or to_regclass('public.matches') is null
     or to_regclass('public.profile_likes') is null
     or to_regclass('public.profile_super_likes') is null
     or to_regclass('public.moments') is null
     or to_regclass('public.moment_likes') is null
     or to_regclass('public.amora_speed_date_sessions') is null then
    raise exception 'Safety/blocking migration preflight failed: a required table is missing';
  end if;
  if to_regprocedure('public.is_amora_admin()') is null then
    raise exception 'Safety/blocking migration preflight failed: trusted admin helper is missing';
  end if;
  if not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='member_reports' and column_name='reviewed_by'
  ) or not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='member_reports' and column_name='review_note'
  ) then
    raise exception 'Safety/blocking migration preflight failed: report review columns are missing';
  end if;
end
$preflight$;

-- Member report admin queue. Reporter-facing RLS stays private; admins read through RPC.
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
language plpgsql stable security definer set search_path=''
as $$
begin
  if not public.is_amora_admin() then
    raise exception 'Administrator access required' using errcode='42501';
  end if;
  return query
  select r.id,r.reported_user_id,reported.username,reported.display_name,
         reporter.username,reporter.display_name,r.reason,r.details,r.status,r.created_at
  from public.member_reports r
  left join public.profiles reported on reported.id=r.reported_user_id
  left join public.profiles reporter on reporter.id=r.reporter_id
  where r.status in ('pending','reviewing')
  order by r.created_at asc;
end;
$$;
revoke all on function public.admin_list_member_reports() from public,anon,service_role;
grant execute on function public.admin_list_member_reports() to authenticated;

create or replace function public.admin_review_member_report(
  p_report_id uuid,p_status text,p_review_note text default null
)
returns void language plpgsql security definer set search_path=''
as $$
begin
  if not public.is_amora_admin() then
    raise exception 'Administrator access required' using errcode='42501';
  end if;
  if p_status is null or p_status not in ('reviewing','resolved','dismissed') then
    raise exception 'Invalid report decision';
  end if;
  if p_review_note is not null and char_length(p_review_note)>500 then
    raise exception 'Review note is too long';
  end if;
  update public.member_reports
  set status=p_status,
      reviewed_at=case when p_status in ('resolved','dismissed') then now() else reviewed_at end,
      reviewed_by=(select auth.uid()),
      review_note=nullif(trim(p_review_note),'')
  where id=p_report_id and status in ('pending','reviewing');
  if not found then raise exception 'Pending report not found'; end if;
end;
$$;
revoke all on function public.admin_review_member_report(uuid,text,text) from public,anon,service_role;
grant execute on function public.admin_review_member_report(uuid,text,text) to authenticated;

-- Restrict report-table grants to the intended member workflow.
revoke all on public.member_reports from anon, authenticated;
grant select,insert on public.member_reports to authenticated;

-- Remove dangerous residual grants on the block table while retaining member block controls.
revoke all on public.user_blocks from anon, authenticated;
grant select,insert,delete on public.user_blocks to authenticated;

-- Blocking must remove mutual likes and the existing match in the same transaction.
create or replace function public.remove_match_after_block()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
  delete from public.profile_likes l
  where (l.from_user_id=new.blocker_id and l.to_user_id=new.blocked_user_id)
     or (l.from_user_id=new.blocked_user_id and l.to_user_id=new.blocker_id);
  delete from public.profile_super_likes s
  where (s.from_user_id=new.blocker_id and s.to_user_id=new.blocked_user_id)
     or (s.from_user_id=new.blocked_user_id and s.to_user_id=new.blocker_id);
  delete from public.moment_likes ml
  using public.moments m
  where ml.moment_id=m.id
    and (
      (ml.user_id=new.blocker_id and m.user_id=new.blocked_user_id)
      or (ml.user_id=new.blocked_user_id and m.user_id=new.blocker_id)
    );
  update public.amora_speed_date_sessions s
  set status='cancelled',
      ends_at=least(s.ends_at,now()),
      decision_expires_at=now()
  where ((s.participant_a=new.blocker_id and s.participant_b=new.blocked_user_id)
      or (s.participant_a=new.blocked_user_id and s.participant_b=new.blocker_id))
    and s.status in ('active','awaiting_decision');
  delete from public.matches m
  where (m.user_a=new.blocker_id and m.user_b=new.blocked_user_id)
     or (m.user_a=new.blocked_user_id and m.user_b=new.blocker_id);
  return new;
end;
$$;
drop trigger if exists user_blocks_remove_existing_match on public.user_blocks;
create trigger user_blocks_remove_existing_match
after insert on public.user_blocks
for each row execute function public.remove_match_after_block();
revoke all on function public.remove_match_after_block() from public, anon, authenticated, service_role;

create or replace function public.unmatch_amora_member(p_match_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  removed_match_id uuid;
  current_user_id uuid := (select auth.uid());
begin
  if current_user_id is null then
    raise exception 'Authentication required';
  end if;

  -- Keep the ownership predicate inside the DELETE statement to avoid a
  -- read/delete race if a match is removed concurrently.
  delete from public.profile_likes l
  where (l.from_user_id = current_user_id and l.to_user_id in (
    select case when m.user_a = current_user_id then m.user_b else m.user_a end
    from public.matches m where m.id = p_match_id and current_user_id in (m.user_a, m.user_b)
  )) or (l.to_user_id = current_user_id and l.from_user_id in (
    select case when m.user_a = current_user_id then m.user_b else m.user_a end
    from public.matches m where m.id = p_match_id and current_user_id in (m.user_a, m.user_b)
  ));

  delete from public.profile_super_likes s
  where (s.from_user_id = current_user_id and s.to_user_id in (
    select case when m.user_a = current_user_id then m.user_b else m.user_a end
    from public.matches m where m.id = p_match_id and current_user_id in (m.user_a, m.user_b)
  )) or (s.to_user_id = current_user_id and s.from_user_id in (
    select case when m.user_a = current_user_id then m.user_b else m.user_a end
    from public.matches m where m.id = p_match_id and current_user_id in (m.user_a, m.user_b)
  ));

  delete from public.matches m
  where m.id = p_match_id
    and (m.user_a = current_user_id or m.user_b = current_user_id)
  returning m.id into removed_match_id;

  return removed_match_id is not null;
end;
$$;
revoke all on function public.unmatch_amora_member(uuid) from public, anon, service_role;
grant execute on function public.unmatch_amora_member(uuid) to authenticated;

commit;

-- Review/approval checklist:
-- * Run authenticated member report INSERT/SELECT with RLS and table grants.
-- * Confirm a non-reporter cannot read the report; anon cannot access.
-- * Confirm admin RPC rejects non-admin even though EXECUTE is granted to authenticated.
-- * Confirm admin can list and update only pending/reviewing reports; review note <=500.
-- * Confirm block insert removes both directional profile_likes/profile_super_likes and cross-party moment_likes, cancels active Speed Dating sessions, and removes the match atomically.
-- * Confirm repeated block insert and self-block are rejected by existing constraints.
-- * Confirm unmatch rejects a match ID not belonging to the caller and removes both directional like tables.
-- * Confirm either-direction blocks hide profiles, Moments, comments, likes, chat messages/media and Realtime topics.
-- * Review retention: member_reports currently cascades when reporter or reported auth user is deleted.
--   Decide whether moderation evidence should be retained/anonymized before changing FK behavior.
-- * Verify function ACLs, SECURITY DEFINER ownership and empty search_path after installation.
-- No member report/block records are copied or deleted by this draft.
