# Secure account deletion — prelaunch setup

This workflow is staged on the `amora-prelaunch` branch only. It has **not** been deployed and no production migration has been applied.

## What it does

- Requires a signed-in member and a fresh authentication event (10-minute window).
- Requires the member to re-enter their account email and type `DELETE MY AMORA ACCOUNT`.
- Uses the caller's verified JWT to identify the account. The client cannot supply another user's ID.
- Uses the server-side service-role key only inside the Edge Function.
- Enumerates storage objects owned by that account through a narrowly permissioned RPC, then removes those objects through the Supabase Storage API.
- Deletes the Auth user only after media cleanup succeeds. Related rows with cascading foreign keys are removed by the database.
- Retains payment audit rows with `user_id = NULL`; this removes the personal account link but preserves the transaction reference, amount, currency, provider, status and paid date. Completed purchases are not refunded.

## Required deployment order (only when launch is approved)

1. Apply `202612140019_account_deletion_audit.sql` to the intended non-production database first and verify the RPC is callable only with the service role.
2. Deploy the `delete-account` Edge Function with JWT verification enabled.
3. Confirm the Edge Function environment includes `SUPABASE_URL`, `SUPABASE_ANON_KEY` and `SUPABASE_SERVICE_ROLE_KEY`. Never put the service-role key in `app.js`, HTML, or any public environment variable.
4. Confirm the allowed browser origin in `supabase/functions/delete-account/index.ts` matches the deployed Amora origin.
5. Test using a dedicated disposable account with profile media, chat media, and payment test data. Verify that only that test account is deleted, its owned media is removed, and its payment audit row remains with a null user ID.
6. Verify failure cases: stale session, wrong password, wrong email, wrong phrase, storage cleanup failure, and Auth deletion failure. Each must fail without claiming success.

## Important limitations

- The current browser flow reauthenticates email/password accounts. OAuth-only accounts need a provider reauthentication path before enabling deletion for them.
- Any FK that does not cascade or set null can block Auth deletion; the function reports failure and does not show success.
- Storage objects without an owner ID (for example, objects created by a service process) are not automatically treated as member-owned. Review such assets before launch.
- The staged migration and function must be tested against a disposable staging project before any production rollout.
