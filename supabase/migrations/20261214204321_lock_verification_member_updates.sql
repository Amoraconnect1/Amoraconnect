-- AmoraConnect: close member-side verification status mutation loopholes.
-- Apply only to a separate development database during pre-launch.
begin;

-- Members may submit and read their own request, but cannot update review fields.
revoke update on table public.verification_requests from anon, authenticated;

-- A rejected request can be removed by its owner so they can submit a fresh request.
grant delete on table public.verification_requests to authenticated;
drop policy if exists "Members can delete their rejected verification request" on public.verification_requests;
create policy "Members can delete their rejected verification request"
on public.verification_requests for delete to authenticated
using (auth.uid() = user_id and status = 'rejected');

-- The privileged review RPC remains the only path for approve/reject decisions.
-- The profiles trigger continues to prevent members changing profiles.is_verified.
commit;
