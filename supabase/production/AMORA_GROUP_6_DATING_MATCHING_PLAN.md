# AmoraConnect Group 6 — Dating and Matching

**Prepared:** 2026-12-17  
**Status:** Preferences UI and data contract implemented; recommendation tuning and final validation remain open.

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

- Review recommendation score weights and ensure they explain useful match reasons.
- Ensure age calculations and age preferences use only the authoritative private DOB.
- Verify location distance only uses approximate coordinates and respects both members' sharing settings.
- Add a member-facing compatibility explanation and safe daily-pick display.
- Review gender/preference edge cases and empty-profile behavior.
- Review likes, passes, priority likes, super-likes, undo-pass and match creation for idempotency and block handling.
- Final multi-account actor-matrix and matching journey tests remain deferred to the final testing phase.

## Release boundary

No production database or member preference rows were changed. The UI depends on the Group 2/3 schema and helper migrations. The DOB synchronization and protection triggers are candidate SQL only.


## Personalized Discover integration

- Discover now calls `get_amora_recommendations()` rather than selecting raw profile rows directly.
- The client relies on the server-side recommendation contract for age/gender preferences, relationship-intention compatibility, interests, lifestyle/personality scoring, approximate-distance filtering, incognito visibility, blocks and seen-profile exclusions.
- Cards now show compatibility percentage, shared interests, match reasons, verified status and daily-pick marker when returned by the RPC.
- The client still uses the visibility-aware skin-selection RPC to apply the correct decorative overlay.
