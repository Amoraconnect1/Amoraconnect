-- AmoraConnect Stories: each Moment expires 24 hours after creation.
-- Apply only to a separate development database before any production rollout.
begin;

alter table public.moments
  add column if not exists expires_at timestamptz;

update public.moments
set expires_at = created_at + interval '24 hours'
where expires_at is null;

alter table public.moments
  alter column expires_at set default (now() + interval '24 hours'),
  alter column expires_at set not null;

alter table public.moments
  drop constraint if exists moments_expiry_after_creation;
alter table public.moments
  add constraint moments_expiry_after_creation
  check (expires_at > created_at and expires_at <= created_at + interval '24 hours 1 minute');

drop policy if exists "Members can view approved moments or their own" on public.moments;
create policy "Members can view active approved moments or own active moments"
on public.moments for select to authenticated
using (
  expires_at > now()
  and (user_id = (select auth.uid()) or moderation_status = 'approved')
);

drop policy if exists "Members can view likes on visible moments" on public.moment_likes;
create policy "Members can view likes on active moments"
on public.moment_likes for select to authenticated
using (exists (
  select 1 from public.moments m
  where m.id = moment_likes.moment_id and m.expires_at > now()
));

drop policy if exists "Members can view approved comments or their own" on public.moment_comments;
create policy "Members can view comments on active approved moments or own pending"
on public.moment_comments for select to authenticated
using (
  (user_id = (select auth.uid()) and moderation_status = 'pending'
    and exists (select 1 from public.moments m where m.id = moment_comments.moment_id and m.moderation_status = 'approved' and m.expires_at > now()))
  or
  (moderation_status = 'approved' and exists (
    select 1 from public.moments m
    where m.id = moment_comments.moment_id
      and m.moderation_status = 'approved'
      and m.expires_at > now()
  ))
);

commit;
