import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import vm from "node:vm";

const source = await readFile("service-worker.js", "utf8");
const scope = "https://amora.example/app/";
const origin = new URL(scope).origin;
const stores = new Map();
const deleted = [];
const clients = { claimed: false, async claim() { this.claimed = true; } };
const cacheApi = {
  async open(name) {
    if (!stores.has(name)) stores.set(name, new Map());
    const store = stores.get(name);
    return {
      async addAll(urls) { for (const url of urls) store.set(new URL(url, scope).href, new Response("cached:" + url)); },
      async put(key, value) { store.set(typeof key === "string" ? new URL(key, scope).href : key.url, value); },
      async match(key) { return store.get(typeof key === "string" ? new URL(key, scope).href : key.url) || null; }
    };
  },
  async keys() { return [...stores.keys()]; },
  async delete(name) { deleted.push(name); return stores.delete(name); },
  async match(key) {
    const lookup = typeof key === "string" ? new URL(key, scope).href : key.url;
    for (const store of stores.values()) if (store.has(lookup)) return store.get(lookup);
    return null;
  }
};
const listeners = new Map();
const self = {
  registration: { scope },
  location: { origin },
  clients,
  skipWaitingCalled: false,
  addEventListener(name, callback) { listeners.set(name, callback); },
  async skipWaiting() { this.skipWaitingCalled = true; }
};
const network = { online: true, response: "network" };
const context = {
  self, caches: cacheApi, URL, Response,
  fetch: async () => {
    if (!network.online) throw new Error("offline");
    return new Response(network.response);
  },
  console
};
vm.runInNewContext(source, context);
const cacheName = source.match(/const CACHE_NAME = "([^"]+)"/)?.[1];
const files = [...(source.match(/const FILES = \[([\s\S]*?)\];/)?.[1] || "").matchAll(/"([^"]+)"/g)].map(m => m[1]);
assert.equal(cacheName, "amora-auth-v56", "worker must use the new Amora cache version");
assert.ok(files.includes("./index.html"), "worker must precache the app entry point");
assert.ok(files.includes("./app.js?v=41"), "worker must precache the current application script");

async function dispatchLifecycle(name) {
  let pending;
  listeners.get(name)({ waitUntil(promise) { pending = promise; } });
  assert.ok(pending, name + " handler must register waitUntil");
  await pending;
}

await dispatchLifecycle("install");
assert.equal(self.skipWaitingCalled, true, "install must activate the new worker promptly");
assert.ok(stores.get(cacheName).has(new URL("./index.html", scope).href), "install must cache the app entry point");

stores.set("amora-auth-old", new Map());
stores.set("amora-shell-old", new Map());
stores.set("unrelated-site-cache", new Map());
await dispatchLifecycle("activate");
assert.deepEqual(deleted.sort(), ["amora-auth-old", "amora-shell-old"].sort(),
  "activation must remove stale Amora caches only");
assert.ok(stores.has("unrelated-site-cache"), "activation must preserve caches owned by other apps");
assert.equal(clients.claimed, true, "activation must claim existing clients");

network.online = false;
let offlineNavigation;
listeners.get("fetch")({
  request: { method: "GET", url: scope + "discover", mode: "navigate" },
  respondWith(promise) { offlineNavigation = promise; }
});
assert.ok(offlineNavigation, "same-origin navigation must be handled");
assert.equal(await (await offlineNavigation).text(), "cached:./index.html",
  "offline navigation must return the cached app entry point");

network.online = true;
network.response = "fresh navigation";
let onlineNavigation;
listeners.get("fetch")({
  request: { method: "GET", url: scope + "messages", mode: "navigate" },
  respondWith(promise) { onlineNavigation = promise; }
});
assert.equal(await (await onlineNavigation).text(), "fresh navigation",
  "online navigation must prefer the network");
const cachedIndex = await cacheApi.match(new URL("./index.html", scope).href);
assert.equal(await cachedIndex.text(), "fresh navigation",
  "successful navigation must refresh the offline entry point");

let handled = false;
listeners.get("fetch")({
  request: { method: "POST", url: scope + "api", mode: "cors" },
  respondWith() { handled = true; }
});
assert.equal(handled, false, "non-GET requests must bypass service worker handling");
listeners.get("fetch")({
  request: { method: "GET", url: "https://cdn.example/image.jpg", mode: "no-cors" },
  respondWith() { handled = true; }
});
assert.equal(handled, false, "cross-origin requests must bypass service worker handling");
console.log("Amora service-worker runtime checks passed.");
