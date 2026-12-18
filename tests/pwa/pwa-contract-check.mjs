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

const referencedLocalAssets = [...html.matchAll(/(?:href|src)="([^"]+)"/g)]
  .map(match => match[1])
  .filter(asset => /\\.(?:css|js|webmanifest)(?:\\?|$)/.test(asset) && !/^(?:https?:)?\\/\\//.test(asset))
  .map(asset => asset.startsWith("./") ? asset : `./${asset}`);
for (const asset of ["./index.html", ...referencedLocalAssets]) {
  assert.ok(shellSet.has(asset), `app shell must precache current HTML asset ${asset}`);
}
assert.equal(referencedLocalAssets.filter(asset => asset.startsWith("./app.js")).length, 1,
  "HTML must reference exactly one application script");

assert.match(app, /\\.register\\(["']\\.\\/service-worker\\.js\\?v=\\d+["']\\)/,
  "client must register a versioned service worker URL");
const cacheNameMatch = worker.match(/const CACHE_NAME = "([^"]+)"/);
assert.ok(cacheNameMatch && cacheNameMatch[1].startsWith("amora-shell-"),
  "cache name must use the Amora shell namespace");
assert.equal(shell.filter(asset => asset.startsWith("./app.js?v=")).length, 1,
  "service worker must precache exactly one versioned application script");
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
