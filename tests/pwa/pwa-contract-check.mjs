import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const [html, app, worker, manifestText] = await Promise.all([
  readFile("index.html", "utf8"),
  readFile("app.js", "utf8"),
  readFile("service-worker.js", "utf8"),
  readFile("manifest.webmanifest", "utf8")
]);

const manifest = JSON.parse(manifestText);
const shellMatch = worker.match(/const APP_SHELL = \[([\s\S]*?)\];/);
assert.ok(shellMatch, "service worker must declare an explicit app shell");
const shell = [...shellMatch[1].matchAll(/"([^"]+)"/g)].map(match => match[1]);
const shellSet = new Set(shell);

for (const asset of [
  "./index.html",
  "./styles.css?v=51",
  "./premium.css?v=28",
  "./amora-homepage.css",
  "./discover.css?v=3",
  "./app.js?v=41",
  "./manifest.webmanifest"
]) {
  assert.ok(shellSet.has(asset), `app shell must precache ${asset}`);
}

assert.match(app, /register\("\.\/service-worker\.js\?v=29"\)/,
  "client registration URL must be versioned to trigger the updated worker");
assert.match(worker, /amora-shell-v57/,
  "cache name must change when the app shell changes");
assert.doesNotMatch(worker, /app\.js\?v=39/,
  "stale app.js cache key must not remain");
assert.match(worker, /request\.mode === "navigate"/,
  "navigation requests must have an offline fallback");
assert.match(worker, /caches\.match\(INDEX_URL\)/,
  "offline navigation must return the cached app entry point");
assert.match(worker, /key\.startsWith\("amora-shell-"\).*key\.startsWith\("amora-auth-"/s,
  "activation must only remove Amora-owned prior caches");

assert.equal(manifest.display, "standalone", "manifest must request standalone display");
assert.ok(manifest.start_url && manifest.scope, "manifest must declare start_url and scope");
for (const size of ["192x192", "512x512"]) {
  assert.ok(manifest.icons.some(icon => icon.sizes === size),
    `manifest must include a ${size} install icon`);
}


assert.match(html, /id="installAppButton"[^>]*type="button"/,
  "install control must be an explicit non-submit button");
assert.match(app, /window\.addEventListener\("beforeinstallprompt"[\s\S]*?event\.preventDefault\(\)[\s\S]*?deferredInstallPrompt = event/,
  "install prompt event must be captured for a user-initiated install");
assert.match(app, /installButton\.addEventListener\("click", async \(\) => \{[\s\S]*?deferredInstallPrompt\.prompt\(\)[\s\S]*?deferredInstallPrompt\.userChoice/,
  "install prompt must only be displayed after the visitor clicks the install control");
assert.match(app, /const isIOS = \/iphone\|ipad\|ipod\/i\.test\(window\.navigator\.userAgent\)[\s\S]*?Add to Home Screen/,
  "browsers without the native install prompt must receive platform-specific instructions");
assert.match(app, /window\.addEventListener\("appinstalled"[\s\S]*?installButton\.hidden = true[\s\S]*?deferredInstallPrompt = null/,
  "successful installation must hide the install control and clear the stale prompt");
assert.match(worker, /if \(request\.method !== "GET" \|\| new URL\(request\.url\)\.origin !== self\.location\.origin\)/,
  "service worker must not intercept non-GET or cross-origin requests");

console.log("PWA contract checks passed.");
