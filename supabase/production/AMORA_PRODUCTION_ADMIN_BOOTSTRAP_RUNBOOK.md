# AmoraConnect production owner-admin bootstrap runbook

**Status:** Manual release step; do not run before the production schema migration has created `public.amora_admins` and `public.is_amora_admin()`.

## Safety rules

- Never copy the development admin UUID into production.
- Never grant admin based on a username alone.
- Verify the exact production Auth user UUID and email in the production Supabase Auth user list.
- Have the project owner explicitly confirm that the verified Auth user is the intended Amora owner administrator.
- Run the insert once through the trusted production SQL editor, not through the public client.
- Do not expose `amora_admins` or grant table access to anon/authenticated.

## Bootstrap SQL template

Replace the placeholder only after independently verifying the UUID belongs to the intended owner account in the production Auth user list.

```sql
insert into public.amora_admins (user_id)
values ('<VERIFIED_PRODUCTION_OWNER_AUTH_USER_UUID>'::uuid)
on conflict (user_id) do nothing;
```

## Verification

Run in the trusted production SQL editor:

```sql
select
  a.user_id,
  u.email,
  a.created_at,
  public.is_amora_admin() as current_session_is_admin
from public.amora_admins a
join auth.users u on u.id = a.user_id
where a.user_id = '<VERIFIED_PRODUCTION_OWNER_AUTH_USER_UUID>'::uuid;
```

Confirm that:
- exactly the intended owner account is listed;
- the current trusted session is authenticated as that same owner when checking `is_amora_admin()`;
- a separate non-admin member cannot read or write `amora_admins` or invoke owner-only admin RPCs;
- staff roles, if later provisioned, are separate and scoped, never owner-admin equivalents.

## Rollback

If the wrong UUID was inserted, remove only that exact erroneous row through the trusted SQL editor after confirming the correct owner UUID. Do not clear the whole table if it contains other intentionally provisioned owner admins.

No production administrator was provisioned by this runbook creation.