# AmoraConnect Group 11 — Admin and Moderation

**Prepared:** 2026-12-17  
**Status:** Core admin, moderation, verification, support and member-lookup client workflows are implemented in the candidate branch; trusted owner provisioning, migration review and final authorization validation remain gated.

## Admin access model

- Admin visibility is controlled by the server-side `is_amora_admin()` RPC; a hidden client button is not the security boundary.
- Each privileged RPC independently checks `is_amora_admin()` or its specific staff scope (`support`, `member_lookup`, `moderation` or `verification`).
- Verification selfies remain in a private bucket and are exposed to the admin UI only through short-lived signed URLs.
- Staff permission changes, support replies and moderation actions are audited server-side.
- The exact production owner/admin Auth user ID still needs to be provisioned through the approved allowlist process before the dashboard becomes available to the owner.

## Client work added

- Added an Admin/Staff navigation entry shown only after `is_amora_admin()` or an explicit staff-scope check succeeds.
- Added a private admin dashboard with:
  - Payment/platform overview.
  - Member report review: reviewing, resolve, dismiss.
  - Identity verification: short-lived private selfie URL, approve/reject and review note.
  - Risk signal review: reviewed/action required.
  - Support tickets: reply and status change.
  - Recent admin activity log.
- All actions use the dedicated admin RPCs; the client does not write moderation state directly.
- Added responsive dashboard styling and updated the PWA asset cache.

## Remaining Group 11 work

- Provision and verify the actual owner/admin identity through the trusted production allowlist; do not hardcode a guessed UUID.
- Review and safely sequence the admin/staff, moderation, verification, member-lookup and social-content-reporting migrations against a faithful production-shaped database.
- Add report evidence and block/unmatch review context where the privacy model permits it.
- Define appeals and data-retention workflows for moderation decisions and reports.
- Add pagination and durable filters for larger moderation, support, activity and payment queues.
- Final actor-matrix and privileged-access tests remain deferred to the final testing phase.

## Payment queue pagination and least-privilege search — 2026-12-17

- Added an owner-admin-only `admin_list_membership_payments(status, search, limit, offset)` RPC. It returns only the payment fields needed for review, applies status/search filters server-side, clamps page size to 100 and returns a total count.
- The admin payment table now loads 25 rows per page with Previous/Next controls and server-side search by reference, plan, username or display name. Payment rows remain read-only.
- Candidate migration: `supabase/production/drafts/20261217_admin_payment_history_pagination_DRAFT.sql`. It must be sequenced after the admin authorization and membership payment schemas.
- No payment records or admin identity were changed. Final authorization and pagination tests remain deferred.

## Member report queue pagination — 2026-12-17

- Added an owner-admin/moderation-scoped `admin_list_member_reports_page` RPC with server-side status and search filters, a 50-row maximum page-size guard and total-count metadata.
- The report review panel now loads 25 reports per page with Previous/Next controls and server-side search across member labels, reporter labels, reason and details. Existing review actions remain RPC-only and audited.
- Candidate migration: `supabase/production/drafts/20261217_admin_member_report_pagination_DRAFT.sql`; it depends on the staff-scope authorization foundation and member-report schema.
- Other moderation/support/verification/activity queues still need their own pagination and filter coverage; final cross-role tests remain deferred.

## Support queue pagination — 2026-12-17

- Added `admin_list_support_tickets_page`, restricted to owner admins and support-scoped staff, with server-side status/search filters, total-count metadata and a 50-row maximum page size.
- The support workspace now loads 25 tickets per page and searches subject, member label, category and message. Reply/status actions still use the audited server RPC.
- The support pagination RPC is in the same candidate migration draft as member-report pagination; final scope, RLS and paging tests remain deferred.

## Admin activity history pagination — 2026-12-17

- Added owner-admin-only `admin_list_activity_log_page` with bounded page size, total count and server-side search across action, actor, ticket and status fields.
- The activity panel now loads 25 entries per page and supports Previous/Next and search without exposing activity history to scoped staff.
- The shared candidate migration `20261217_admin_member_report_pagination_DRAFT.sql` now contains member-report, support-ticket and admin-activity pagination RPCs; sequence after the admin/staff foundation and corresponding source tables.

## Privacy-safe report review context — 2026-12-17

- The paginated member-report RPC now includes only two relationship-context booleans: whether the reporter and reported member have a recorded match, and whether a block exists in either direction.
- The moderation UI shows these as review context without exposing message contents, private profile details or exact location data. Access remains owner-admin/moderation-scope only.

## Unified membership and paid-skin revenue totals — 2026-12-17

- The candidate owner-admin payment overview now aggregates successful/pending/failed/refunded/captured-unapplied counts and KES revenue across both membership payments and one-time skin purchases.
- Added separate paid-skin purchase count and revenue tiles; the detailed paginated transaction table remains membership-only and read-only.
- Updated the shared admin pagination migration draft to replace `admin_get_payment_overview()` while retaining its existing JSON fields for the dashboard.

## Release boundary

No admin identity, staff permission, moderation record, verification request, support ticket, global setting or production account was changed. The dashboard remains inaccessible until the server-side admin allowlist is correctly provisioned.


## Platform controls and staff access added

- Added owner-only platform setting toggles for Discover, Moments, Communities, Group Dates, Events, Music Discovery, paid memberships and maintenance mode.
- Settings are saved through `admin_set_global_settings(p_settings)`, which accepts only the eight allowlisted boolean keys.
- Added owner-only staff permission management with UUID validation, role selection, scope allowlist, revoke action and permission audit history.
- Maintenance mode defaults to off when no explicit setting exists; enabling it requires a confirmation prompt.
- Staff roles/scopes are assigned and revoked through server RPCs; no direct table writes from the client.


## Moment content moderation added

- Added pending Moment and pending comment list RPCs for owner admins and explicitly moderation-scoped staff.
- Added approve/reject RPCs for Moments and comments with bounded review notes.
- Added a dedicated content moderation audit table and owner-only audit-list RPC.
- Added admin-only signed-media read policy for private Moment media.
- Added dashboard panels for pending Moment media, comments and moderation audit history.
- Candidate SQL is wrapped in a transaction and uses fixed search_path SECURITY DEFINER functions with explicit EXECUTE grants.


## Community, event and music moderation added

- Added moderation status/reviewer metadata to community posts, events and music shares.
- New social content defaults to pending; RLS exposes only approved content to other members while authors retain visibility of their own submissions.
- Added a pending social-content queue and approve/reject RPC with audit logging for owner admins and moderation-scoped staff.
- Added moderation indexes for the three queues and a dashboard review panel.


- New communities also enter the pending queue. The join RPC rejects unapproved/rejected communities for non-owners, and the admin social queue includes community approvals.


- Updated event RSVP and community-post creation RPCs to enforce moderation state server-side, so a hidden pending event/community cannot be joined or posted to by guessing its ID.
- Event RSVP counts now include only approved, upcoming events.


## Scoped support workspace

- The Admin navigation recognizes scoped staff through `get_amora_staff_access()` and exposes only their assigned workspace panels.
- Support-only staff see only the support-ticket section and can reply/update ticket status through support-scoped RPCs.
- Admin-only payment, global settings, staff management, verification, moderation and activity sections remain hidden from support staff; the server RPCs remain the actual authorization boundary.


## Payment reporting presentation and workflow update — 2026-12-17

- Replaced the raw payment JSON dump in the admin overview with summary tiles for successful KES receipts, month-to-date receipts, successful/pending/failed/refunded counts and captured-but-unapplied payments.
- Added a recent membership-payment table with local status filtering and search by member label, plan or payment reference.
- The view remains reachable only after owner-admin access is verified. Support-only staff do not load the payment overview.
- Payment rows remain read-only; no refund, edit or status mutation controls were added.
- Candidate `admin_get_payment_overview()` now returns a captured-but-unapplied count.

## Additional Group 11 gaps confirmed

- Community and event moderation queue foundations exist in the candidate SQL/client; reporting by ordinary members for a specific community post or event still needs a clear report-subject model and review workflow.
- The first trusted owner-admin identity is not provisioned in production and must not be guessed.
- Candidate migrations and RPCs are not installed in production. The UI must not be treated as proof of authorization until cross-role RLS/RPC tests pass.
- Member lookup, appeals and retention workflows remain open.


## Moderation queue usability update — 2026-12-17

- Added local search and status filters to the member-report queue (pending, reviewing, resolved, dismissed).
- Search covers reported member, reporter, reason, details and status.
- Review actions still use the server-side `admin_review_member_report` RPC; the client does not mutate report rows directly.
- Added responsive table styling for payment reporting and report review controls.
- Current shell: `amora-shell-v80`, `app.js?v=64`, `styles.css?v=66`, service-worker registration `?v=52`.


## Least-privilege member lookup added — 2026-12-17

- Added draft RPC `admin_search_members(text, integer)`, dependent on the approved admin/staff authorization foundation.
- Access is limited to owner admins or staff explicitly granted the `member_lookup` scope.
- Searches only username/display name, requires at least two characters and returns at most 50 results.
- Returns only member UUID, username, display name, join date, discoverability and visibility.
- Does not return email, date of birth, phone, private profile details or payment information.
- Added a dedicated staff workspace view for the `member_lookup` scope. Support-only staff remain restricted to support tickets; combined support/member-lookup staff see only those two panels.
- Added a candidate SQL draft at `supabase/production/drafts/20261217_admin_member_lookup_DRAFT.sql`.
- Updated shell to `amora-shell-v82`, `app.js?v=66`, `styles.css?v=66`, service-worker registration `?v=54`.

This is a draft permission path. It must be tested against the full staff permission schema and production-shaped database before use; no staff permission was granted and no production member data was queried.


## Scoped moderation and verification access added — 2026-12-17

- Added a candidate migration that permits only explicitly scoped staff to use moderation and verification RPCs:
  - `moderation`: member reports, risk flags, Moments/comments, community/event/music content queues and moderation audit.
  - `verification`: pending verification queue and approve/reject actions.
- Updated the private Moments Storage read policy to permit owner admins and moderation-scoped staff only.
- Updated the staff workspace to show only panels allowed by the returned scopes. It does not expose payment reporting, global settings or staff-permission management to scoped staff.
- Support, member lookup, moderation and verification scopes can be combined; only their permitted panels are shown.
- Added `supabase/production/drafts/20261217_admin_staff_scope_enforcement_DRAFT.sql`.
- Migration order: admin/staff foundation first, content moderation tables/RPCs next, then this scope-enforcement draft.
- Current shell: `amora-shell-v83`, `app.js?v=67`, `styles.css?v=66`, service-worker registration `?v=55`.

No staff permissions were assigned, no private media was accessed, and no production RPC grants or Storage policies were changed. Cross-role security validation remains a final testing requirement.


## Member reports for social content added — 2026-12-17

- Added a private report dialog for communities, community posts and events.
- Reports capture a controlled reason category and optional bounded details; members cannot report their own content or create duplicate open reports for the same subject.
- Added a candidate `amora_social_content_reports` table with reporter/owner anonymization on account deletion and a separate review audit table.
- Added moderation-scoped queue and review RPCs. Queue entries include a safe subject label, report reason, reporter/owner labels and status.
- Added the admin Social Content Reports panel with review, resolve and dismiss actions.
- Moderation staff can see this panel only through the explicit `moderation` scope; ordinary members cannot read the report queue.
- Added `supabase/production/drafts/20261217_social_content_reporting_DRAFT.sql`.
- Current shell: `amora-shell-v84`, `app.js?v=68`, `styles.css?v=67`, service-worker registration `?v=56`.

The report table, RPCs and client are candidate-only. They have not been applied to a database or used to process real reports.


## Social content report queue integrated — 2026-12-17

- Added a separate report workflow for communities, community posts and events, rather than conflating reports about content with reports about member accounts.
- Moderation staff can review these reports using dedicated RPCs; review actions write an audit row.
- Report subjects are retained as typed IDs without a cascading foreign key, while reporter and reported-owner links are anonymized on account deletion.
- The moderation workspace includes the new queue and remains unavailable to ordinary members and support-only staff.


## Member lookup reason and audit controls — 2026-12-17

- Member lookup now requires a 5–300 character reason for each search.
- The candidate RPC writes one audit row per returned member, recording the staff actor, accessed member, reason and timestamp.
- Audit records are private to the service role; an owner-admin-only RPC lists the most recent entries.
- Added an owner-only Member Lookup Audit panel. Staff with only the `member_lookup` scope cannot view the audit panel.
- Updated `20261217_admin_member_lookup_DRAFT.sql` with the audit table and restricted audit-list RPC.
- Current shell: `amora-shell-v85`, `app.js?v=69`, `styles.css?v=67`, service-worker registration `?v=57`.


## Verification scope storage and profile-trigger alignment — 2026-12-17

- Extended the candidate private verification-selfie Storage read policy to owner admins and verification-scoped staff only.
- Updated the verified-badge protection trigger so a verification-scoped staff member can change the flag only through the guarded verification review RPC; ordinary authenticated members remain blocked.
- This closes the server-side gap between the new scoped verification UI and the private selfie/profile update policies.
- The changes are in `20261217_admin_staff_scope_enforcement_DRAFT.sql`; production Storage policies and triggers remain unchanged.
