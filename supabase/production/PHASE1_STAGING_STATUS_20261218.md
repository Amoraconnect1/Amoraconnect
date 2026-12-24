# Phase 1 — staging foundation status (updated 2026-12-24)

## Current verified environment

Live, read-only checks were run against the connected Supabase projects.

| Catalog item | Production | Development |
|---|---:|---:|
| Public base tables | 18 | 49 |
| Public routines | 6 | 74 |
| Public columns | 106 | 339 |
| Public RLS policies | 37 | 70 |
| Storage buckets | 2 | 5 |
| Storage policies | 7 | 16 |
| Migration history rows | 20 | 81 |

Both projects report PostgreSQL 17.12 and ACTIVE_HEALTHY. The production project's branch listing contains only its default `main` branch; there is no separate staging branch.

These counts confirm a substantial schema delta. They are catalog counts, not proof that all development objects should be copied to production. Each migration still requires dependency, ownership, grants, RLS, client-callsite and data-lifecycle review.

## Staging status

**NOT READY — no production-shaped staging database exists yet.**

The no-cost preparation is in the repository. The corrected read-only preflight SQL was executed against both connected databases without a SQL error. PR #6 has been merged and the encrypted schema-only export workflow is available on `main`. The latest recorded export attempt (run #22, 2026-12-22) passed the required-secret and URI parsing steps, reached the Supabase pooler, then failed at `pg_dump` with PostgreSQL `FATAL: password authentication failed` for the configured database user. No schema dump, catalog metadata artifact or encrypted upload was produced. Earlier URI-format diagnostics refer to older attempts and are no longer the latest failure. The local restore path has not yet been verified end-to-end. Do not request repeated password resets or ask the owner to paste the secret; keep the export paused while using read-only catalog inspection as the interim path.

The Supabase organization is on a plan where the earlier staging-branch attempt was unavailable. Do not retry paid branch/project creation without disclosing the actual cost and obtaining explicit approval.

## Owner-only blockers

1. The current export blocker is database password authentication, not URI parsing. Do not ask the owner to reset/replace the password again or paste the secret. Only resume if there is a concrete, safe way to verify the existing saved credential/user pairing without exposing it.
2. Once the workflow safely connects and uploads the encrypted schema-only artifact, download it to a trusted local machine.
3. Decrypt the artifact using the owner's local age private identity; never upload or share that key.
4. Restore the inspected schema-only dump into a fresh disposable local Supabase stack; never restore over production or the shared development project.
5. Share only non-secret validation output or restore errors. Never share the private age key or database URL.

## Work completed in this phase

- Captured current live catalog counts for production and development.
- Corrected the preflight RPC lookup so only routines in the `public` schema count as present.
- Executed the corrected read-only preflight on production and development; no SQL execution error was returned.
- Strengthened the SECURITY DEFINER actor matrix so same-user and NULL-argument checks explicitly require a non-NULL boolean result.
- Added a loopback-only hostname guard and explicit `psql` restore command to the owner handoff. The restore command has not yet been run because the encrypted export and local machine steps are outstanding.

## Safety and release gates

- No production DDL, Edge Function deployment, production migration or feature-flag activation was performed as part of this phase.
- No production rows, Auth users, Storage object bytes or payment records were exported by the checks above.
- Latest live read-only check found `communities_enabled`, `events_enabled`, `group_dates_enabled` and `music_enabled` are all TRUE despite missing dedicated tables/RPCs in the production inventory; this is a release blocker. No flags were changed.
- Production still has two SECURITY DEFINER warnings requiring actor-context review, and Auth leaked-password protection remains disabled due the current plan limitation.
- The actor matrix and preflight are test assets; they are not staging evidence until executed against the restored isolated database.

## Exit criteria

Phase 1 can be marked complete only after the owner steps above are done, the dump is restored successfully into an isolated local environment, the preflight baseline matches the recorded production catalog, and the staging actor/security test harness executes without setup or syntax errors. Migration waves begin only after that evidence is captured.

## Additional disposable validation evidence (2026-12-22)

GitHub Actions run [50978477325](https://github.com/Amoraconnect1/Amoraconnect/actions/runs/50978477325) completed with overall **success** on commit `51dd5cbc97ca7e5238f35bea35393fcb239c3db0`. All three jobs passed:

- Disposable PostgreSQL feature/privacy/skin/TURN checks: staff permission separation and audit, feature flags, profile verification, message and Moment expiry behavior, direct-write/read/maintenance gates, tier-based skins, TURN authorization/rate limits, Super Like quotas/privacy, and Priority Like entitlements/quotas/privacy.
- Disposable PostgreSQL payment/retention/Storage checks: payment constraints and idempotency, anonymous payment retention and report anonymization, Storage inventory/upload gate/lock lifecycle, and notification compatibility.
- Release browser-client syntax/product-scope check and Deno Edge Function type-check.

These are passing disposable-fixture checks only. They do not prove the production schema has the required objects, do not replace restore-based production-shaped staging, do not exercise live Paystack, and do not authorize production migrations or deployment. The PR remains draft pending the production-shaped baseline and remaining actor/RLS integration tests.

## Fresh production read-only checks (2026-12-22)

A fresh read-only check of production project `jxhisqoyacqxpgcadsom` found an important mismatch that supersedes the earlier note saying these flags remain OFF:

- `communities_enabled=true`
- `events_enabled=true`
- `group_dates_enabled=true`
- `music_enabled=true`
- `premium_memberships_enabled=true`
- `maintenance_mode=false`

The same read-only inventory returned 18 public tables and six public routines. The listed tables cover profiles, memberships/payments, skins, moments, likes/matches, notifications, conversations/messages, reports and blocks; no dedicated communities, events, group-dates or music tables appeared in that inventory. The six public routines were `are_users_blocked`, `create_match_after_profile_like`, `enforce_profile_skin_membership`, `get_amora_public_settings`, `get_amora_visible_profile_memberships`, and `process_amora_membership_payment`; no corresponding feature RPCs appeared.

**Risk/hold:** the four flags are enabled even though the current production catalog inventory does not show the supporting feature tables or RPCs. Do not treat those features as production-ready. Keep this as a release blocker and review client feature exposure. No flag was changed during this check; no production DDL or data was modified.

The current production security issue check also reports three warnings: leaked-password protection is disabled (Free-plan limitation already documented), and authenticated users can execute two SECURITY DEFINER functions: `public.are_users_blocked(uuid,uuid)` and `public.get_amora_visible_profile_memberships(uuid[])`. Their intended actor-context behavior still needs the isolated staging matrix. No permissions or function definitions were changed during this check.

## SECURITY DEFINER and client-contract deep review (2026-12-22)

Fresh read-only `pg_get_functiondef` checks were run against production and development. No function or permission was changed.

### `get_amora_visible_profile_memberships(uuid[])`

Production currently exposes this as `STABLE SECURITY DEFINER`, `search_path = ''`, executable by authenticated and not anon. Its body filters active subscription periods and public/member visibility, but does **not** check maintenance/app availability, self/admin exceptions, or incognito state/prior-like/match exceptions. The production `profiles` table has `is_discoverable` and `visibility`, but no `incognito_enabled` column. Production also lacks the helper routines `is_amora_app_available()`, `is_amora_admin()` and `is_amora_feature_enabled(text)`.

Development's counterpart includes the maintenance gate, self/admin exceptions and incognito visibility rules. However, that body depends on the missing production helpers and missing `profiles.incognito_enabled`; it cannot safely be copied directly. This confirms a real production privacy gap: a signed-in caller who knows an eligible public/member profile UUID can request its membership label even when that profile is incognito in the intended product model. The exact intended prior-like direction in development is target liked caller; verify that this is the approved business rule before adopting it.

The release client branch `amora-prelaunch` calls this RPC for the Discover profile list and maps returned plan labels to profile cards. Thus this is not merely an unused routine warning.

### `are_users_blocked(uuid,uuid)`

Production exposes a `STABLE SECURITY DEFINER` public wrapper with empty search path. It returns a boolean only when `auth.uid()` is non-null and is one of the two supplied IDs; otherwise it returns false. ACL check: anon cannot execute; authenticated can. Development uses a `STABLE SECURITY INVOKER` public wrapper delegating to `private.are_users_blocked`; the private helper is SECURITY DEFINER, checks the same participant constraint, and raises SQLSTATE 42501 for nonparticipants. Both production and development client code call this RPC with the signed-in user and the other participant/profile. The production wrapper has a narrower, non-disclosing false response for nonparticipants, so changing it to raise an exception is not automatically safer for client compatibility. Retain the current production contract pending actor tests; if migrating to the development wrapper pattern, validate all callsites and RLS policy behavior first.

### Feature-flag/client integration

The `amora-prelaunch` client loads `get_amora_public_settings()`, maps Discover, Moments, Communities, Group Dates, Events, Music Discovery and Plans to flag keys, and checks maintenance mode in `navigate()`. It also initializes every feature flag to TRUE before the RPC returns and catches RPC errors while retaining those defaults. That is a fail-open client behavior: if the settings RPC fails, feature navigation can remain enabled. This client is not the currently deployed main client; it is a separate prelaunch branch. The current production inventory still shows Communities, Events, Group Dates and Music enabled while their dedicated feature tables/RPCs are missing. Do not rely on the client-side gate as backend authorization; each database RPC, table policy, Storage policy and Edge Function must enforce its own feature/maintenance rule.

### Safe next implementation sequence (staging only)

1. Build a production-compatible incognito/visibility contract, including an explicit decision on the prior-like exception, without assuming the missing column/helper already exists.
2. Add the minimum helper/column dependencies in a disposable production-shaped database and test migration ordering, backfill/default behavior and owner/admin authorization.
3. Replace or harden the membership RPC only after synthetic actor tests prove: self, owner/admin, ordinary public, members-only, incognito, prior-like, matched, hidden/non-discoverable, expired/future/inactive subscription, null/empty input and maintenance cases.
4. Test `are_users_blocked` for both participant directions, reversed block rows, nonparticipant, null auth, same-user/null arguments and message/Discover RLS integration. Preserve its current false-on-nonparticipant API contract unless all clients are deliberately updated.
5. Update the prelaunch client to fail closed while public settings are loading or unavailable, and verify feature pages cannot be opened through direct navigation. Do not deploy this branch until its backend dependencies and UI behavior pass staging.
6. Correct the production feature flags only through a separately approved, reviewed production change after confirming owner intent. No flag changes were made in this audit.

## Fresh Edge Function deployment and payment parity audit (2026-12-22)

Read-only inventory of production Edge Functions (`jxhisqoyacqxpgcadsom`) and development (`lirnvuitsjiwpumaugev`) was completed. No function was deployed or changed.

### Deployed function inventory

Production currently has only two ACTIVE Edge Functions:

- `initialize-paystack-payment`, version 6, `verify_jwt=false` (the handler validates the bearer token with `auth.getUser(token)`).
- `paystack-webhook`, version 5, `verify_jwt=false` (the handler authenticates the request using Paystack HMAC SHA-512 signature).

Development currently has five additional/updated capabilities: `delete-account` v9 (verify_jwt true), `send-push-notification` v8 (false), `manage-push-subscription` v8 (true), and `amora-turn-credentials` v2 (true), in addition to the two payment functions. These four non-payment functions are **not deployed in production**. Do not claim production account deletion, push subscription/notification, or TURN credential delivery is live until each function and its required secrets/database dependencies are verified in production. This is a feature parity/release-readiness gap, not authorization to deploy them.

### Payment handler drift — high-priority staging blocker

The currently deployed production `initialize-paystack-payment` v6 source differs materially from the safer repository remediation candidate. The live handler:

- Accepts membership plans and the legacy Obsidian Diamond purchase path.
- Does not enforce the candidate's request-body size/JSON shape validation.
- Does not enforce the candidate's single-pending-membership-payment guard.
- Uses an origin allow-list for CORS headers but creates payment rows before rejecting an unexpected non-empty origin.
- Does check the user's bearer token with `auth.getUser`, loads platform maintenance/premium-membership flags, creates pending payment rows and calls Paystack using KES.

The repository candidate `supabase/functions/initialize-paystack-payment/index.ts` explicitly says it requires `20261216_group_5_payment_attempt_safeguards.sql` and is not deployed. It pauses one-time skin purchases, adds bounded JSON parsing, validates origin before row creation and prevents duplicate pending membership attempts. Do not deploy it until its migration is confirmed against production baseline and the payment/webhook integration matrix passes.

The currently deployed production `paystack-webhook` v5 verifies HMAC and queries Paystack transaction status, amount, KES currency and customer email before calling `process_amora_membership_payment`. It does not have the newer candidate's explicit payload-size cap, `charge.failed` reconciliation, immutable payment-attempt handling, captured-unapplied handling after account deletion, or the newer failure/retry race safeguards. The repository candidate is marked not deployed and migration-dependent. Webhook changes must be tested for duplicate delivery, out-of-order success/failure, retries, deleted accounts, amount/currency mismatch, email mismatch and concurrent attempts before deployment.

### Required next steps

1. Reconcile the production payment tables, constraints and RPC definition against `20261216_group_5_payment_attempt_safeguards.sql` and its prerequisite migrations; do not infer that migration has been applied from the presence of the old function.
2. Build disposable fixture tests for payment initiation and webhook idempotency/races, including all existing live legacy skin references. Preserve the current live Paystack path until the replacement is proven compatible.
3. Inventory the current deployed app's calls to delete-account, push and TURN functions and the exact required secrets/config. Add these functions to production only after dependency/secret and auth checks, with explicit release approval.
4. Verify the currently deployed Vercel client against production's actual function list; development-only functions and branch code are not production capabilities.

No production Edge Function, secret, database object, payment configuration or data was modified by this audit.

### Client branch alignment clarification

The currently deployed `main` `app.js` contains calls to `initialize-paystack-payment` but no calls to `delete-account`, `manage-push-subscription`, `send-push-notification`, or `amora-turn-credentials`. The separate `amora-prelaunch` branch contains callsites for `delete-account`, `manage-push-subscription`, and `amora-turn-credentials`, but the production project does not yet have those functions. Therefore these are dependencies of the prelaunch feature branch, not evidence that the currently deployed main client is already broken by missing endpoints. Do not merge/deploy the prelaunch client until those function dependencies are provisioned and verified.

## Production payment migration preflight — read-only evidence (2026-12-22)

The full disposable validation workflow for commit `a4e12c943cb571d9babc1b87aa7b099e93acb83b` completed successfully: [Actions run 50979352605](https://github.com/Amoraconnect1/Amoraconnect/actions/runs/50979352605). All three jobs passed: disposable PostgreSQL feature/privacy/skin/TURN checks; disposable PostgreSQL payment/retention/Storage checks; and Deno type-check. These remain fixture/type checks, not proof that the live database is migration-ready.

Fresh SELECT-only catalog checks against production confirmed:

- `membership_payments.status` CHECK currently permits `pending`, `successful`, `failed`, and `refunded`; it does not permit `captured_unapplied`.
- `profile_skin_purchases.status` CHECK currently permits `pending`, `successful`, and `failed`; it does not permit `captured_unapplied`.
- `public.profile_skin_payment_attempts` is absent.
- `public.process_amora_skin_payment(text,timestamptz)` is absent.
- The membership one-pending partial unique index and skin-attempt one-pending partial unique index are absent.
- A read-only duplicate scan found no user with more than one currently pending membership payment, so the draft's duplicate-pending preflight condition currently has no detected conflict.

The current `profile_skin_purchases.user_id` foreign key is `ON DELETE CASCADE`, and the user_id column is NOT NULL (the draft retention migration explicitly expects and changes this baseline). The current skin status check also lacks `captured_unapplied`. The current `membership_payments` status check similarly lacks that value. These observations confirm that the Group 5 payment safeguards and account-deletion retention drafts are **not applied** to production. Do not deploy the candidate payment Edge Functions yet.

### Migration ordering / compatibility finding

The Group 5 payment safeguards draft introduces immutable skin payment attempts and a transactional skin-payment RPC, and updates payment status checks. The account-deletion retention draft depends on that payment foundation plus a report-moderation foundation and trusted admin/report RPCs. Its preflight expects the current CASCADE foreign keys and then changes payment/skin ownership links to nullable `ON DELETE SET NULL`. Therefore the safe order is: reviewed report/admin foundation and Group 5 payment safeguards in an isolated baseline; then account-deletion retention draft; then deploy the corresponding account deletion, initializer and webhook functions only after end-to-end fixture validation. The exact dependency chain and any overlapping constraint changes still need review against a restored baseline.

No production rows, constraints, indexes, functions, Edge Functions, secrets or payment configuration were changed by these checks.

## Payment-specific remediation review — current live RPC and migration sequence (2026-12-22)

### Live membership entitlement RPC

A read-only `pg_get_functiondef` inspection of production `public.process_amora_membership_payment(text,timestamptz)` confirms it is SECURITY DEFINER with an empty search_path, and validates the expected KES amount for Plus/VIP/Premium. However, the live implementation currently:

- Rejects every payment status other than `pending` (except idempotent `successful`).
- Extends/replaces an active subscription from `paid_at` to `paid_at + 30 days`, which can discard unused time on early renewal.
- Does not set `membership_payments.subscription_id` when it processes the payment.
- Does not expire stale active subscriptions before selecting the current active subscription.

The repository draft `20261216_group_5_renewal_expiry_DRAFT.sql` addresses the early-renewal anchor, expires ended subscriptions, and writes the subscription_id link. It is not applied. The production function should not be replaced until the migration is validated against current subscription rows, uniqueness constraints, triggers, and all caller contracts.

### Payment migration dependency review

The Group 5 payment safeguards draft and renewal/expiry draft are separate and both are required for the proposed payment behavior. The account-deletion retention draft additionally depends on the shared profile/report moderation columns and trusted admin/report RPC foundation. The safety moderation draft provides admin report RPCs but depends on `is_amora_admin()`; the identity/admin foundation provides that helper. The shared profile foundation adds `member_reports.reviewed_by` and `review_note`.

Required isolated-staging order for the payment slice:

1. Production baseline restore and exact schema/catalog comparison (blocked until schema export is available).
2. Shared profile/report metadata foundation; trusted admin helper/identity foundation; report moderation foundation. Resolve duplicate `admin_list_member_reports()` definitions between safety moderation and account-deletion retention so the latter is the final intended signature and handles anonymized NULL participant IDs.
3. Group 5 payment-attempt safeguards plus Group 5 renewal/expiry behavior, reviewed together for overlapping function/constraint definitions.
4. Account-deletion payment/report retention migration; verify its preflight assumptions and confirm all three payment FKs/columns behave as intended after deletion.
5. Deploy candidate payment initializer and webhook only after end-to-end fixture validation, with explicit production approval.

### Additional staging test requirements

- Fresh checkout, duplicate checkout race, duplicate webhook delivery, success replay, failure replay, delayed callback after account deletion, wrong amount/currency/email, unknown reference, Paystack verification timeout, and concurrent success/failure webhook calls.
- Early renewal with unused time remaining, exact expiry boundary, expired subscription, plan upgrade/downgrade, multiple active rows in dirty fixture data, two concurrent distinct references, and transaction rollback on entitlement failure.
- Obsidian legacy in-flight payment, new attempt reference uniqueness, failed attempt followed by retry, duplicate success, deleted account, existing successful purchase, and no duplicate entitlement.
- Verify membership payment `subscription_id` linkage and preserve existing live Paystack references/records.
- Confirm payment RPC owner, SECURITY DEFINER, fixed search_path and execute grants remain least-privilege.

### Current decision

This audit has identified real payment correctness improvements, but the live payment function is still in place. The database catalog and function definitions were queried read-only. No migration, payment function, payment record, subscription, secret or Paystack setting was modified. Do not execute any draft on production. Next safe action is obtaining the schema-only export and restoring an isolated production-shaped database so the complete payment slice can be reconciled and tested before any release decision.


## Payment candidate compatibility review — Obsidian scope and pending reconciliation (2026-12-22)

A source-level review of the current initializer, webhook and Group 5 payment-attempt migration found a product-scope mismatch that must be resolved before staging sign-off:

- The initializer correctly rejects every new one-time product checkout and states that Obsidian Diamond is included with Premium.
- The migration still creates the standalone profile_skin_payment_attempts ledger and process_amora_skin_payment() RPC for new KSh 70 Obsidian attempts.
- The webhook still processes references in that new ledger and can grant a standalone Obsidian purchase entitlement. This is inconsistent with the initializer and the later product decision to pause new standalone skin purchases.
- The webhook's legacy profile_skin_purchases path is still needed for genuine pre-migration, already-created in-flight references. Keep that narrowly scoped compatibility path; do not re-open new checkout or create fresh standalone skin attempts. Confirm whether any historical references exist before deciding whether the new attempt ledger can be omitted from the migration.

A second operational gap remains: the initializer creates a pending membership row before calling Paystack. If the provider call times out or the function exits before it can mark the row failed, the row can remain pending and the one-pending-per-user guard blocks another checkout. The remediation plan mentions a reconciliation worker, but no worker is included in this candidate. Until a protected reconciliation mechanism exists, the member needs a safe manual/admin recovery path; never clear pending rows based only on age.

The candidate webhook verifies the exact provider reference and provider-side terminal state, checks amount/currency and matches the Paystack customer email to the account before granting membership. The membership RPC remains the transactional entitlement gate. These are positive source-review findings, not runtime proof.

**Required correction before staging approval:** align the migration and webhook with the paused standalone-skin product decision; preserve only historical legacy-reference reconciliation; define and test recovery for ambiguous Paystack initialization; then rerun the payment fixture suite. No production migration, function, payment record, secret or Paystack setting was changed.


## Payment remediation follow-up — corrected skin scope and validation result (2026-12-22)

- Removed the proposed standalone Obsidian payment-attempt table and RPC from the Group 5 migration draft. Obsidian remains Premium-included; no new KSh 70 skin checkout is supported.
- Removed the webhook's new standalone skin-attempt processing path. The webhook retains exact-reference handling only for historical rows already present in profile_skin_purchases.
- Replaced payment SQL assertions that expected the paused ledger/RPC with assertions for their absence, membership one-pending protection, captured_unapplied status, and legacy service-role reconciliation access.
- Validation run #280 (`50980231072`) passed the feature/privacy PostgreSQL job and Deno type-check. Its payment job failed at the old assertion file because it still expected profile_skin_payment_attempts and process_amora_skin_payment(). The test was corrected in later commits; no new run has yet validated that correction. Do not mark the payment fixture as passed.
- Pending-checkout recovery remains open: ambiguous Paystack initialization cannot be marked failed without provider verification; no reconciliation worker is present. A protected operator recovery path and provider-verified retry/reconciliation tests are still required.

No production database, payment record, secret, Paystack setting or live Edge Function was changed.


### Payment fixture validation update — run #283 (2026-12-22)

GitHub Actions run #283 (`50980416203`) on commit `627a7f0ba03cc71e7a910c0e852b29bece74e4d6` completed the disposable PostgreSQL payment, account-retention and Storage job successfully. The corrected migration applied; assertions passed for membership pending uniqueness, removal of the paused standalone-skin ledger/RPC, captured_unapplied status, account-deletion anonymization, and Storage retention checks. The Deno type-check job also passed on that commit. The separate feature/privacy PostgreSQL job was still in progress at the time of this update.

Important scope: run #283 predates the subsequent initializer change that reconciles an existing pending checkout against Paystack before allowing a retry, and predates the added static assertion for that behavior. Those latest Edge Function/workflow changes still need a fresh Deno/static validation run. This CI job is disposable fixture evidence, not a restored production schema or live Paystack runtime test.


## Payment hardening follow-up — full CI pass and additional source corrections (2026-12-22)

Run #286 (`50980616584`) completed successfully with all three jobs passing:
- Disposable PostgreSQL payment, account-deletion retention and Storage checks.
- Disposable PostgreSQL feature, privacy, skin and TURN checks.
- Deno type-check for release Edge Functions.

The passing run validated the payment-safeguards and retention fixture migrations, their SQL assertions, the feature/privacy fixture suite, and Edge Function typing as they existed at that commit. It is not a live Paystack transaction test and is not a restored production schema validation.

A subsequent source review identified and corrected two additional candidate issues after run #286:
1. If Paystack's initialization endpoint returns a malformed/ambiguous error response, the initializer now verifies that exact reference and only marks it failed if Paystack confirms a terminal `failed` or `abandoned` state. Unknown/success/verification failure stays pending for reconciliation. This prevents a local/provider transport error from freeing the pending slot while a charge may exist.
2. The Group 5 renewal/expiry draft now permits Obsidian Diamond through active Premium membership and preserves successful historical standalone purchases as grandfathered ownership. The trigger, selection RPC and public-visible-skin query use the same rule.

Static workflow assertions were added for both corrections. These latest edits have not yet passed a new CI run. The renewal/expiry draft also still needs its own dedicated disposable SQL fixture covering early renewal, exact expiry, duplicate active rows, plan changes, concurrency and Obsidian entitlement transitions. Do not treat run #286 as validation of these later changes.

No production database, payment record, secret, Paystack configuration or deployed Edge Function was changed.


### Dedicated renewal/expiry fixture added — awaiting CI execution (2026-12-22)

Added a separate disposable PostgreSQL fixture and assertions under `tests/sql/payment-renewal/`, and wired them into the release-validation workflow. The new fixture covers:
- Early renewal preserves unused time and applies the new plan.
- The payment row receives the selected `subscription_id`.
- Duplicate active subscriptions are normalized to one canonical active row.
- Exact-boundary and already-expired subscriptions become expired and a fresh active period is created.
- Premium members can select Obsidian Diamond through both the trigger and guarded RPC.
- Free members are denied unless they have a successful historical purchase, which remains grandfathered and visible.

The renewal draft now expires other active rows after selecting the canonical subscription, avoiding a second active entitlement left behind by historical duplicates.

The current PR head includes these additions, but GitHub has not returned a workflow run for the latest head yet. The earlier full pass (#286) does not validate these newer files or code changes. Concurrency and full Paystack end-to-end behavior remain outstanding test cases.


## Payment and retention validation update — run #303 (2026-12-22)

GitHub Actions run #303 (`50983222863`) completed successfully on commit `0d647e0ce6b8f449bc10ff68019145ad785fd4ad`. All three jobs passed:

- Disposable PostgreSQL payment, account-deletion retention and Storage checks. The run applied the payment safeguards, built the separate renewal/Premium fixture, applied the renewal/expiry draft, passed early-renewal and exact-expiry assertions, normalized duplicate active subscriptions, verified Premium and grandfathered Obsidian behavior, applied account-deletion retention, verified payment/report anonymization, checked Storage inventory/upload lock lifecycle, and passed notification compatibility checks.
- Disposable PostgreSQL feature, privacy, skin and TURN checks, including staff permission separation/audit, feature and maintenance gates, tier-based skins, TURN authorization/rate limits, Super Like quotas/privacy and Priority Like entitlements/quotas/privacy.
- Release browser-client syntax/product-scope checks and Deno Edge Function type-checks.

A SQL fixture delimiter issue was corrected in `tests/sql/payment-renewal/bootstrap.sql` before this run. The renewal fixture and all three CI jobs now pass.

**Scope limits remain:** this is disposable PostgreSQL fixture evidence only. It is not a restored production-schema baseline, live Paystack end-to-end testing, concurrent webhook/checkout stress testing, or production approval. The production-shaped staging database remains unavailable until the encrypted schema-only export is safely completed, decrypted locally by the owner, and restored into an isolated local stack. The export workflow remains paused. Do not apply these drafts or deploy candidate Edge Functions to production.

## Next work after payment fixture pass

1. Continue payment hardening with explicit concurrency/replay tests and a protected recovery/reconciliation design for ambiguous Paystack initialization. Do not clear pending rows based only on age.
2. Continue the production actor/RLS matrix for `get_amora_visible_profile_memberships` and `are_users_blocked`, using production-compatible fixtures and preserving the existing nonparticipant false-return contract unless client compatibility is deliberately changed.
3. Resume restore-based production-shaped staging only after the owner-controlled encrypted schema export and local restore steps are completed. No migration wave is approved before that baseline exists.


## Additional disposable validation evidence — 2026-12-22 (run #312)

GitHub Actions run [50983849160](https://github.com/Amoraconnect1/Amoraconnect/actions/runs/50983849160) completed with overall **success** on commit `24e729e125d5866e363158416dc963765a5e59c7`. All three jobs passed:

- Payment, retention and Storage: payment constraints/idempotency; renewal preserving unused time; plan change to Premium; subscription_id linkage; duplicate-active cleanup; exact expiry and expired-subscription behavior; Premium-included and grandfathered Obsidian; concurrent processing of two distinct payment references for one member serialized to one active subscription; account-deletion payment retention/report anonymization; Storage inventory/upload lock; duplicate-pending preflight rejection; notification compatibility.
- Feature, privacy, skin and TURN: admin/staff permission separation and audit; feature and maintenance gates; tier-based skin entitlements; TURN authorization/rate limits; Super Like quotas/privacy; Priority Like entitlements/quotas/privacy.
- Browser-client scope/syntax and Deno type-checks for the release Edge Functions.

The concurrency case uses two simultaneous PostgreSQL sessions and passed in the disposable renewal database. This improves the test evidence for the advisory-lock serialization in the renewal RPC.

**Validation boundary:** this remains synthetic disposable-fixture evidence. It is not a restore of the actual production schema, not live Paystack end-to-end testing, and not approval to apply migrations or deploy Edge Functions. Production database, secrets, payment settings and member data were not changed.

## Workflow security hygiene follow-up

A direct dependency-pin review of `.github/workflows/amora-release-validation.yml` found five mutable action references (`actions/checkout@v4`, `actions/setup-node@v4`, and `denoland/setup-deno@v2`). The export workflow already uses full commit SHAs; the release-validation workflow still needs a verified-SHA pinning pass. This is a hardening follow-up, not a result of a failed validation job.

## Current next gate

The payment fixture slice is now passing, including concurrent renewal serialization. The next production-readiness gate is still the encrypted schema-only export and isolated local restore. The export workflow is merged on `main`. Its latest attempt reached the Supabase pooler but failed PostgreSQL password authentication; no artifact was created. Do not retry by repeatedly replacing the secret or changing the database password. Continue with read-only catalog reconciliation until a safe credential-resolution path exists, then complete owner-side local decryption/restore with the private age key kept local. Until that restored baseline exists, migration ordering and production compatibility remain unverified and all production changes stay blocked.


## Fresh read-only schema and payment reconciliation — 2026-12-24

A fresh catalog-only inventory was queried directly against the connected production and development databases. No table rows, Auth users, payment records or Storage object data were selected.

| Public catalog item | Production | Development |
|---|---:|---:|
| Base tables | 18 | 49 |
| Views | 1 | 1 |
| Columns | 106 | 339 |
| Constraints | 88 | 253 |
| Indexes | 47 | 133 |
| RLS policies | 37 | 70 |
| Routines | 6 | 74 |
| Triggers | 4 | 16 |

This independently confirms the substantial schema delta already recorded. Production currently has 18 public base tables; development has 49. This is not an instruction to copy every development object into production.

### Live payment database findings

Read-only inspection of production payment tables and the current membership RPC reconfirmed:

- `membership_payments.status` permits `pending`, `successful`, `failed`, and `refunded`; it does not yet permit `captured_unapplied`.
- `profile_skin_purchases.status` permits `pending`, `successful`, and `failed`; it does not yet permit `captured_unapplied`.
- Both payment tables still use `user_id NOT NULL ON DELETE CASCADE`; the account-retention draft changes these to nullable `ON DELETE SET NULL`.
- The one-pending-membership partial unique index is absent.
- The current `process_amora_membership_payment(text,timestamptz)` is SECURITY DEFINER with an empty search_path, but it resets a renewed subscription period from the new payment timestamp instead of preserving unused time, does not set `membership_payments.subscription_id`, and does not expire stale active subscriptions before selecting the active row.
- No standalone skin payment-attempt table or skin payment RPC exists; this matches the paused standalone-skin product decision.

### Candidate payment remediation validation

The existing Group 5 payment safeguards and renewal/expiry drafts address the above status, uniqueness, early-renewal, subscription-linkage and expiry issues. The account-deletion retention draft preserves anonymized payment history and supports `captured_unapplied` for provider-confirmed charges after account deletion.

Latest staging-branch head `31867d07c8c5b0b95038bb70ce0b211e28281abc` passed [release validation run #382](https://github.com/Amoraconnect1/Amoraconnect/actions/runs/51525215531):
- 24 Deno tests passed, including 10 mocked HTTP-handler tests.
- Release Edge Function type-checks passed.
- Disposable PostgreSQL payment, permission, renewal, expiry, concurrent renewal, retention and Storage tests passed.
- Disposable PostgreSQL feature, privacy, skin, Super Like, Priority Like and TURN tests passed.

This is disposable CI evidence only. It does not prove the live database has been migrated, does not replace a restored production-shaped baseline, and does not authorize production DDL or Edge Function deployment. No production schema, secrets, payment records or deployed functions were changed.


### Migration-history comparison — 2026-12-24

The read-only `supabase_migrations.schema_migrations` comparison returned 20 production rows and 81 development rows, with **zero exact version-ID matches**. Two migration names exist on both sides but use different version IDs: `visible_profile_membership_labels` and `add_missing_foreign_key_indexes`. All other recorded migration names are unique to their respective history.

This confirms that the two projects do not share a replayable migration sequence. Do not run `supabase db push`, replay all development migrations, or assume that matching migration names imply matching applied SQL. The production and development histories must be reconciled against the actual catalog and repository migration files, then rebuilt as a reviewed ordered migration chain on the restored disposable production baseline.


### Public routine parity — 2026-12-24

A read-only signature-level comparison found six public functions in production and 74 in development. All six production signatures also exist in development; development has 68 additional public function signatures. The matching `are_users_blocked(uuid,uuid)` wrapper has a security-mode difference: production is SECURITY DEFINER, while development is SECURITY INVOKER. The remaining five matching signatures have the same SECURITY DEFINER boolean.

This is a major API/security parity gap. Do not copy all 68 development routines into production or change `are_users_blocked` based on the flag alone. Each routine needs callsite, owner, EXECUTE ACL, search_path, RLS/actor-context, feature-gate, and migration-dependency review on the restored disposable production baseline. The two production SECURITY DEFINER warnings remain subject to the actor matrix already documented above.


The six shared signatures are all owned by `postgres` and use an empty `search_path` in both projects. Their explicit EXECUTE ACLs match between environments: `are_users_blocked` and `get_amora_visible_profile_memberships` are executable by authenticated (not anon); `process_amora_membership_payment` is executable by service_role (not anon/authenticated); `get_amora_public_settings` is executable by anon, authenticated and service_role; the two trigger functions retain default ACLs. The security-mode drift is specifically that `are_users_blocked` is SECURITY DEFINER in production but SECURITY INVOKER in development. This is source/catalog parity evidence only; function bodies and caller behavior still require review.


### Public table parity — 2026-12-24

The signature-level table-name comparison found all 18 production public base tables also exist in development. Development has 31 additional public base tables, grouped for migration planning:

- **Admin/support/audit:** `amora_admin_activity_log`, `amora_admin_staff_permission_audit`, `amora_admin_staff_permissions`, `amora_admins`, `amora_support_ticket_audit`, `amora_support_tickets`.
- **Communities/events/group dates/music:** `amora_communities`, `amora_community_members`, `amora_community_posts`, `amora_event_rsvps`, `amora_events`, `amora_group_date_members`, `amora_group_dates`, `amora_music_shares`.
- **Discovery, profile and preferences:** `member_date_plans`, `member_discovery_locations`, `member_entitlement_usage`, `member_match_profiles`, `member_message_preferences`, `member_notification_preferences`, `member_profile_gallery`, `member_profile_public_details`, `member_safety_settings`.
- **Safety, messaging and paid interactions:** `amora_profile_boosts`, `amora_risk_flags`, `amora_speed_date_queue`, `amora_speed_date_sessions`, `amora_push_subscriptions`, `message_reactions`, `profile_super_likes`, `verification_requests`.

No production-only public base table was found in this comparison. These 31 development-only tables are a scope inventory, not an automatic migration list. Their feature flags, RPCs, policies, triggers, Storage dependencies and UI callsites must be reconciled independently.
