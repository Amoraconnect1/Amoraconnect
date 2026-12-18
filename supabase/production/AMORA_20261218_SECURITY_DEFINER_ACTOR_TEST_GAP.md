# AmoraConnect — 2026-12-18 SECURITY DEFINER actor-test gap

Scope: read-only comparison of the live production project (`jxhisqoyacqxpgcadsom`) and development project (`lirnvuitsjiwpumaugev`). No SQL was applied and no data was changed.

## Findings

### 1. `get_amora_visible_profile_memberships(uuid[])`

Both projects expose the routine to `authenticated` only; `anon` has no EXECUTE privilege. Both use an empty search_path.

Production currently defines this as `STABLE SECURITY DEFINER`. Its body selects the active subscription plan for requested user IDs and checks only that a matching profile is discoverable and has visibility `public` or `members`.

The development definition is also `SECURITY DEFINER`, but additionally enforces:
- `is_amora_app_available()` (maintenance/app availability gate);
- self/admin exceptions;
- incognito visibility rules, allowing other members to see the plan only when the target is not incognito, the target liked the caller, or they are matched.

**Release risk:** production's current function can disclose a membership-plan label for an incognito profile to an authenticated caller who supplies that profile UUID, and it does not apply the development maintenance gate. This is a privacy/availability mismatch. Do not copy the development body blindly: first verify the intended production helper dependencies and add the function to the production-shaped actor test matrix.

Required actor tests:
1. anon cannot execute; authenticated can execute.
2. maintenance mode denies non-owner/non-admin calls according to the agreed app policy.
3. caller sees their own plan where intended.
4. admin visibility follows the intended admin policy.
5. ordinary member cannot see an incognito target's plan by guessing its UUID.
6. incognito target's plan becomes visible only for the approved prior-like/mutual-match exceptions.
7. non-discoverable and hidden profiles return no row to ordinary members.
8. expired, future, cancelled and inactive subscriptions return no row.
9. null and empty UUID arrays return no rows.
10. returned rows contain only the requested, eligible user IDs and plan labels.

### 2. `are_users_blocked(uuid, uuid)`

Production currently implements this as a `STABLE SECURITY DEFINER` function with empty search_path. It checks that `auth.uid()` is non-null and is one of the two supplied user IDs before reading `user_blocks`. EXECUTE is granted to authenticated and not anon.

Development instead exposes a `STABLE SECURITY INVOKER` wrapper that delegates to `private.are_users_blocked`. The private helper is the development architecture's scoped implementation.

The production body has an explicit participant check, which is an important safeguard. Its SECURITY DEFINER status remains an advisor warning and needs actor tests before any decision to retain or replace it.

Required actor tests:
1. anon cannot execute; authenticated can execute.
2. either participant receives the correct result for a block in either direction.
3. a caller who is neither supplied participant receives false, even if a block exists between those two other users.
4. null authentication receives false.
5. null/self/same-user arguments behave safely.
6. blocked status remains correct when invoked through message RLS policies and related RPCs.

## Separate ACL verification (production, read-only)

A fresh `information_schema.role_table_grants` query reconfirmed:
- `anon` and `authenticated` retain REFERENCES, TRIGGER and TRUNCATE on `member_reports`, `profile_passes`, `profile_skin_purchases` and `user_blocks`.
- `authenticated` retains INSERT and DELETE on `profile_likes`.
- `authenticated` retains INSERT and UPDATE on `profile_skin_selections`.
- Intentional grants also remain: authenticated INSERT on `profile_passes`, and authenticated INSERT/DELETE on `user_blocks`.

The existing ACL hardening and shared-RLS drafts address portions of these findings, but neither draft is approved for execution. Their full behavior must be validated on an isolated production-shaped database, including service-role Edge Function paths and current client direct-write contracts.

## Environment and release boundary

The connected Supabase project currently reports only its default production branch; no isolated staging branch exists. The organization is on the Free plan, and the prior branch-creation attempt was blocked by the plan restriction. The owner has confirmed that the `AMORA_PRODUCTION_DB_URL` GitHub Actions secret is configured. The no-cost schema-only GitHub Actions export is now gated on owner review/merge of PR #6 and adding the public age recipient as the `AMORA_EXPORT_AGE_RECIPIENT` repository Actions variable. The workflow is manual-only and confirmation-gated; the encrypted artifact must be decrypted locally with the private age key, which must never be uploaded to GitHub or shared in chat.

**No production DDL, data writes, Edge Function deployments, or release merges were performed for this audit.**
