import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const [html, app, worker, manifestText] = await Promise.all([
  readFile("index.html", "utf8"),
  readFile("app.js", "utf8"),
  readFile("service-worker.js", "utf8"),
  readFile("manifest.webmanifest", "utf8")
]);

const manifest = JSON.parse(manifestText);
const filesMatch = worker.match(/const FILES = \[([\s\S]*?)\];/);
assert.ok(filesMatch, "service worker must declare its precache list");
const files = [...filesMatch[1].matchAll(/"([^"]+)"/g)].map(match => match[1]);
const fileSet = new Set(files);
const referencedAssets = [...html.matchAll(/(?:href|src)="([^"]+)"/g)]
  .map(match => match[1])
  .filter(asset => /\.(?:css|js|webmanifest)(?:\?|$)/.test(asset) &&
    !asset.startsWith("http://") && !asset.startsWith("https://") && !asset.startsWith("//"))
  .map(asset => asset.startsWith("./") ? asset : "./" + asset);

for (const asset of ["./index.html", ...referencedAssets]) {
  assert.ok(fileSet.has(asset), "service worker must precache current HTML asset " + asset);
}
assert.equal(referencedAssets.filter(asset => asset.startsWith("./app.js")).length, 1,
  "HTML must reference exactly one application script");
assert.ok(fileSet.includes("./app.js?v=41"), "precache must use the current app.js version");
assert.match(app, /\.register\(["']\.\/service-worker\.js\?v=28["']\)/,
  "client must register the current versioned service worker");
assert.match(worker, /const CACHE_NAME = "amora-auth-v56"/,
  "cache name must be bumped for the updated worker");
assert.match(worker, /request\.mode === "navigate"/,
  "navigation requests must use an offline fallback");
assert.match(worker, /caches\.match\(INDEX_URL\)/,
  "offline navigation must return the cached app entry point");
assert.match(worker, /key\.startsWith\("amora-auth-"\).*key\.startsWith\("amora-shell-"\)/s,
  "activation must only remove caches owned by Amora");
assert.match(worker, /new URL\(request\.url\)\.origin !== self\.location\.origin/,
  "cross-origin requests must bypass the service worker");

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
  "install prompt must only be displayed after a visitor clicks");
assert.match(app, /window\.addEventListener\("appinstalled"[\s\S]*?installButton\.hidden = true[\s\S]*?deferredInstallPrompt = null/,
  "successful installation must clear the stale prompt");
console.log("Amora PWA contract checks passed.");
