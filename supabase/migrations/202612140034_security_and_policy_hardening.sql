-- AmoraConnect security and RLS performance hardening.
-- Apply only after the feature migrations; staged for pre-launch validation.
begin;

-- Trigger-only SECURITY DEFINER functions must not be exposed as RPC endpoints.
revoke all on function public.protect_profile_verified_flag() from public, anon, authenticated;
revoke all on function public.remove_match_after_block() from public, anon, authenticated;

drop policy if exists "Members create their own support requests" on public.amora_support_tickets;
create policy "Members create their own support requests"
  on public.amora_support_tickets for insert to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists "Members read their own support requests" on public.amora_support_tickets;
create policy "Members read their own support requests"
  on public.amora_support_tickets for select to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "Members manage own discovery location" on public.member_discovery_locations;
create policy "Members manage own discovery location"
  on public.member_discovery_locations for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "Members manage their own match profile" on public.member_match_profiles;
create policy "Members manage their own match profile"
  on public.member_match_profiles for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "Matched members can read conversation messages" on public.messages;
create policy "Matched members can read conversation messages"
  on public.messages for select to authenticated
  using (exists (
    select 1
    from public.conversations c
    join public.matches m on m.id = c.match_id
    where c.id = messages.conversation_id
      and ((select auth.uid()) = m.user_a or (select auth.uid()) = m.user_b)
      and not public.are_users_blocked(m.user_a, m.user_b)
  ));

drop policy if exists "Matched members can send conversation messages" on public.messages;
create policy "Matched members can send conversation messages"
  on public.messages for insert to authenticated
  with check (
    sender_id = (select auth.uid())
    and exists (
      select 1
      from public.conversations c
      join public.matches m on m.id = c.match_id
      where c.id = messages.conversation_id
        and ((select auth.uid()) = m.user_a or (select auth.uid()) = m.user_b)
        and not public.are_users_blocked(m.user_a, m.user_b)
    )
  );

drop policy if exists "Members can undo their own passes" on public.profile_passes;
create policy "Members can undo their own passes"
  on public.profile_passes for delete to authenticated
  using ((select auth.uid()) = from_user_id);

drop policy if exists "Members can send super likes" on public.profile_super_likes;
create policy "Members can send super likes"
  on public.profile_super_likes for insert to authenticated
  with check (
    (select auth.uid()) = from_user_id
    and from_user_id <> to_user_id
    and exists (
      select 1 from public.profiles p
      where p.id = profile_super_likes.to_user_id
        and p.is_discoverable = true
        and p.visibility in ('public','members')
    )
  );

drop policy if exists "Members can view super likes involving them" on public.profile_super_likes;
create policy "Members can view super likes involving them"
  on public.profile_super_likes for select to authenticated
  using ((select auth.uid()) = from_user_id or (select auth.uid()) = to_user_id);

drop policy if exists "Members can delete their rejected verification request" on public.verification_requests;
create policy "Members can delete their rejected verification request"
  on public.verification_requests for delete to authenticated
  using ((select auth.uid()) = user_id and status = 'rejected');

drop policy if exists "Members can read their own verification request" on public.verification_requests;
create policy "Members can read their own verification request"
  on public.verification_requests for select to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "Members can resubmit rejected verification" on public.verification_requests;
create policy "Members can resubmit rejected verification"
  on public.verification_requests for update to authenticated
  using ((select auth.uid()) = user_id and status = 'rejected')
  with check (
    (select auth.uid()) = user_id
    and status = 'pending'
    and reviewer_id is null
    and reviewed_at is null
    and review_note is null
    and split_part(selfie_path, '/', 1) = ((select auth.uid())::text)
  );

drop policy if exists "Members can submit their own verification request" on public.verification_requests;
create policy "Members can submit their own verification request"
  on public.verification_requests for insert to authenticated
  with check (
    (select auth.uid()) = user_id
    and status = 'pending'
    and reviewer_id is null
    and reviewed_at is null
    and review_note is null
    and split_part(selfie_path, '/', 1) = ((select auth.uid())::text)
  );

commit;
