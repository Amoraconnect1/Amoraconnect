create or replace function public.finish_amora_speed_date(p_session_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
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
$function$;
revoke all on function public.finish_amora_speed_date(uuid) from public,anon;
grant execute on function public.finish_amora_speed_date(uuid) to authenticated;
