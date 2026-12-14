-- Advanced private messaging for AmoraConnect.
-- Stage this migration on the pre-launch branch; do not apply to production.
begin;

alter table public.messages
  add column if not exists message_type text not null default 'text',
  add column if not exists media_path text,
  add column if not exists media_mime_type text,
  add column if not exists duration_seconds integer;

alter table public.messages
  drop constraint if exists messages_message_type_check;
alter table public.messages
  add constraint messages_message_type_check
  check (message_type in ('text','image','video','voice'));

alter table public.messages
  drop constraint if exists messages_media_path_type_check;
alter table public.messages
  add constraint messages_media_path_type_check
  check (
    (message_type = 'text' and media_path is null and duration_seconds is null)
    or
    (message_type in ('image','video','voice') and media_path is not null
      and (duration_seconds is null or duration_seconds between 1 and 120))
  );

create index if not exists messages_conversation_created_idx
  on public.messages(conversation_id, created_at);

create table if not exists public.message_reactions (
  id uuid primary key default gen_random_uuid(),
  message_id uuid not null references public.messages(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  emoji text not null check (emoji in ('❤️','😂','👍','😍')),
  created_at timestamptz not null default now(),
  constraint message_reactions_once unique(message_id,user_id,emoji)
);
alter table public.message_reactions enable row level security;
revoke all on public.message_reactions from anon;
grant select, insert, delete on public.message_reactions to authenticated;

drop policy if exists "Matched members can view message reactions" on public.message_reactions;
create policy "Matched members can view message reactions"
on public.message_reactions for select to authenticated
using (exists (
  select 1 from public.messages msg
  join public.conversations c on c.id = msg.conversation_id
  join public.matches m on m.id = c.match_id
  where msg.id = message_reactions.message_id
    and ((select auth.uid()) = m.user_a or (select auth.uid()) = m.user_b)
    and not public.are_users_blocked(m.user_a,m.user_b)
));

drop policy if exists "Matched members can add their own reactions" on public.message_reactions;
create policy "Matched members can add their own reactions"
on public.message_reactions for insert to authenticated
with check (
  user_id = (select auth.uid()) and exists (
    select 1 from public.messages msg
    join public.conversations c on c.id = msg.conversation_id
    join public.matches m on m.id = c.match_id
    where msg.id = message_reactions.message_id
      and ((select auth.uid()) = m.user_a or (select auth.uid()) = m.user_b)
      and not public.are_users_blocked(m.user_a,m.user_b)
  )
);

drop policy if exists "Members can remove their own reactions" on public.message_reactions;
create policy "Members can remove their own reactions"
on public.message_reactions for delete to authenticated
using (user_id = (select auth.uid()));

insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values (
  'chat-media','chat-media',false,20971520,
  array['image/jpeg','image/png','image/webp','image/gif','video/mp4','video/webm','video/quicktime','audio/webm','audio/mp4','audio/m4a','audio/ogg']
)
on conflict (id) do nothing;

drop policy if exists "Matched members can upload chat media" on storage.objects;
create policy "Matched members can upload chat media"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'chat-media'
  and (storage.foldername(name))[2] = (select auth.uid())::text
  and exists (
    select 1 from public.conversations c
    join public.matches m on m.id = c.match_id
    where c.id::text = (storage.foldername(name))[1]
      and ((select auth.uid()) = m.user_a or (select auth.uid()) = m.user_b)
      and not public.are_users_blocked(m.user_a,m.user_b)
  )
);

drop policy if exists "Matched members can view chat media" on storage.objects;
create policy "Matched members can view chat media"
on storage.objects for select to authenticated
using (
  bucket_id = 'chat-media'
  and exists (
    select 1 from public.conversations c
    join public.matches m on m.id = c.match_id
    where c.id::text = (storage.foldername(name))[1]
      and (storage.foldername(name))[2] in (m.user_a::text,m.user_b::text)
      and ((select auth.uid()) = m.user_a or (select auth.uid()) = m.user_b)
      and not public.are_users_blocked(m.user_a,m.user_b)
  )
);

drop policy if exists "Members can delete their own chat uploads" on storage.objects;
create policy "Members can delete their own chat uploads"
on storage.objects for delete to authenticated
using (
  bucket_id = 'chat-media'
  and (storage.foldername(name))[2] = (select auth.uid())::text
  and exists (
    select 1 from public.conversations c
    join public.matches m on m.id = c.match_id
    where c.id::text = (storage.foldername(name))[1]
      and ((select auth.uid()) = m.user_a or (select auth.uid()) = m.user_b)
      and not public.are_users_blocked(m.user_a,m.user_b)
  )
);

commit;
