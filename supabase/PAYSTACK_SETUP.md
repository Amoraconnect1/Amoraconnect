# AmoraConnect Paystack — development checklist

## Current state
- Paystack checkout and webhook source are tracked on `amora-prelaunch`.
- Both functions are deployed to the separate free development Supabase project only.
- The development database has the payment migrations, required service-role grants, and an atomic membership-payment RPC.
- The production Paystack functions, database, webhook and public site have not been changed by this work.

## Development secrets
In the **development** Supabase project, add this secret using Supabase Project Settings → Edge Functions → Secrets:

- `PAYSTACK_SECRET_KEY`: use a Paystack **TEST** secret key only.

Never paste any secret key into chat or commit it to GitHub.

Never paste the key into GitHub, source code, screenshots, or ChatGPT. The live secret must remain in the production project's secret store and must not be copied into development.

## Development preview and Auth redirects
The branch preview is `https://amoraconnect-git-amora-prelaunch-amoraconnect.vercel.app`. In the development Supabase project, add this URL (and its wildcard path) under Authentication → URL Configuration → Redirect URLs. Keep the production site's redirect settings separate.

The development checkout and push-subscription Edge Functions allow this preview origin. The checkout callback returns to the same preview origin after Paystack.

## Development webhook
Use this endpoint only in Paystack **Test mode**:

`https://lirnvuitsjiwpumaugev.supabase.co/functions/v1/paystack-webhook`

Keep the existing production webhook separate:

`https://jxhisqoyacqxpgcadsom.supabase.co/functions/v1/paystack-webhook`

Do not replace the production webhook while testing. Set the development callback URL to the eventual private preview origin before testing checkout.

## Amounts and verification
- Plus: KSh299 → Paystack amount 29900
- VIP: KSh499 → Paystack amount 49900
- Premium: KSh799 → Paystack amount 79900
- Obsidian Diamond skin: KSh70 → Paystack amount 7000

The webhook checks the signature, verifies the transaction with Paystack, and matches the currency, amount and account email. Membership activation is performed by `process_amora_membership_payment`, which locks the pending payment row and updates the payment and subscription in one transaction. Duplicate webhooks do not activate a second subscription.

A failed Obsidian Diamond attempt can be retried. A pending attempt is kept locked to prevent duplicate charges until it is resolved.

## Test sequence
1. Add the test secret to the development project.
2. Configure the development webhook in Paystack Test mode.
3. Use a development-only app preview and a test account.
4. Test a successful membership checkout and a failed/cancelled checkout.
5. Confirm the payment row and 30-day subscription on the development database.
6. Test a successful and failed Obsidian Diamond purchase, including retry after failure.
7. Confirm duplicate webhook delivery does not duplicate or extend the subscription.

Do not use a live key or real money for these tests. Production launch requires a separate explicit approval.
