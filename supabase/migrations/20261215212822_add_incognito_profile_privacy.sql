alter table public.profiles
  add column if not exists incognito_enabled boolean not null default false;

do $$
declare
  v_def text;
begin
  -- Keep the existing recommendation scoring intact; only exclude incognito members.
  v_def := pg_get_functiondef('public.get_amora_recommendations()'::regprocedure);
  if position('coalesce(p.incognito_enabled, false) = false' in v_def) = 0 then
    if position('and p.is_discoverable = true' in v_def) = 0 then
      raise exception 'Expected Discover visibility predicate was not found; aborting safely.';
    end if;
    v_def := replace(
      v_def,
      'and p.is_discoverable = true',
      E'and p.is_discoverable = true\n    and coalesce(p.incognito_enabled, false) = false'
    );
    execute v_def;
  end if;

  -- Incognito users cannot receive new likes while hidden.
  v_def := pg_get_functiondef('public.send_amora_like(uuid)'::regprocedure);
  if position('coalesce(p.incognito_enabled, false) = false' in v_def) = 0 then
    if position('p.is_discoverable = true and p.visibility in' in v_def) = 0 then
      raise exception 'Expected Like visibility predicate was not found; aborting safely.';
    end if;
    v_def := replace(
      v_def,
      'p.is_discoverable = true and p.visibility in',
      'p.is_discoverable = true and coalesce(p.incognito_enabled, false) = false and p.visibility in'
    );
    execute v_def;
  end if;
end $$;

drop policy if exists "Users can view discoverable member profiles" on public.profiles;
create policy "Users can view discoverable member profiles"
on public.profiles for select to authenticated
using (
  id = (select auth.uid())
  or (
    is_discoverable = true
    and visibility = any (array['public'::text, 'members'::text])
    and (
      coalesce(incognito_enabled, false) = false
      or exists (
        select 1 from public.matches m
        where (m.user_a = profiles.id and m.user_b = (select auth.uid()))
           or (m.user_b = profiles.id and m.user_a = (select auth.uid()))
      )
    )
  )
);

drop policy if exists "amora_feature_discover_profiles" on public.profiles;
create policy "amora_feature_discover_profiles"
on public.profiles for select to authenticated
using (
  id = (select auth.uid())
  or public.is_amora_admin()
  or (
    public.is_amora_feature_enabled('discover_enabled'::text)
    and is_discoverable = true
    and visibility = any (array['public'::text, 'members'::text])
    and (
      coalesce(incognito_enabled, false) = false
      or exists (
        select 1 from public.matches m
        where (m.user_a = profiles.id and m.user_b = (select auth.uid()))
           or (m.user_b = profiles.id and m.user_a = (select auth.uid()))
      )
    )
  )
);
