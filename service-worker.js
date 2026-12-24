const CACHE_NAME = "amora-auth-v68";

const FILES = [
  "./",
  "./index.html",
    "./amora-homepage.css",
  "./discover.css?v=3",
  "./chat-media.css?v=1",
  "./profile-media.css?v=1",
  "./admin-dashboard.css?v=5",
  "./amora-home-hero.jpg",
  "./styles.css?v=51",
  "./luxury-skins.svg",
  "./premium.css?v=28",
  "./app.js?v=55",
  "./manifest.webmanifest",
  "./amora-launch.svg",
  "./amora-icon-192.png",
  "./amora-icon-512.png",
  "./amora-logo.png"
];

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
          .filter(key => key !== CACHE_NAME)
          .map(key => caches.delete(key))
      )
    )
  );
  self.clients.claim();
});

self.addEventListener("fetch", event => {
  if (event.request.method !== "GET") return;

  event.respondWith(
    caches.match(event.request).then(
      cached => cached || fetch(event.request)
    )
  );
});
