\set ON_ERROR_STOP on
-- Preserve existing data and widen the nullable event relationship.
do $$
begin
  if (select count(*) from public.notifications) <> 1 then
    raise exception 'Existing notification row was not preserved';
  end if;
  if exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='notifications'
      and column_name='match_id' and is_nullable <> 'YES'
  ) then
    raise exception 'notifications.match_id must be nullable for non-match events';
  end if;
end;
$$;

-- Every currently emitted event type must be accepted without a match_id.
insert into public.notifications(user_id,type,title,body,match_id)
select '00000000-0000-0000-0000-000000000002'::uuid, event_type,
       'Fixture event','Notification compatibility test',null
from unnest(array[
  'new_message','moment_like','moment_comment','community_post',
  'event_rsvp','event_cancelled','music_share'
]::text[]) as event_type;

-- The existing match-linked event remains valid.
insert into public.notifications(user_id,type,title,body,match_id)
values ('00000000-0000-0000-0000-000000000003','new_match',
        'Match event','Match compatibility test',
        '00000000-0000-0000-0000-000000000011');

-- Unknown values must remain rejected (finite allowlist).
do $$
begin
  begin
    insert into public.notifications(user_id,type,title,body,match_id)
    values ('00000000-0000-0000-0000-000000000004','future_unreviewed_type',
            'Should fail','Unknown event type',null);
    raise exception 'Unknown notification type was unexpectedly accepted';
  exception when check_violation then
    null;
  end;
end;
$$;

do $$
begin
  if (select count(*) from public.notifications) <> 9 then
    raise exception 'Expected 9 rows after compatibility tests, got %',
      (select count(*) from public.notifications);
  end if;
  if (select count(*) from public.notifications where match_id is null) <> 7 then
    raise exception 'Expected seven non-match notifications with NULL match_id';
  end if;
end;
$$;
