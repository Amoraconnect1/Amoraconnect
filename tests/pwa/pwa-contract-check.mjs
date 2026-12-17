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

assert.match(app, /register\("\.\/service-worker\.js\?v=28"\)/,
  "client registration URL must be versioned to trigger the updated worker");
assert.match(worker, /amora-shell-v56/,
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

console.log("PWA contract checks passed.");
