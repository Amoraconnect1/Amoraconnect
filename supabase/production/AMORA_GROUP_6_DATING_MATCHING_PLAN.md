# AmoraConnect Group 6 — Dating and Matching

**Prepared:** 2026-12-17  
**Status:** Group 6 implementation complete; final multi-account and runtime validation is reserved for the final testing group.

## Match profile data model

The existing `member_match_profiles` contract supports:
- Gender and relationship intention (serious, casual or both).
- Preferred genders and preferred relationship intentions.
- Interests (up to 12) and lifestyle tags (up to 8).
- Personality answers stored as a JSON object.
- Preferred age range (18–99) and optional maximum distance (1–5,000 km).
- A birth-date value used internally by recommendation scoring.

## Client work added

- Added Settings controls for gender, relationship intention, preferred genders, preferred intentions, age range, distance, interests, lifestyle tags and personality/connection questions.
- Added loading and owner-scoped upsert behavior for `member_match_profiles`.
- Added validation matching the database constraints: age bounds/order, distance bounds, at least one gender and intention preference, interest/tag limits.
- Personality responses are stored as a JSON object with stable keys: `weekend`, `communication`, `first_date`, `pace`.
- Updated the client asset versions and service-worker cache.

## DOB integrity protection

- The authoritative date of birth remains `private_user_details.date_of_birth`.
- Candidate SQL now synchronizes the recommendation helper's `member_match_profiles.birth_date` through a private SECURITY DEFINER trigger with fixed search_path.
- A BEFORE trigger overwrites member-supplied birth_date with the private DOB, preventing members from changing their age through the preferences row.
- Existing private DOB rows backfill missing match-profile rows so members can use recommendations without manually creating a hidden prerequisite row.

## Remaining Group 6 work

- [x] Review recommendation score weights and explain useful match reasons (40% interests, 30% personality, 15% lifestyle, 15% intentions).
- [x] Ensure age calculations and age preferences use only the authoritative private DOB; recommendations exclude profiles without a synced DOB.
- [x] Verify location distance uses approximate coordinates only when both members opt in; exact coordinates are never returned.
- [x] Add a member-facing compatibility explanation and a single positive-signal Daily Pick.
- [x] Review gender/preference edge cases and empty-profile behavior, including undisclosed-gender handling.
- [x] Harden like, pass, priority like, Super Like and match eligibility at the server boundary; full multi-account actor/concurrency tests remain open.
- Final multi-account actor-matrix and matching journey tests remain deferred to the final testing phase.

## Discover recommendation refinements — 2026-12-17

- The recommendation RPC now requires an authoritative DOB for both the viewer and candidates; profiles without a synced DOB are excluded rather than returned with unknown age.
- Gender preference filtering now treats undisclosed gender as eligible only when the other member accepts all three disclosed gender options; explicit narrowed preferences are respected symmetrically.
- Daily Pick is now a single top-ranked profile per day and is shown only when there is at least one positive compatibility signal.
- Discover cards explain the score and show specific shared-signal reasons; zero-signal cards no longer show a misleading 0% score.
- Advanced filters now apply gender (including non-binary), maximum age, country text, online status and verified status together with search. The refresh control is labelled accurately and reloads the latest eligible recommendations.
- The Discover page explains the 40/30/15/15 compatibility weights and clarifies that approximate distance is used only when both members opt in; exact coordinates are not shown.
- These are source changes only; final DOB, gender-preference, scoring, filter, block/incognito and daily-pick tests remain deferred.

## Like/pass eligibility hardening — 2026-12-17

- The like, Super Like and Priority Like RPCs now require the target to be present in the server-side recommendation result. This reuses the same authoritative age, gender, intention, incognito, block, discoverability and pass-exclusion contract instead of trusting a client-supplied profile ID.
- Incognito profiles remain eligible for reciprocal interaction only when they have already liked the current member, matching the recommendation visibility rule.
- Duplicate ordinary likes, Super Likes and Priority Likes now return an idempotent false result; a normal like cannot be silently upgraded to a different action.
- Pass now uses `send_amora_pass(uuid)` and shares the recommendation eligibility/serialization contract; Group 3 API hardening revokes direct pass INSERT/DELETE. Undo Pass remains a quota-limited, serialized RPC. The Discover client no longer runs a stale undefined match-list loop after a like succeeds.
- Full multi-account actor and concurrency tests remain deferred.

## Discover action controls and quotas — 2026-12-17

- Added member-facing Super Like and VIP/Premium-only Priority Like buttons, wired to their server-side RPCs.
- Added daily entitlement display for ordinary Likes, Super Likes, Priority Likes and Undo Passes; buttons disable when the applicable server-reported allowance is exhausted.
- Added an Undo last pass control, hidden from action when no pass exists and disabled when the member's daily undo allowance is exhausted.
- The entitlement summary now includes Priority Like usage and whether an undoable pass exists. The database override is in Group 6 bundle 06 after the `is_priority` column is added.
- Runtime and multi-account tests remain deferred.

## Entitlement RPC consistency fixes — 2026-12-17

- The final Group 6 override of `get_amora_entitlement_status()` now retains the app-maintenance and Discover-feature availability guards from the earlier version; later migration bundles must not silently remove those guards when replacing the function.
- The entitlement JSON now returns `has_undoable_pass`, derived from the signed-in member's own pass rows, so the client can correctly reveal the Undo last pass control. The prior override omitted this key and left the control permanently hidden.
- These are candidate SQL changes only. Verify the RPC JSON, disabled feature behavior, and Undo Pass journey during the final testing phase.

## Shared Like quota UI correction — 2026-12-17

- Corrected Discover's local entitlement counter so a successful Super Like or Priority Like also consumes one shared daily Like allowance, matching the server RPCs that create a `profile_likes` row for each action.
- The special-action counters still increment independently. Server-side quota enforcement remains authoritative; final UI/RPC consistency tests are deferred.

## Release boundary

No production database or member preference rows were changed. The UI depends on the Group 2/3 schema and helper migrations. The DOB synchronization and protection triggers are candidate SQL only.


## Personalized Discover integration

- Discover now calls `get_amora_recommendations()` rather than selecting raw profile rows directly.
- The client relies on the server-side recommendation contract for age/gender preferences, relationship-intention compatibility, interests, lifestyle/personality scoring, approximate-distance filtering, incognito visibility, blocks and seen-profile exclusions.
- Cards now show compatibility percentage, shared interests, match reasons, verified status and daily-pick marker when returned by the RPC.
- The client still uses the visibility-aware skin-selection RPC to apply the correct decorative overlay.
