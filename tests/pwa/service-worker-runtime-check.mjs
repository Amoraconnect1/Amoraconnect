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
      async put(key, value) { store.set(key, value); },
      async match(key) { return store.get(typeof key === "string" ? key : key.url) || null; }
    };
  },
  async keys() { return [...stores.keys()]; },
  async delete(name) { deleted.push(name); return stores.delete(name); },
  async match(key) {
    const lookup = typeof key === "string" ? key : key.url;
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
const shellMatch = source.match(/const APP_SHELL = \\[([\\s\\S]*?)\\];/);
const shellAssets = shellMatch
  ? [...shellMatch[1].matchAll(/"([^"]+)"/g)].map(match => match[1])
  : [];
const appScript = shellAssets.find(asset => asset.startsWith("./app.js?v="));
assert.ok(cacheName && cacheName.startsWith("amora-shell-"), "worker must declare an Amora shell cache");
assert.ok(appScript, "worker must precache a versioned app.js asset");

async function dispatchLifecycle(name) {
  let pending;
  listeners.get(name)({ waitUntil(promise) { pending = promise; } });
  assert.ok(pending, name + " handler must register waitUntil");
  await pending;
}

await dispatchLifecycle("install");
assert.equal(self.skipWaitingCalled, true, "install must activate the new worker promptly");
assert.ok(stores.get(cacheName).has(new URL("./index.html", scope).href), "install must cache the app entry point");
assert.ok(stores.get(cacheName).has(new URL(appScript, scope).href), "install must cache the current application script");

stores.set("amora-shell-old", new Map());
stores.set("amora-auth-old", new Map());
stores.set("unrelated-site-cache", new Map());
await dispatchLifecycle("activate");
assert.deepEqual(deleted.sort(), ["amora-auth-old", "amora-shell-old"].sort(),
  "activation must remove only stale Amora-owned caches");
assert.ok(stores.has("unrelated-site-cache"), "activation must preserve caches owned by other apps");
assert.equal(clients.claimed, true, "activation must claim existing clients");

let navigationResponse;
let navigationPromise;
network.online = false;
listeners.get("fetch")({
  request: { method: "GET", url: scope + "discover", mode: "navigate" },
  respondWith(promise) { navigationPromise = promise; }
});
assert.ok(navigationPromise, "same-origin navigation must be handled");
navigationResponse = await navigationPromise;
assert.equal(await navigationResponse.text(), "cached:./index.html",
  "offline navigation must return the cached app shell");

network.online = true;
network.response = "fresh navigation";
let onlineNavigation;
listeners.get("fetch")({
  request: { method: "GET", url: scope + "messages", mode: "navigate" },
  respondWith(promise) { onlineNavigation = promise; }
});
assert.equal(await (await onlineNavigation).text(), "fresh navigation",
  "online navigation must prefer the network response");
const cachedIndex = await cacheApi.match(new URL("./index.html", scope).href);
assert.equal(await cachedIndex.text(), "fresh navigation",
  "successful navigations must refresh the offline entry point");

let ignored = false;
listeners.get("fetch")({
  request: { method: "POST", url: scope + "api", mode: "cors" },
  respondWith() { ignored = true; }
});
assert.equal(ignored, false, "non-GET requests must bypass the service worker cache strategy");
listeners.get("fetch")({
  request: { method: "GET", url: "https://cdn.example/image.jpg", mode: "no-cors" },
  respondWith() { ignored = true; }
});
assert.equal(ignored, false, "cross-origin requests must bypass the service worker cache strategy");

console.log("Service worker install, activation, cache isolation and offline navigation runtime checks passed.");
