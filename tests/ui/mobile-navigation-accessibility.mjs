import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const [html, app, css, discoverCss] = await Promise.all([
  readFile("index.html", "utf8"),
  readFile("app.js", "utf8"),
  readFile("styles.css", "utf8"),
  readFile("discover.css", "utf8")
]);

assert.match(html, /id="menuToggle"[^>]*aria-controls="mainNav"[^>]*aria-expanded="false"/,
  "mobile menu trigger must identify its controlled navigation and initial state");
assert.doesNotMatch(html, /<\/article>\s*<\/article>\s*<article class="feature-card" id="notificationsCard">/,
  "dashboard message card must not leave an unmatched closing article before notifications");

assert.match(html, /id="menuToggle"[^>]*type="button"/,
  "mobile menu trigger must not submit a surrounding form");

assert.match(app, /function setMainMenuOpen\(open, restoreFocus = false\)/,
  "menu state changes must be centralized");
assert.match(app, /event\.key === "Escape"[\s\S]*?setMainMenuOpen\(false, true\)/,
  "Escape must close the open menu and restore focus to its trigger");
assert.match(app, /document\.addEventListener\("pointerdown"[\s\S]*?nav\.contains\(event\.target\)[\s\S]*?setMainMenuOpen\(false\)/,
  "outside pointer interaction must close the menu without closing on inside taps");
assert.match(app, /firstLink\?\.focus\(\)/,
  "opening the menu must move keyboard focus into navigation");
assert.match(app, /aria-label", open \? "Close navigation" : "Open navigation"/,
  "menu trigger label must reflect expanded state");
assert.match(app, /else control\.removeAttribute\("aria-current"\)/,
  "inactive quick-navigation controls must not claim current-page status");

assert.match(css, /\.nav button:focus-visible[\s\S]*?outline: 2px solid/,
  "navigation controls must have visible keyboard focus");
assert.match(css, /@media \(prefers-reduced-motion: reduce\)/,
  "reduced-motion preferences must be respected");
assert.match(css, /@media \(hover: none\) and \(pointer: coarse\)[\s\S]*?min-height: 44px/,
  "touch navigation targets must be at least 44px tall");


assert.match(app, /prefers-reduced-motion: reduce/,
  "hero slideshow must detect reduced-motion preference");
assert.match(app, /motionPreference\.matches/,
  "hero slideshow must not auto-advance when reduced motion is requested");
assert.match(app, /hero\?\.addEventListener\("mouseenter", stopTimer\)/,
  "hero slideshow must pause while pointer is over the hero");
assert.match(app, /hero\?\.addEventListener\("focusin", stopTimer\)/,
  "hero slideshow must pause while a user interacts with slide controls");
assert.match(app, /else dot\.removeAttribute\("aria-current"\)/,
  "inactive slide controls must not claim to be current");


assert.match(css, /\.moments-mobile-nav button[\s\S]*?min-width: 44px[\s\S]*?min-height: 44px/,
  "Moments bottom navigation must provide comfortable touch targets");
assert.match(discoverCss, /@media \(max-width: 380px\)[\s\S]*?\.discover-grid[\s\S]*?grid-template-columns: minmax\(0, 1fr\)/,
  "Discover cards must switch to a single column on very narrow screens");
assert.match(discoverCss, /\.discover-featured-card[\s\S]*?grid-template-columns: minmax\(0, 1fr\)/,
  "featured Discover cards must stack their content on narrow screens");

assert.match(css, /:where\([\s\S]*?button[\s\S]*?input[\s\S]*?textarea[\s\S]*?\):focus-visible[\s\S]*?outline: 2px solid/,
  "interactive controls must have a consistent visible keyboard focus indicator");

assert.match(css, /@media \(max-width: 680px\)[\s\S]*?input:not\(\[type="checkbox"\]\)[\s\S]*?font-size: 16px/,
  "mobile text inputs must use readable 16px text without changing checkbox/radio sizing");
assert.match(css, /@media\(max-width:680px\)[\s\S]*?\.feature-grid,\.profile-grid\{grid-template-columns:1fr\}/,
  "dashboard feature cards must stack into a single column on narrow mobile screens");

assert.match(css, /@media \(max-width: 680px\)[\s\S]*?select[\s\S]*?min-height: 44px/,
  "mobile select controls must have comfortable touch height");

const dashboardLoader = app.slice(
  app.indexOf("async function loadMemberDashboard"),
  app.indexOf("// AMORA PRIVATE MESSAGING")
);
assert.match(dashboardLoader, /if \(profileStatus\) \{[\s\S]*?\n    \}\s*\n\s*const matchesElement/,
  "match and notification counts must load independently of the optional profile-status element");
assert.match(dashboardLoader, /const matchesElement[\s\S]*?from\("matches"\)[\s\S]*?const notificationElement[\s\S]*?from\("notifications"\)/,
  "dashboard must query both match totals and unread notifications");
assert.match(html, /data-page="discover"/);
assert.match(html, /data-page="messages"/);
assert.match(html, /data-page="skins"/);
assert.match(html, /id="notifications"/);
assert.match(html, /<strong>All notifications<\/strong>[\s\S]*?data-page="notifications"/,
  "settings notification shortcut must open the notifications page, not the dashboard");
assert.match(app, /viewNotificationsButton\?\.addEventListener\("click"[\s\S]*?navigate\("notifications"\)[\s\S]*?loadNotifications\(session\.user\)/,
  "dashboard notification action must authenticate, navigate and load the current member notifications");

const momentFeedStart = app.indexOf("async function loadMoments(");
const momentFeedEnd = app.indexOf("// AMORA MOMENTS - FILE NAME AND FEED FILTERS", momentFeedStart);
assert.ok(momentFeedStart >= 0 && momentFeedEnd > momentFeedStart,
  "member Moments loader must remain identifiable for moderation regression checks");
const momentFeed = app.slice(momentFeedStart, momentFeedEnd);
assert.match(momentFeed, /from\("moments"\)[\s\S]*?eq\("moderation_status", "approved"\)/,
  "member Moments feed must not display posts awaiting moderation");
assert.match(momentFeed, /gt\("expires_at", new Date\(\)\.toISOString\(\)\)/,
  "member Moments feed must exclude expired posts");
const likedHighlights = app.slice(app.indexOf("const likedIds ="), app.indexOf("function loadMatchedConversations"));
assert.match(likedHighlights, /from\("moments"\)[\s\S]*?eq\("moderation_status", "approved"\)/,
  "Discover highlights must not expose Moments awaiting moderation");
assert.match(momentFeed, /from\("moment_comments"\)[\s\S]*?eq\("moment_id", moment\.id\)[\s\S]*?eq\("moderation_status", "approved"\)/,
  "member Moments feed must hide comments awaiting moderation");





const pageIds = new Set([...html.matchAll(/\bid="([^"]+)"/g)].map(match => match[1]));
const pageLinks = [...html.matchAll(/\bdata-page="([^"]+)"/g)].map(match => match[1]);
for (const pageId of pageLinks) {
  assert.ok(pageIds.has(pageId), `navigation/action target #${pageId} must exist in the document`);
}
assert.match(app, /event\.target\.closest\("\[data-page\]"\)[\s\S]*?navigate\(control\.dataset\.page\)/,
  "all page navigation actions must use the shared delegated navigation handler");
assert.match(app, /document\.querySelectorAll\("\[data-moment-filter\]"\)[\s\S]*?card\.hidden = !matches/,
  "Moments All, Photos, Videos and My Moments filters must update visible cards");
assert.match(app, /function applyDiscoverFilters\(\)[\s\S]*?card\.hidden = !\(genderMatch && ageMatch && countryMatch && onlineMatch && verifiedMatch && searchMatch\)[\s\S]*?discoverApplyFilters\?\.addEventListener\("click", applyDiscoverFilters\)/,
  "Discover filters must apply the current gender, age, location, online, verification and search criteria to cards");
assert.match(app, /discoverAdvancedToggle\?\.addEventListener\("click"[\s\S]*?discoverFilters.*?scrollIntoView/,
  "Advanced Filters control must take the visitor to the filter panel");
assert.match(app, /getElementById\("discoverSeeMore"\)\?\.addEventListener\("click", async \(\) => \{[\s\S]*?supabase\.auth\.getUser\(\)[\s\S]*?await loadDiscover\(user\)[\s\S]*?button\.disabled = false/,
  "Refresh suggestions control must authenticate and load the next Discover result set");
assert.match(html, /<input[^>]*type="checkbox"[^>]*id="discoverVerifiedOnly"/,
  "Discover must expose the implemented verification filter");
assert.match(app, /card\.dataset\.verified = profile\.is_verified \? "true" : "false"/,
  "Discover cards must derive verification state from the server-returned profile flag");

console.log("Mobile layout, navigation actions and keyboard accessibility checks passed.");
