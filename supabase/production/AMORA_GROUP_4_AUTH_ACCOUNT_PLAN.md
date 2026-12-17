# AmoraConnect Group 4 — Authentication and Account Management

**Prepared:** 2026-12-17  
**Status:** Client implementation started; backend deployment and final validation remain gated.

## Existing Auth foundation

- Supabase Auth uses persistent sessions, automatic token refresh and URL session detection.
- Signup captures username, display name, date of birth and selected plan metadata.
- The database signup trigger validates username, real calendar DOB and 18+ age, then creates the profile and private DOB record atomically.
- Login uses email/password and handles unconfirmed-email and invalid-credential errors.
- Members can request a new confirmation email.
- Member session changes update navigation and load the member dashboard, profile, matches, skins, Moments and presence.

## Client account-security work added

- Forgot-password action on the login page using `resetPasswordForEmail`.
- Recovery route and form for setting a new password after the emailed recovery link.
- Change-password form in Settings with minimum length and confirmation matching.
- Change-email form in Settings using Supabase email-change confirmation flow.
- Global sign-out control using `signOut({ scope: "global" })`.
- Settings now displays the signed-in email, email-confirmation state and current-device session status; it refreshes on session restore and auth-state changes.
- Signup, confirmation resend, password recovery and email-change redirects use the current page path so the GitHub Pages `/Amoraconnect/` base path is preserved.
- Accessible loading/disabled states and user-facing success/error messages.
- Versioned app shell assets and service-worker registration so clients fetch the updated HTML/JS/CSS.

## Account deletion safeguards

- Edge Function verifies the JWT with Auth, checks a recent authentication event, and requires the exact account email and typed confirmation phrase.
- Storage inventory and cleanup run server-side with the service-role key; files are removed before hard-deleting the Auth user.
- Upload locking now has a 30-minute lease, request-scoped renewal and safe expired-lock recovery after a crashed Edge Function.
- Production Vercel origin is included in the CORS allowlist.
- Payment history is retained with user linkage nulled; report evidence is retained only in anonymized form under the approved retention policy.
- The visible account-deletion UI remains intentionally gated until the Edge Function and migrations are deployed and verified. Do not show a destructive action that cannot yet complete safely.

## Remaining account work

- Integrate the account-deletion UI only after the backend release gate passes.
- Verify global sign-out behavior across active sessions in the final testing phase; the signed-in email/confirmation/current-device status display is now implemented.
- Review password recovery and email-change redirect allowlists against all intended production origins.
- Confirm Auth provider settings, email templates, rate limits, SMTP and redirect URL allowlists in the Supabase dashboard before launch; no Auth settings were changed.
- Confirm the client handles email change requiring both old/new email confirmation when Supabase secure email change is enabled.
- Confirm password recovery sessions route to the reset form after redirect on both Vercel and GitHub Pages.
- Final browser/device and real email delivery tests remain in the final testing phase.

## Release boundary

No production Auth configuration, email template, redirect allowlist, Edge Function, migration, user session or account record was changed. The UI additions are on the development branch only. The account-deletion UI is deliberately not enabled before backend deployment and verification.
