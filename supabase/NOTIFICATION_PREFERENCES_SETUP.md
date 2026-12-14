# Notification preferences — prelaunch implementation

## Member controls

The Settings page lets a member save preferences for:
- Likes and matches
- Messages
- Moments activity
- Communities and events
- Music discovery
- Optional Amora tips and product updates

Account security, sign-in, essential service, and important membership/payment notices remain enabled.

## Current backend coverage

The existing database currently supports only the `new_match` notification type. The staged migration enforces the likes/matches preference inside the existing match-notification trigger, so turning it off prevents new match inbox rows from being created for that member.

The other preference fields are stored now, but their event sources do not yet exist in the current notifications schema. They are not falsely represented as fully active; the Settings page explains that each will take effect as its corresponding notification event is connected.

This work does not implement browser push notifications or email/SMS delivery. It controls in-app notification creation.

## Deployment and testing

1. Apply `202612140020_notification_preferences.sql` to the disposable staging database after the earlier required migrations.
2. Confirm RLS is enabled and each authenticated user can only read/update their own preference row.
3. With two disposable accounts, turn off likes/matches for one account and create a mutual like. Confirm only the enabled recipient receives a `new_match` row.
4. Turn likes/matches back on and repeat. Confirm the next match notification is created.
5. Verify other categories save and reload across sessions. Do not claim those categories suppress notifications until their corresponding event sources are implemented.
6. Verify essential security and payment alerts are not blocked by these preferences.
7. Test the Settings UI on a small Android viewport and with keyboard navigation.

No migration has been applied to production. No live members or production data were changed.
