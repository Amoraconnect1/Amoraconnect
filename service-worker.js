const CACHE_NAME = "amora-shell-v60";
const APP_SHELL = [
  "./",
  "./index.html",
  "./styles.css?v=53",
  "./premium.css?v=28",
  "./amora-homepage.css",
  "./discover.css?v=3",
  "./app.js?v=44",
  "./manifest.webmanifest",
  "./amora-launch.svg",
  "./amora-icon-192.png",
  "./amora-icon-512.png",
  "./amora-logo.png",
  "./amora-home-hero.jpg",
  "./luxury-skins.svg",
  "./free-skins.svg",
  "./plus-skins.svg",
  "./premium-skins.svg",
  "./skin-art.svg"
];

const APP_SCOPE = self.registration.scope;
const INDEX_URL = new URL("./index.html", APP_SCOPE).href;

self.addEventListener("install", event => {
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE_NAME);
    await cache.addAll(APP_SHELL);
    await self.skipWaiting();
  })());
});

self.addEventListener("activate", event => {
  event.waitUntil((async () => {
    const keys = await caches.keys();
    await Promise.all(keys
      .filter(key =>
        (key.startsWith("amora-shell-") || key.startsWith("amora-auth-")) &&
        key !== CACHE_NAME
      )
      .map(key => caches.delete(key))
    );
    await self.clients.claim();
  })());
});

self.addEventListener("fetch", event => {
  const request = event.request;
  if (request.method !== "GET" || new URL(request.url).origin !== self.location.origin) {
    return;
  }

  if (request.mode === "navigate") {
    event.respondWith((async () => {
      try {
        const response = await fetch(request);
        if (response.ok) {
          const cache = await caches.open(CACHE_NAME);
          await cache.put(INDEX_URL, response.clone());
        }
        return response;
      } catch (error) {
        const cachedIndex = await caches.match(INDEX_URL);
        return cachedIndex || Response.error();
      }
    })());
    return;
  }

  event.respondWith((async () => {
    const cached = await caches.match(request);
    if (cached) return cached;
    return fetch(request);
  })());
});
