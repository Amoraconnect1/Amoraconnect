# AmoraConnect — 2026-12-17 Live Release Gate Recheck

**Branch:** `production-release-2026-12-16`  
**Production project:** `jxhisqoyacqxpgcadsom`  
**Development project:** `lirnvuitsjiwpumaugev`  
**Scope:** Read-only Supabase branch, migration, Edge Function and advisor recheck. No database, Storage, Auth, function deployment or billing changes were made.

## Environment isolation

- Production branch inventory contains only the default `main` branch; no isolated staging branch exists.
- The organization is on the Free plan. Supabase branch creation previously failed because branching requires Pro. The previously quoted branch compute rate was $0.01344/hour; no branch was created and no compute charge started.
- A local PostgreSQL/Supabase runtime is not available in the current execution environment. The existing development project is not a safe substitute for a fresh production-shaped baseline: it already contains its own 81-migration history and feature data/schema.
- Therefore Group 1 candidate SQL cannot be honestly called runtime-validated, and Groups 2+ cannot pass their staging gates yet.

## Fresh migration inventory

- Production still has 18 migrations, latest `20261215205605`.
- Development still has 81 migrations, including the development-only core snapshot and 80 post-baseline migrations, latest `20261216072912`.
- The histories are intentionally different. Do not replay the development history or fabricate migration-history rows in production.

## Fresh Edge Function inventory

Production: only `initialize-paystack-payment` and `paystack-webhook` are active.

Development: six functions are active: `initialize-paystack-payment`, `paystack-webhook`, `delete-account`, `manage-push-subscription`, `send-push-notification`, and `amora-turn-credentials`.

The four non-payment functions remain undeployed in production. This is intentional until their database prerequisites, secrets (names/status only), auth contracts and disposable-fixture tests are verified. Do not deploy them merely to make the inventory match.

## Fresh production security advisor snapshot

Observed at 2026-12-17 10:13 UTC:

- One INFO finding: `amora_global_settings` has RLS enabled and no policies. This is expected only while its access remains restricted to the intended RPC/view and explicit grants; recheck the final invoker-view design before rollout.
- One anon-callable SECURITY DEFINER warning: `get_amora_public_settings()`.
- Three authenticated-callable SECURITY DEFINER warnings: `are_users_blocked(uuid,uuid)`, `get_amora_public_settings()`, and `get_amora_visible_profile_memberships(uuid[])`.
- One Auth warning: leaked-password protection is disabled.
- These warnings are not proof of exploitability. The shared-routine review records caller checks and the invoker-view replacement dependency. Do not blindly revoke functions required by the client or change security mode without preserving their authorization contract.

## Fresh production performance advisor snapshot

- Two unindexed foreign keys: `amora_global_settings.updated_by` and `member_reports.reporter_id`.
- Two message RLS policies trigger per-row auth initialization-plan warnings.
- Three unused-index notices were reported. An unused-index notice is not a reason to drop an index without workload evidence.

## Fresh development advisor snapshot

- Ten RLS-enabled tables have no policies; these include admin/audit, risk, push, speed-date queue and entitlement-usage tables. This may be deliberate server-only/default-deny design. Confirm explicit grants and privileged RPC paths; do not add broad member policies to silence the advisor.
- One anon-callable SECURITY DEFINER warning: `is_amora_username_available(text)`.
- Sixty-three authenticated-callable SECURITY DEFINER warnings were reported. Many are intended member/admin RPCs. Review each body for internal actor/ownership checks and narrow EXECUTE grants; do not treat the count as sixty-three confirmed vulnerabilities.
- Leaked-password protection is also disabled in development.
- Forty-six unused-index notices were reported; no index was removed.

## Release decision

**No production rollout is approved by technical evidence yet.** The release remains blocked on an isolated production-baseline test database, migration replay, actor-level RLS/storage tests, Edge Function prerequisites and integration tests. The app's existing live Pages deployment is not evidence that this unreleased branch is production-compatible.

## Next safe actions

1. Obtain a staging environment that can be created under the current plan or explicitly authorize a Supabase plan upgrade after reviewing its recurring cost.
2. Generate timestamped migrations using the Supabase CLI in a proper local Supabase project; reconcile every migration against the live production catalog.
3. Replay on isolated production-shaped staging, run the full client/actor matrix and advisors, and only then prepare a separately reviewed production rollout.
4. Deploy the four missing Edge Functions only after their database and secret prerequisites and disposable-fixture tests pass.
5. Keep Group 10 browser/device/payment/account-deletion tests as the final phase, as requested.

