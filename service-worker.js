const CACHE_NAME = "amora-auth-v56";

const FILES = [
  "./",
  "./index.html",
  "./amora-homepage.css",
  "./discover.css?v=3",
  "./amora-home-hero.jpg",
  "./styles.css?v=51",
  "./luxury-skins.svg",
  "./premium.css?v=28",
  "./app.js?v=41",
  "./manifest.webmanifest",
  "./amora-launch.svg",
  "./amora-icon-192.png",
  "./amora-icon-512.png",
  "./amora-logo.png"
];

const INDEX_URL = new URL("./index.html", self.registration.scope).href;

self.addEventListener("install", event => {
  event.waitUntil(
    caches.open(CACHE_NAME).then(cache => cache.addAll(FILES))
  );
  self.skipWaiting();
});

self.addEventListener("activate", event => {
  event.waitUntil(
    caches.keys().then(keys =>
      Promise.all(
        keys
          .filter(key =>
            (key.startsWith("amora-auth-") || key.startsWith("amora-shell-")) &&
            key !== CACHE_NAME
          )
          .map(key => caches.delete(key))
      )
    )
  );
  self.clients.claim();
});

self.addEventListener("fetch", event => {
  const request = event.request;
  if (request.method !== "GET" || new URL(request.url).origin !== self.location.origin) return;

  if (request.mode === "navigate") {
    event.respondWith(
      fetch(request).then(async response => {
        if (response && response.ok) {
          const cache = await caches.open(CACHE_NAME);
          await cache.put(INDEX_URL, response.clone());
        }
        return response;
      }).catch(async () => (await caches.match(INDEX_URL)) || Response.error())
    );
    return;
  }

  event.respondWith(
    caches.match(request).then(cached => cached || fetch(request))
  );
});
