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

  update public.amora_speed_date_sessions
  set status='awaiting_decision', decision_expires_at=now()+interval '2 minutes'
  where status='active' and ends_at <= now()
    and (participant_a = v_user or participant_b = v_user);

  update public.amora_speed_date_sessions
  set status='expired'
  where status='awaiting_decision' and decision_expires_at <= now()
    and (participant_a = v_user or participant_b = v_user);

  select * into v_session
  from public.amora_speed_date_sessions s
  where s.participant_a = v_user or s.participant_b = v_user
  order by s.created_at desc limit 1;
  v_has_session := found;

  if v_has_session and v_session.status in ('active','awaiting_decision') then
    v_partner := case when v_session.participant_a = v_user then v_session.participant_b else v_session.participant_a end;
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

  if exists (select 1 from public.amora_speed_date_queue q where q.user_id=v_user and q.expires_at>now()) then
    return jsonb_build_object('state','waiting');
  end if;
  delete from public.amora_speed_date_queue where user_id=v_user;

  if v_has_session then
    return jsonb_build_object('state',v_session.status,'session_id',v_session.id,'match_id',v_session.match_id);
  end if;
  return jsonb_build_object('state','idle');
end;
$function$;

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
  if v_session.status not in ('active','awaiting_decision') or now()<v_session.ends_at then
    raise exception 'You can choose Like or Pass after the speed date ends.';
  end if;
  if exists (
    select 1 from public.user_blocks b
    where (b.blocker_id=v_session.participant_a and b.blocked_user_id=v_session.participant_b)
       or (b.blocker_id=v_session.participant_b and b.blocked_user_id=v_session.participant_a)
  ) then
    update public.amora_speed_date_sessions set status='cancelled' where id=p_session_id;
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
