create or replace function public.join_amora_speed_date_queue()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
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
$function$;
