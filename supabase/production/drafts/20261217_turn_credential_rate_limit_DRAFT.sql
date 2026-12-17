-- AMORA GROUP 3 / GROUP 7 — TURN CREDENTIAL AUTHORIZATION + RATE LIMIT
-- DRAFT ONLY. DO NOT EXECUTE AGAINST PRODUCTION OR DEVELOPMENT.
--
-- Depends on the conversation/match schema and the final Speed Date schema.
-- The function is callable only by service_role; the Edge Function must derive
-- p_user_id from a verified Supabase bearer token and never accept a caller ID
-- from the request body.
--
-- The table records only issuance metadata. It stores no IP address, device
-- fingerprint, provider secret, or TURN credential.
--
-- Candidate limit: 6 issuances per member per 10 minutes. Validate against
-- legitimate call setup/reconnect behavior and provider terms before rollout.

begin;

create table if not exists public.amora_turn_credential_issuance (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  context_type text not null check (context_type in ('conversation','speed_date')),
  context_id uuid not null,
  issued_at timestamptz not null default now()
);

create index if not exists amora_turn_credential_issuance_user_time_idx
  on public.amora_turn_credential_issuance(user_id, issued_at desc);

alter table public.amora_turn_credential_issuance enable row level security;
revoke all on public.amora_turn_credential_issuance from public, anon, authenticated;
grant all on public.amora_turn_credential_issuance to service_role;

create or replace function public.reserve_amora_turn_credentials(
  p_user_id uuid,
  p_context_type text,
  p_context_id uuid,
  p_partner_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_count integer;
begin
  if p_user_id is null or p_partner_id is null
     or p_context_id is null or p_user_id = p_partner_id then
    raise exception 'Invalid call context' using errcode = '22023';
  end if;

  -- The service-role caller supplies the already-verified Auth user ID. During
  -- maintenance, only an explicitly registered Amora admin may continue.
  if public.is_amora_feature_enabled('maintenance_mode')
     and not exists (
       select 1 from public.amora_admins a where a.user_id = p_user_id
     ) then
    raise exception 'Amora is temporarily under maintenance' using errcode = '55000';
  end if;

  -- Serialize issuance checks for one member so parallel requests cannot
  -- race past the rolling-window threshold.
  perform pg_advisory_xact_lock(hashtextextended(p_user_id::text, 0));

  if p_context_type = 'conversation' then
    if not exists (
      select 1
      from public.conversations c
      join public.matches m on m.id = c.match_id
      where c.id = p_context_id
        and (
          (m.user_a = p_user_id and m.user_b = p_partner_id)
          or (m.user_b = p_user_id and m.user_a = p_partner_id)
        )
        and not exists (
          select 1
          from public.user_blocks b
          where (b.blocker_id = p_user_id and b.blocked_user_id = p_partner_id)
             or (b.blocker_id = p_partner_id and b.blocked_user_id = p_user_id)
        )
    ) then
      raise exception 'Call participants are not authorized for this conversation'
        using errcode = '42501';
    end if;
  elsif p_context_type = 'speed_date' then
    if not exists (
      select 1
      from public.amora_speed_date_sessions s
      where s.id = p_context_id
        and s.status = 'active'
        and s.starts_at <= now()
        and s.ends_at > now()
        and (
          (s.participant_a = p_user_id and s.participant_b = p_partner_id)
          or (s.participant_b = p_user_id and s.participant_a = p_partner_id)
        )
        and not exists (
          select 1
          from public.user_blocks b
          where (b.blocker_id = p_user_id and b.blocked_user_id = p_partner_id)
             or (b.blocker_id = p_partner_id and b.blocked_user_id = p_user_id)
        )
    ) then
      raise exception 'Call participants are not authorized for this Speed Date session'
        using errcode = '42501';
    end if;
  else
    raise exception 'Unsupported call context' using errcode = '22023';
  end if;

  select count(*)::integer
    into v_count
  from public.amora_turn_credential_issuance i
  where i.user_id = p_user_id
    and i.issued_at > now() - interval '10 minutes';

  if v_count >= 6 then
    raise exception 'Too many call credential requests; try again shortly'
      using errcode = 'P0001';
  end if;

  insert into public.amora_turn_credential_issuance(
    user_id, context_type, context_id, issued_at
  ) values (
    p_user_id, p_context_type, p_context_id, now()
  );

  -- Bounded cleanup for this member; old rows do not accumulate indefinitely.
  delete from public.amora_turn_credential_issuance
  where user_id = p_user_id
    and issued_at < now() - interval '1 day';

  return true;
end;
$function$;

revoke all on function public.reserve_amora_turn_credentials(uuid,text,uuid,uuid)
  from public, anon, authenticated;
grant execute on function public.reserve_amora_turn_credentials(uuid,text,uuid,uuid)
  to service_role;

commit;

-- EDGE FUNCTION CONTRACT:
-- 1. Verify bearer JWT with auth.getUser().
-- 2. Validate contextType/contextId/partnerId request shape.
-- 3. Call reserve_amora_turn_credentials using the service-role client and the
--    authenticated user's ID returned by getUser(), never a client-supplied ID.
-- 4. Map authorization errors to 403, invalid context to 400, rate limit to 429.
-- 5. Only after reservation succeeds call Cloudflare for short-lived ICE servers.
-- 6. Never return TURN API key material or provider error bodies.
--
-- REQUIRED ISOLATED TESTS:
-- - Nonparticipant conversation and mismatched partner are rejected.
-- - Blocked pair is rejected in both directions.
-- - Valid conversation pair succeeds.
-- - Speed Date must be active, in time window, and exact participants.
-- - Expired/cancelled/matched/awaiting_decision sessions are rejected.
-- - Six calls in ten minutes succeed; seventh is rate-limited.
-- - Parallel issuance requests cannot exceed the threshold.
-- - Deleted account cannot request credentials; its issuance rows cascade.
-- - Anon/authenticated cannot execute the reservation RPC or read the table.
