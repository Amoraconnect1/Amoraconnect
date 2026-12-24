-- Production-specific Amora Music Discovery foundation.
-- DRAFT ONLY. Requires live profile visibility, block, app and feature helpers.
-- Music links are HTTPS-only metadata; no audio is uploaded or streamed by this table.

do $preflight$
begin
  if to_regclass('public.profiles') is null
     or to_regclass('public.user_blocks') is null
     or to_regprocedure('public.are_users_blocked(uuid,uuid)') is null
     or to_regprocedure('public.is_amora_app_available()') is null
     or to_regprocedure('public.is_amora_feature_enabled(text)') is null then
    raise exception 'Music Discovery requires profiles, block helper, app gate and feature-flag helper';
  end if;
  if not exists (select 1 from information_schema.columns where table_schema='public' and table_name='profiles' and column_name='is_discoverable' and data_type='boolean')
     or not exists (select 1 from information_schema.columns where table_schema='public' and table_name='profiles' and column_name='visibility') then
    raise exception 'Music Discovery requires profile discoverability and visibility fields';
  end if;
  if to_regclass('public.amora_music_shares') is not null
     or to_regprocedure('public.create_amora_music_share(text,text,text,text)') is not null
     or to_regprocedure('public.delete_amora_music_share(uuid)') is not null then
    raise exception 'A Music Discovery object already exists; inspect and reconcile before applying this draft';
  end if;
end;
$preflight$;

begin;

create table public.amora_music_shares (
  id uuid primary key default pg_catalog.gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null check (char_length(trim(title)) between 1 and 100),
  artist text not null check (char_length(trim(artist)) between 1 and 100),
  music_url text check (
    music_url is null or (
      char_length(music_url)<=500
      and music_url ~* '^https://([a-z0-9-]+\\.)*(open\\.spotify\\.com|spotify\\.com|youtube\\.com|youtu\\.be|music\\.apple\\.com|soundcloud\\.com|deezer\\.com|tidal\\.com)(/|$)'
    )
  ),
  note text check (note is null or char_length(note)<=240),
  created_at timestamptz not null default now()
);

create index amora_music_shares_recent_idx on public.amora_music_shares(created_at desc);
create index amora_music_shares_user_idx on public.amora_music_shares(user_id,created_at desc);

alter table public.amora_music_shares enable row level security;
revoke all on public.amora_music_shares from public,anon,authenticated;
grant select on public.amora_music_shares to authenticated;

create policy "Members view discoverable unblocked music shares"
on public.amora_music_shares for select to authenticated
using (
  public.is_amora_app_available()
  and public.is_amora_feature_enabled('music_enabled')
  and exists (
    select 1 from public.profiles p
    where p.id=amora_music_shares.user_id
      and p.is_discoverable=true
      and p.visibility in ('public','members')
  )
  and not public.are_users_blocked((select auth.uid()),user_id)
);

create or replace function public.create_amora_music_share(
  p_title text,
  p_artist text,
  p_music_url text default null,
  p_note text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_user uuid := (select auth.uid());
  v_id uuid;
  v_url text := nullif(trim(p_music_url),'');
  v_note text := nullif(trim(p_note),'');
begin
  if v_user is null then
    raise exception 'Sign in to share music.' using errcode='42501';
  end if;
  if not public.is_amora_app_available()
     or not public.is_amora_feature_enabled('music_enabled') then
    raise exception 'Music Discovery is temporarily unavailable.' using errcode='55000';
  end if;
  if char_length(trim(coalesce(p_title,''))) not between 1 and 100 then
    raise exception 'Song title must be 1–100 characters.' using errcode='22023';
  end if;
  if char_length(trim(coalesce(p_artist,''))) not between 1 and 100 then
    raise exception 'Artist name must be 1–100 characters.' using errcode='22023';
  end if;
  if v_url is not null and (char_length(v_url)>500 or v_url !~* '^https://([a-z0-9-]+\\.)*(open\\.spotify\\.com|spotify\\.com|youtube\\.com|youtu\\.be|music\\.apple\\.com|soundcloud\\.com|deezer\\.com|tidal\\.com)(/|$)') then
    raise exception 'Use a valid HTTPS music link.' using errcode='22023';
  end if;
  if v_note is not null and char_length(v_note)>240 then
    raise exception 'Your note is too long.' using errcode='22023';
  end if;

  insert into public.amora_music_shares(user_id,title,artist,music_url,note)
  values(v_user,trim(p_title),trim(p_artist),v_url,v_note)
  returning id into v_id;
  return v_id;
end;
$fn$;

create or replace function public.delete_amora_music_share(p_share_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $fn$
declare v_user uuid := (select auth.uid());
begin
  if v_user is null then
    raise exception 'Sign in first.' using errcode='42501';
  end if;
  if not public.is_amora_app_available()
     or not public.is_amora_feature_enabled('music_enabled') then
    raise exception 'Music Discovery is temporarily unavailable.' using errcode='55000';
  end if;
  delete from public.amora_music_shares
  where id=p_share_id and user_id=v_user;
  if not found then
    raise exception 'Song share not found.' using errcode='P0002';
  end if;
end;
$fn$;

revoke all on function public.create_amora_music_share(text,text,text,text) from public,anon;
revoke all on function public.delete_amora_music_share(uuid) from public,anon;
grant execute on function public.create_amora_music_share(text,text,text,text) to authenticated;
grant execute on function public.delete_amora_music_share(uuid) to authenticated;

comment on table public.amora_music_shares is
  'Music link metadata shared by members; reads respect profile discoverability, visibility, blocks and feature availability.';

commit;
