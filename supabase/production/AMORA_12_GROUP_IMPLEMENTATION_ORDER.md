# AmoraConnect — Agreed 12-Group Implementation Order

**Owner-agreed order:** 2026-12-17  
**Purpose:** Regroup the remaining prelaunch implementation work by similarity and difficulty. This is the active engineering order for the current development branch. It does not replace the older 10-group release verification checklist, which tracks production-readiness evidence.

1. **PWA and interface improvements** — mobile navigation, accessibility, responsive layouts, install/offline shell and core member UI.
2. **Database and architecture** — schema domains, relationships, migration ordering, client contracts and data integrity.
3. **Security and permissions** — RLS, grants, Storage policies, authorization helpers, least privilege and privacy boundaries.
4. **Authentication and accounts** — signup, email confirmation, login/session, profile bootstrap, recovery and account deletion.
5. **Member profiles** — profile editing, gallery, public details, skins, verification display and profile visibility.
6. **Dating and matching** — preferences, recommendations, likes, matches, priority actions, passes, compatibility and location privacy.
7. **Notifications** — in-app inbox, preferences, quiet hours, push subscription and delivery lifecycle.
8. **Messaging** — text/media/voice notes, read receipts, reactions, search, pagination, realtime and calls.
9. **Moments and social features** — Moments, communities, events, group dates and music discovery.
10. **Payments and subscriptions** — Paystack lifecycle, entitlements, renewals, receipts, retention and refunds policy.
11. **Admin and moderation** — admin/staff access, safety queues, identity verification, support, reports, risk, settings and audit.
12. **Final testing, bug fixing and launch preparation** — complete automated/manual regression, multi-account journeys, production-shaped checks, approval, merge and publishing.

## Working rules

- Continue automatically from one task to the next; do not pause for routine confirmation.
- Use development branch and candidate migrations only unless the owner explicitly approves production changes.
- Do not run the full regression/test phase until Group 12.
- Basic static reasoning and safe code review are still allowed during implementation; do not label a feature verified without final test evidence.
- No real payment, production data mutation, migration deployment, Edge Function deployment or publishing without explicit owner approval.
- A group is not complete merely because a plan document or UI exists; unresolved prerequisites and release gates must remain visible.

## Current implementation notes

- Group 1 PWA/interface changes are implemented on the development branch; final regression remains deferred.
- Group 2 has a database architecture blueprint; detailed dependency graph and migration/staging reconciliation remain open.
- Groups 5–11 have active implementation plans and partial client/backend work recorded in their respective plan documents.
- Group 12 remains deliberately deferred.
