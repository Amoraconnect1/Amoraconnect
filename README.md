# Amora — Connect • Date • Belong

A mobile-friendly front-end starter for the Amora dating and social platform.

## Files
- `index.html` — website pages and layout
- `styles.css` — responsive styling
- `app.js` — navigation and preview form interactions
- `manifest.webmanifest` and `service-worker.js` — installable PWA foundation
- `assets/amora-mark.svg` — temporary vector brand mark

## Upload to GitHub
1. Download and extract `Amora_website_files.zip` on your device.
2. Open your `Amoraconnect` repository.
3. Choose **Add file** → **Upload files**.
4. Upload the extracted files and the `assets` folder (not the ZIP itself).
5. Commit the changes to the `main` branch.

Keep `index.html` in the repository root. Do not put all files inside an extra nested folder.

## Important status
This is a front-end preview, not a production dating service. Forms do not create real accounts and no member data is stored. Supabase authentication/database/storage, row-level security, moderation workflows, and Paystack server-side payment verification/webhooks must be configured before real users or payments are enabled.

Never put Paystack secret keys, Supabase service-role keys, or passwords in frontend files or GitHub.
