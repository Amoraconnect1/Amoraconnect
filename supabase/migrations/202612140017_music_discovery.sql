-- Amora music sharing and discovery.
-- Apply to a separate development database first; not applied to production.
begin;
create table if not exists public.amora_music_shares(
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 title text not null check(char_length(trim(title)) between 1 and 100),
 artist text not null check(char_length(trim(artist)) between 1 and 100),
 music_url text check(music_url is null or (char_length(music_url)<=500 and music_url like 'https://%')),
 note text check(note is null or char_length(note)<=240),
 created_at timestamptz not null default now()
);
create index if not exists amora_music_shares_recent_idx on public.amora_music_shares(created_at desc);
alter table public.amora_music_shares enable row level security;
revoke all on public.amora_music_shares from anon,authenticated;
grant select on public.amora_music_shares to authenticated;
drop policy if exists "Members view music shares" on public.amora_music_shares;
create policy "Members view music shares" on public.amora_music_shares for select to authenticated
using(exists(select 1 from public.profiles p where p.id=user_id and p.is_discoverable=true and p.visibility in ('public','members')));
create or replace function public.create_amora_music_share(p_title text,p_artist text,p_music_url text default null,p_note text default null)
returns uuid language plpgsql security definer set search_path='' as $$
declare v_id uuid;
begin
 if (select auth.uid()) is null then raise exception 'Sign in to share music.'; end if;
 if char_length(trim(coalesce(p_title,''))) not between 1 and 100 then raise exception 'Song title must be 1–100 characters.'; end if;
 if char_length(trim(coalesce(p_artist,''))) not between 1 and 100 then raise exception 'Artist name must be 1–100 characters.'; end if;
 if p_music_url is not null and (char_length(p_music_url)>500 or p_music_url !~ '^https://') then raise exception 'Use a valid HTTPS music link.'; end if;
 if p_note is not null and char_length(p_note)>240 then raise exception 'Your note is too long.'; end if;
 insert into public.amora_music_shares(user_id,title,artist,music_url,note)
 values((select auth.uid()),trim(p_title),trim(p_artist),nullif(trim(p_music_url),''),nullif(trim(p_note),'')) returning id into v_id;
 return v_id;
end;$$;
create or replace function public.delete_amora_music_share(p_share_id uuid)
returns void language plpgsql security definer set search_path='' as $$
begin
 delete from public.amora_music_shares where id=p_share_id and user_id=(select auth.uid());
 if not found then raise exception 'Song share not found.'; end if;
end;$$;
revoke all on function public.create_amora_music_share(text,text,text,text) from public,anon;
revoke all on function public.delete_amora_music_share(uuid) from public,anon;
grant execute on function public.create_amora_music_share(text,text,text,text) to authenticated;
grant execute on function public.delete_amora_music_share(uuid) to authenticated;
commit;
