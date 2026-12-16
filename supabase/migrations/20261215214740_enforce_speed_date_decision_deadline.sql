create or replace function public.respond_amora_speed_date(p_session_id uuid,p_like boolean)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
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
$function$;
