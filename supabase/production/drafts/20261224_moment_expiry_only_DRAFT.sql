-- AMORA GROUP 1 — PRODUCTION MOMENT EXPIRY SLICE
-- DRAFT ONLY. DO NOT EXECUTE AGAINST PRODUCTION.
-- Production baseline checked 2026-12-24:
--   moments(id,user_id,media_path,media_type,caption,moderation_status,created_at)
--   moment_likes(moment_id,user_id,created_at)
--   moment_comments(id,moment_id,user_id,content,moderation_status,created_at)
--   private Storage bucket moments
-- This migration deliberately does not touch profile verification/incognito,
-- message media/read receipts, reports, admin helpers, or unrelated features.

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
  check (
    expires_at > created_at
    and expires_at <= created_at + interval '24 hours 1 minute'
  );

create index if not exists moments_active_expiry_idx
  on public.moments(expires_at)
  where expires_at > now();

drop policy if exists "Members can view approved moments or their own" on public.moments;
drop policy if exists "Members can view active approved moments or own active moments" on public.moments;
create policy "Members can view active approved moments or own active moments"
on public.moments for select to authenticated
using (
  expires_at > now()
  and (user_id = (select auth.uid()) or moderation_status = 'approved')
);

drop policy if exists "Members can view likes on visible moments" on public.moment_likes;
drop policy if exists "Members can view likes on active moments" on public.moment_likes;
create policy "Members can view likes on active moments"
on public.moment_likes for select to authenticated
using (exists (
  select 1 from public.moments m
  where m.id = moment_likes.moment_id
    and m.expires_at > now()
));

drop policy if exists "Members can like approved moments once" on public.moment_likes;
drop policy if exists "Members can like active approved moments once" on public.moment_likes;
create policy "Members can like active approved moments once"
on public.moment_likes for insert to authenticated
with check (
  user_id = (select auth.uid())
  and exists (
    select 1 from public.moments m
    where m.id = moment_likes.moment_id
      and m.moderation_status = 'approved'
      and m.expires_at > now()
  )
);

drop policy if exists "Members can view approved comments or their own" on public.moment_comments;
drop policy if exists "Members can view comments on active approved moments or own pending" on public.moment_comments;
create policy "Members can view comments on active approved moments or own pending"
on public.moment_comments for select to authenticated
using (
  (
    user_id = (select auth.uid())
    and moderation_status = 'pending'
    and exists (
      select 1 from public.moments m
      where m.id = moment_comments.moment_id
        and m.moderation_status = 'approved'
        and m.expires_at > now()
    )
  )
  or
  (
    moderation_status = 'approved'
    and exists (
      select 1 from public.moments m
      where m.id = moment_comments.moment_id
        and m.moderation_status = 'approved'
        and m.expires_at > now()
    )
  )
);

drop policy if exists "Members can submit pending comments on approved moments" on public.moment_comments;
drop policy if exists "Members can submit pending comments on active approved moments" on public.moment_comments;
create policy "Members can submit pending comments on active approved moments"
on public.moment_comments for insert to authenticated
with check (
  user_id = (select auth.uid())
  and moderation_status = 'pending'
  and exists (
    select 1 from public.moments m
    where m.id = moment_comments.moment_id
      and m.moderation_status = 'approved'
      and m.expires_at > now()
  )
);

drop policy if exists "Members can view approved or own moments media" on storage.objects;
drop policy if exists "Members can view active approved or own moments media" on storage.objects;
create policy "Members can view active approved or own moments media"
on storage.objects for select to authenticated
using (
  bucket_id = 'moments'
  and exists (
    select 1 from public.moments m
    where m.media_path = objects.name
      and m.expires_at > now()
      and (m.moderation_status = 'approved' or m.user_id = (select auth.uid()))
  )
);

commit;

-- Expiry is a visibility boundary; rows are retained, not automatically deleted.
-- Owner delete and own-upload policies are intentionally unchanged.
