# Development owner setup

The schema-only development database intentionally contains no member accounts and no administrator account.

After a development test account has been created through the Amora signup flow, the project owner can assign that account as the first owner in the **development** Supabase SQL Editor. Replace the placeholder with the email used for the development account:

```sql
insert into public.amora_admins (user_id)
select id
from auth.users
where lower(email) = lower('YOUR-DEV-ACCOUNT-EMAIL')
on conflict (user_id) do nothing;
```

Then sign out and back in to refresh the session and verify that the Admin Dashboard appears.

Important:
- Do not run this on production during pre-launch.
- Never grant administrator access to an account you do not control.
- The owner table is not exposed to members.
- Staff assignments are recorded separately. Staff must not be given owner access; staff-facing tools remain locked until each server-side permission scope is implemented and tested.
