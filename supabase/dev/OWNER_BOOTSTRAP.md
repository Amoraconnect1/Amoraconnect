# Development owner and staff setup

The isolated development database intentionally starts with no member accounts and no administrator account.

## Create the development owner account

1. Open the SSO-protected pre-launch preview: https://amoraconnect-git-amora-prelaunch-amoraconnect.vercel.app
2. Sign up using an email account you control. This creates a development-only test member.
3. In the **development** Supabase project (lirnvuitsjiwpumaugev), open Authentication → Users and copy that test account's email.
4. In the development project's SQL Editor, run the following, replacing the placeholder:

```sql
insert into public.amora_admins (user_id)
select id
from auth.users
where lower(email) = lower('YOUR-DEV-ACCOUNT-EMAIL')
on conflict (user_id) do nothing;
```

5. Sign out and back in. The private Owner Admin Dashboard should appear. Owner accounts receive Premium entitlements for free, including premium profile skins and premium feature limits; no membership purchase is required for the owner account.

## Create a support staff test account

1. Sign up a second development-only test member.
2. Copy that account's UUID from Authentication → Users.
3. As the owner, open Admin Dashboard → Staff permissions.
4. Paste the UUID, choose a role, select **Support tickets**, and save.
5. Sign in as that second account. The Staff Workspace should appear with the support inbox.

Only the **Support tickets** scope currently unlocks a staff tool. Moderation, verification, member lookup, payment reports and platform health remain locked until their matching server-side permissions and screens are implemented and tested. Staff grants never make an account an owner.

Important:
- Do not run these steps on production during pre-launch.
- Never grant owner access to an account you do not control.
- Do not use real member data or real payment details in development.
- The owner table and staff permission registry are not directly exposed to members.
