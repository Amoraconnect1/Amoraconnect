import fs from "node:fs";
import path from "node:path";
import assert from "node:assert/strict";
const read = (p) => fs.readFileSync(p, "utf8");
const html = read("index.html");
const app = read("app.js");
const sw = read("service-worker.js");
const manifest = JSON.parse(read("manifest.webmanifest"));
const htmlIds = [...html.matchAll(/\bid=["']([^"']+)["']/g)].map((m) => m[1]);
assert.equal(new Set(htmlIds).size, htmlIds.length, "HTML contains duplicate IDs");
const appVersion = html.match(/app\.js\?v=(\d+)/)?.[1];
assert.ok(appVersion, "index.html must version app.js");
assert.ok(sw.includes('"./app.js?v=' + appVersion + '"'), "service worker must precache current app.js");
const filesBlock = sw.match(/const FILES = \[([\s\S]*?)\];/);
assert.ok(filesBlock, "service worker FILES list is missing");
const cachedFiles = [...filesBlock[1].matchAll(/["']\.\/([^"'?]+)(?:\?[^"']*)?["']/g)].map((m) => m[1]);
for (const file of cachedFiles) assert.ok(fs.existsSync(file), "Missing precached asset: " + file);
const localRefs = [...html.matchAll(/(?:src|href)=["']\.\/([^"'?#]+)(?:[?#][^"']*)?["']/g)].map((m) => m[1]);
for (const file of localRefs) assert.ok(fs.existsSync(file), "Missing HTML asset: " + file);
for (const icon of manifest.icons ?? []) {
  const src = icon.src.replace(/^\.\//, "");
  assert.ok(fs.existsSync(src), "Missing PWA icon: " + src);
}
assert.equal(manifest.display, "standalone", "PWA display must be standalone");
const tierSkins = {
  free: ["classic-crown","modern-edge","star-glow","cherry-blossom","golden-star","ice-crystal"],
  plus: ["pink-hearts","rose-dream","love-glow","neon-heart","purple-galaxy","velvet-bloom"],
  vip: ["royal-gold","dark-queen","golden-heart","neon-crown","fire-glow","black-luxury"],
  premium: ["crystal-aura","galaxy-dream","fire-phoenix","angel-wings","diamond-royale","aurora"]
};
const spriteFiles = { free:"free-skins.svg", plus:"plus-skins.svg", vip:"vip-skins.svg", premium:"premium-skins.svg" };
for (const [tier, ids] of Object.entries(tierSkins)) {
  assert.equal(ids.filter((id) => html.includes('data-skin-id="' + id + '"')).length, 6, tier + " collection must show six skins");
  const sprite = read(spriteFiles[tier]);
  for (const id of ids) {
    assert.ok(app.includes('"' + id + '": "' + tier + '"'), "Missing " + tier + " access mapping for " + id);
    assert.ok(sprite.includes('id="' + id + '"'), "Missing SVG sprite " + id);
  }
}
assert.ok(html.includes('data-skin-id="obsidian-diamond"'), "Obsidian Diamond card is missing");
assert.ok(html.includes("KSh70"), "Obsidian Diamond price is missing");
const sqlFiles = [];
function walk(dir) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) walk(full);
    else if (entry.name.endsWith(".sql")) sqlFiles.push(read(full));
  }
}
walk("supabase/migrations");
sqlFiles.push(read("supabase/dev/CORE_SCHEMA_SNAPSHOT.sql"));
sqlFiles.push(read("supabase/dev/CURRENT_PUBLIC_FUNCTIONS.sql"));
const sql = sqlFiles.join("\n");
const rpcNames = [...new Set([...app.matchAll(/\.rpc\(\s*["']([a-zA-Z0-9_]+)["']/g)].map((m) => m[1]))];
for (const name of rpcNames) assert.ok(sql.toLowerCase().includes("function public." + name.toLowerCase() + "("), "No SQL definition found for app RPC: " + name);
assert.ok(app.includes("const AMORA_PAGE_FEATURES"), "Client feature-route guards are missing");
for (const [page, key] of Object.entries({
  discover:"discover_enabled", moments:"moments_enabled", communities:"communities_enabled",
  amoraCommunityDetail:"communities_enabled", "group-dates":"group_dates_enabled",
  events:"events_enabled", "music-discovery":"music_enabled", plans:"premium_memberships_enabled"
})) {
  const pageToken = page.includes("-") ? '"' + page + '"' : page;
  assert.ok(app.includes(pageToken + ': "' + key + '"'), "Missing feature route guard: " + page);
}
assert.ok(app.includes("maintenance_mode"), "Maintenance mode is not wired into the app");
assert.ok(app.includes('input.value!=="maintenance_mode"'), "Owner settings must default maintenance mode to off");
assert.ok(html.includes('id="maintenance"'), "Member maintenance page is missing");
assert.ok(html.includes('value="maintenance_mode"'), "Owner maintenance switch is missing");
assert.ok(sql.includes("function public.is_amora_feature_enabled"), "Database feature guard is missing");
assert.ok(sql.includes("policy amora_maintenance_gate"), "Database maintenance RLS gate is missing");
assert.ok(sql.includes("function public.is_amora_app_available"), "Database maintenance helper is missing");
assert.ok(sql.includes("is_amora_feature_enabled('discover_enabled')"), "Discover server-side feature guard is missing");
assert.ok(sql.includes("is_amora_feature_enabled('communities_enabled')"), "Communities server-side feature guard is missing");
assert.ok(sql.includes("is_amora_feature_enabled('events_enabled')"), "Events server-side feature guard is missing");
assert.ok(sql.includes("is_amora_feature_enabled('group_dates_enabled')"), "Group Dates server-side feature guard is missing");
assert.ok(sql.includes("is_amora_feature_enabled('music_enabled')"), "Music server-side feature guard is missing");
assert.ok(sql.includes("policy amora_maintenance_gate_storage"), "Private storage maintenance gate is missing");
assert.ok(sql.includes("policy amora_feature_moments_storage"), "Moments storage feature gate is missing");
assert.ok(sql.includes("security_invoker=true"), "Public settings view must use invoker security");
assert.ok(sql.includes("function public.send_amora_like"), "Discover mutation guard migration is missing");
assert.ok(sql.includes("function public.amora_current_membership_plan"), "Owner premium entitlement migration is missing");
assert.ok(sql.includes("then 'premium' else coalesce"), "Owner accounts must receive free Premium entitlements");
assert.ok(sql.includes("p_response='accepted' and not public.is_amora_admin()"), "Group Date acceptance must respect the feature switch");
assert.ok(sql.includes("policy amora_feature_"), "Database feature RLS policies are missing");
assert.ok(sql.includes("function public.is_amora_staff_scope"), "Staff permission scope checker is missing");
assert.ok(sql.includes("function public.get_amora_staff_access"), "Staff access RPC is missing");
assert.ok(sql.includes("Support permission required"), "Support RPCs do not enforce staff support scope");
assert.ok(html.includes('value="support" checked'), "Support scope must remain available for staff");
for (const scope of ["moderation","verification","member_lookup","payments_view","health_view"]) {
  assert.ok(html.includes('value="' + scope + '" disabled'), "Unavailable staff scope must remain disabled: " + scope);
}
assert.ok(app.includes('rpc("get_amora_staff_access")'), "Client does not load staff permission scopes");
assert.ok(app.includes('id="staff-dashboard"') || app.includes('staff-dashboard'), "Staff workspace route is missing");
assert.ok(html.includes('id="staff-dashboard"'), "Staff workspace page is missing");
assert.ok(html.includes('id="amoraStaffDashboardNav"'), "Staff workspace navigation is missing");
const checkoutPath = "supabase/functions/initialize-paystack-payment/index.ts";
if (fs.existsSync(checkoutPath)) {
  const checkout = read(checkoutPath);
  assert.ok(checkout.includes('rpc("get_amora_public_settings")'), "Paystack checkout does not read platform flags");
  assert.ok(checkout.includes("platformSettings?.maintenance_mode"), "Paystack checkout does not enforce maintenance mode");
  assert.ok(checkout.includes("platformSettings?.premium_memberships_enabled"), "Paystack checkout does not enforce paid-membership settings");
  assert.ok(checkout.includes("amoraconnect-git-amora-prelaunch-amoraconnect.vercel.app"), "Paystack checkout does not allow the isolated preview origin");
  assert.ok(checkout.includes('callback_url: origin === "https://amoraconnect1.github.io"'), "Paystack callback does not preserve the GitHub Pages path");

} else {
  throw new Error("Tracked Paystack checkout source is missing");
}
const pushSubscriptionPath = "supabase/functions/manage-push-subscription/index.ts";
if (fs.existsSync(pushSubscriptionPath)) {
  const pushSubscription = read(pushSubscriptionPath);
  assert.ok(pushSubscription.includes("amoraconnect-git-amora-prelaunch-amoraconnect.vercel.app"), "Push subscription does not allow the isolated preview origin");
} else {
  throw new Error("Tracked push subscription source is missing");
}
const pushSenderPath = "supabase/functions/send-push-notification/index.ts";
if (fs.existsSync(pushSenderPath)) {
  const pushSender = read(pushSenderPath);
  assert.ok(pushSender.includes('rpc("get_amora_public_settings")'), "Push sender does not read platform settings");
  assert.ok(pushSender.includes('skipped: "maintenance_mode"'), "Push sender does not respect maintenance mode");
  assert.ok(pushSender.includes('skipped: "feature_disabled"'), "Push sender does not respect feature switches");
} else {
  throw new Error("Tracked push sender source is missing");
}
const webhookPath = "supabase/functions/paystack-webhook/index.ts";
if (fs.existsSync(webhookPath)) {
  const webhook = read(webhookPath);
  assert.ok(webhook.includes("process_amora_membership_payment"), "Paystack webhook must use atomic membership activation");
  assert.ok(webhook.includes("PAYSTACK_SECRET_KEY"), "Paystack webhook secret lookup is missing");
  assert.ok(webhook.includes("x-paystack-signature"), "Paystack webhook signature verification is missing");
} else {
  throw new Error("Tracked Paystack webhook source is missing");
}
const storageRefs = [...new Set([...app.matchAll(/storage\s*\.\s*from\s*\(["']([^"']+)["']/g)].map((m) => m[1]))];
const buckets = new Set(["avatars","moments","verification-selfies","chat-media","profile-media"]);
for (const bucket of storageRefs) assert.ok(buckets.has(bucket), "Storage bucket missing: " + bucket);
// Keep displayed membership prices, client configuration, and server-side checkout amounts aligned.
const expectedPlans = { free: 0, plus: 299, vip: 499, premium: 799 };
assert.ok(app.includes('const AMORA_PLAN_PRICES_KES = { free: 0, plus: 299, vip: 499, premium: 799 }'),
  "Client membership price map does not match the approved KES prices");
for (const [plan, price] of Object.entries(expectedPlans)) {
  assert.ok(html.includes('data-plan="' + plan + '"'), "Missing membership plan card: " + plan);
  assert.ok(html.includes('data-price-kes="' + price + '"'), "Displayed price does not match " + plan);
}
const checkoutSource = read("supabase/functions/initialize-paystack-payment/index.ts");
for (const [plan, price] of Object.entries({ plus: 299, vip: 499, premium: 799 })) {
  assert.ok(checkoutSource.includes(plan + ': { amountKes: ' + price + ', amountKobo: ' + (price * 100) + ' }'),
    "Paystack checkout amount does not match " + plan);
}
assert.ok(checkoutSource.includes('currency: "KES"'), "Paystack checkout must charge in KES");
const webhookSource = read("supabase/functions/paystack-webhook/index.ts");
assert.ok(webhookSource.includes('verified.data.currency !== "KES"'), "Webhook does not verify KES currency");
assert.ok(webhookSource.includes('Number(verified.data.amount) !== expectedKobo'), "Webhook does not verify the paid amount");
assert.ok(webhookSource.includes('ownerData.user.email.toLowerCase() !== String(verified.data.customer.email).toLowerCase()'),
  "Webhook does not verify the paying customer's email");
assert.ok(webhookSource.includes("process_amora_membership_payment"), "Webhook atomic membership processing is missing");

const deletionPath = "supabase/functions/delete-account/index.ts";
const deletionSource = read(deletionPath);
assert.ok(deletionSource.includes("amoraconnect-git-amora-prelaunch-amoraconnect.vercel.app"),
  "Account deletion CORS does not allow the protected pre-launch preview");
assert.ok(deletionSource.includes("auth.admin.deleteUser(user.id, false)"),
  "Account deletion must remove only the verified authenticated user");
assert.ok(deletionSource.includes("auth_time") && deletionSource.includes("10 * 60"),
  "Account deletion must require recent password reauthentication");
assert.ok(deletionSource.includes('body.confirmationPhrase !== "DELETE MY AMORA ACCOUNT"'),
  "Account deletion confirmation phrase is not enforced server-side");
assert.ok(deletionSource.includes("amora_list_owned_storage_objects"),
  "Account deletion must enumerate owned media before deleting the account");
assert.ok(html.includes('id="amoraDeleteAccountForm"') && html.includes('id="amoraDeleteAccountNoRefund"'),
  "Secure account deletion form or non-refundable purchase acknowledgement is missing");
assert.ok(app.includes('functions.invoke("delete-account"') && app.includes("auth.signInWithPassword"),
  "Client account deletion must reauthenticate and call the protected Edge Function");

const discoveryMigration = read("supabase/migrations/202612150017_discover_age_distance_preferences.sql");
assert.ok(html.includes("open the Support page and submit a ticket") &&
  html.includes("in-app support workflow"),
  "Help Centre must direct members to the existing in-app support ticket flow");
assert.ok(html.includes('id="amoraDiscoveryPreferencesForm"') &&
  html.includes('id="amoraPreferredMinAge"') &&
  html.includes('id="amoraPreferredMaxAge"') &&
  html.includes('id="amoraPreferredMaxDistance"') &&
  html.includes('id="amoraDiscoveryPreferencesStatus"'),
  "Discover age and distance preference controls are missing");
assert.ok(app.includes("user.user_metadata?.date_of_birth") &&
  app.includes("birthDateSync") &&
  app.includes("matchProfile?.birth_date || signupBirthDate"),
  "Required signup date of birth must populate the compatibility profile for age matching");
assert.ok(app.includes("async function loadAmoraDiscoveryPreferences()") &&
  app.includes('preferred_min_age: minAge') &&
  app.includes('preferred_max_age: maxAge') &&
  app.includes('preferred_max_distance_km: maxDistance') &&
  app.includes('loadAmoraDiscoveryPreferences().catch'),
  "Discover age and distance preferences must load and save");
assert.ok(discoveryMigration.includes("preferred_min_age") &&
  discoveryMigration.includes("preferred_max_age") &&
  discoveryMigration.includes("preferred_max_distance_km") &&
  discoveryMigration.includes("me.preferred_min_age") &&
  discoveryMigration.includes("me.preferred_max_distance_km") &&
  discoveryMigration.includes("candidate_shares_location"),
  "Discover migration must enforce age and privacy-aware distance preferences");
assert.ok(sw.includes('"./app.js?v=' + appVersion + '"'), "service worker must precache the current Discover preferences script");
assert.ok(html.includes('id="amoraSettingsVisibilityForm"') &&
  html.includes('id="amoraSettingsProfileVisibility"') &&
  html.includes('id="amoraSettingsVisibilityStatus"'),
  "Member profile privacy settings form is missing");
assert.ok(app.includes('async function loadAmoraSettingsVisibility()') &&
  app.includes('from("profiles")') &&
  app.includes("incognito_enabled: incognito.checked") &&
  app.includes("updated_at: new Date().toISOString()") &&
  app.includes('.eq("id", user.id).select("visibility, incognito_enabled")'),
  "Profile visibility and Incognito settings must load and save against the authenticated member profile");
assert.ok(app.includes('loadAmoraSettingsVisibility().catch'),
  "Profile privacy settings must load when Settings opens");
assert.ok(!html.includes("Preference controls to be added") &&
  !html.includes("More controls to be added"),
  "Settings must not present unimplemented controls as available features");

console.log("PASS: " + htmlIds.length + " unique HTML IDs, " + cachedFiles.length + " precached assets, " +
  Object.values(tierSkins).flat().length + " tier skins, " + rpcNames.length + " app RPC definitions, " +
  storageRefs.length + " storage buckets.");
