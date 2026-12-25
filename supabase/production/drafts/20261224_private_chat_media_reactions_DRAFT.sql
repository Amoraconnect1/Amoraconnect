-- AMORA GROUP 1 — PRIVATE CHAT MEDIA, REACTIONS AND READ RECEIPTS
-- DRAFT ONLY. This has not been applied to production.
-- Existing messages.body remains NOT NULL; media messages store a safe label there.

begin;

alter table public.messages
  add column if not exists message_type text not null default 'text',
  add column if not exists media_path text,
  add column if not exists media_mime_type text,
  add column if not exists duration_seconds integer,
  add column if not exists read_at timestamptz;

do $amora$
begin
  if not exists (select 1 from pg_constraint where conrelid='public.messages'::regclass and conname='messages_message_type_allowed') then
    alter table public.messages add constraint messages_message_type_allowed
      check (message_type in ('text','image','video','voice','sticker'));
  end if;
  if not exists (select 1 from pg_constraint where conrelid='public.messages'::regclass and conname='messages_media_contract') then
    alter table public.messages add constraint messages_media_contract
      check (
        (message_type in ('image','video','voice') and media_path is not null and media_mime_type is not null)
        or (message_type in ('text','sticker') and media_path is null and media_mime_type is null)
      );
  end if;
  if not exists (select 1 from pg_constraint where conrelid='public.messages'::regclass and conname='messages_duration_contract') then
    alter table public.messages add constraint messages_duration_contract
      check (
        (message_type='voice' and duration_seconds between 1 and 120)
        or (message_type<>'voice' and duration_seconds is null)
      );
  end if;
end
$amora$;

create index if not exists messages_conversation_created_idx
  on public.messages(conversation_id, created_at);

create table if not exists public.message_reactions (
  id uuid primary key default gen_random_uuid(),
  message_id uuid not null references public.messages(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  emoji text not null check (emoji in ('❤️','😂','👍','😍')),
  created_at timestamptz not null default now(),
  constraint message_reactions_one_per_emoji unique(message_id,user_id,emoji)
);
create index if not exists message_reactions_message_idx
  on public.message_reactions(message_id, created_at);
alter table public.message_reactions enable row level security;
revoke all on public.message_reactions from anon, authenticated;
grant select, insert, delete on public.message_reactions to authenticated;

drop policy if exists "Matched members can view message reactions" on public.message_reactions;
create policy "Matched members can view message reactions"
on public.message_reactions for select to authenticated
using (
  exists (
    select 1
    from public.messages msg
    join public.conversations c on c.id=msg.conversation_id
    join public.matches m on m.id=c.match_id
    where msg.id=message_id
      and ((select auth.uid())=m.user_a or (select auth.uid())=m.user_b)
      and not public.are_users_blocked(m.user_a,m.user_b)
  )
);
drop policy if exists "Matched members can add their own message reactions" on public.message_reactions;
create policy "Matched members can add their own message reactions"
on public.message_reactions for insert to authenticated
with check (
  user_id=(select auth.uid())
  and exists (
    select 1
    from public.messages msg
    join public.conversations c on c.id=msg.conversation_id
    join public.matches m on m.id=c.match_id
    where msg.id=message_id
      and ((select auth.uid())=m.user_a or (select auth.uid())=m.user_b)
      and not public.are_users_blocked(m.user_a,m.user_b)
  )
);
drop policy if exists "Members can remove their own message reactions" on public.message_reactions;
create policy "Members can remove their own message reactions"
on public.message_reactions for delete to authenticated
using (user_id=(select auth.uid()));

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values (
  'chat-media','chat-media',false,20971520,
  array['image/jpeg','image/png','image/webp','image/gif','video/mp4','video/webm','video/quicktime','audio/webm','audio/mp4']
)
on conflict (id) do nothing;

do $bucket$
begin
  if not exists (
    select 1 from storage.buckets
    where id='chat-media' and public=false and file_size_limit=20971520
      and allowed_mime_types @> array['image/jpeg','video/mp4','audio/webm']
  ) then
    raise exception 'Existing chat-media bucket configuration does not match the private chat media contract';
  end if;
end
$bucket$;

drop policy if exists "Amora chat media conversation members can read" on storage.objects;
create policy "Amora chat media conversation members can read"
on storage.objects for select to authenticated
using (
  bucket_id='chat-media'
  and exists (
    select 1
    from public.conversations c
    join public.matches m on m.id=c.match_id
    where c.id::text=(storage.foldername(name))[1]
      and ((select auth.uid())=m.user_a or (select auth.uid())=m.user_b)
      and not public.are_users_blocked(m.user_a,m.user_b)
  )
);
drop policy if exists "Amora chat media members upload own folder" on storage.objects;
create policy "Amora chat media members upload own folder"
on storage.objects for insert to authenticated
with check (
  bucket_id='chat-media'
  and (storage.foldername(name))[2]=(select auth.uid())::text
  and exists (
    select 1
    from public.conversations c
    join public.matches m on m.id=c.match_id
    where c.id::text=(storage.foldername(name))[1]
      and ((select auth.uid())=m.user_a or (select auth.uid())=m.user_b)
      and not public.are_users_blocked(m.user_a,m.user_b)
  )
);
drop policy if exists "Amora chat media members delete own folder" on storage.objects;
create policy "Amora chat media members delete own folder"
on storage.objects for delete to authenticated
using (
  bucket_id='chat-media'
  and (storage.foldername(name))[2]=(select auth.uid())::text
  and exists (
    select 1
    from public.conversations c
    join public.matches m on m.id=c.match_id
    where c.id::text=(storage.foldername(name))[1]
      and ((select auth.uid())=m.user_a or (select auth.uid())=m.user_b)
      and not public.are_users_blocked(m.user_a,m.user_b)
  )
);

create or replace function public.mark_amora_conversation_read(p_conversation_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $amora$
declare
  v_user_id uuid := auth.uid();
  v_user_a uuid;
  v_user_b uuid;
begin
  if v_user_id is null then
    raise exception 'Authentication required' using errcode='42501';
  end if;

  select m.user_a,m.user_b into v_user_a,v_user_b
  from public.conversations c
  join public.matches m on m.id=c.match_id
  where c.id=p_conversation_id
    and (v_user_id=m.user_a or v_user_id=m.user_b);

  if not found or public.are_users_blocked(v_user_a,v_user_b) then
    raise exception 'Conversation is unavailable' using errcode='42501';
  end if;

  update public.messages msg
  set read_at=now()
  where msg.conversation_id=p_conversation_id
    and msg.sender_id<>v_user_id
    and msg.read_at is null;
end;
$amora$;

revoke all on function public.mark_amora_conversation_read(uuid) from public, anon;
grant execute on function public.mark_amora_conversation_read(uuid) to authenticated;

commit;
