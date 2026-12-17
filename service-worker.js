const CACHE_NAME = "amora-auth-v149";

const FILES = [
  "./",
  "./index.html",
    "./amora-homepage.css",
  "./amora-modern.css?v=4",
  "./discover.css?v=5",
  "./amora-home-hero.jpg",
  "./styles.css?v=83",
  "./luxury-skins.svg",
  "./free-skins.svg",
  "./plus-skins.svg",
  "./vip-skins.svg",
  "./premium-skins.svg",
  "./premium.css?v=28",
  "./app.js?v=131",
  "./messages-experience.js?v=1",
  "./verification.css?v=3",
  "./dating-layout.css?v=4",
  "./amora-dating-refresh.css?v=1",
  "./amora-feature-experience.css?v=3",
  "./amora-tinder-dark.css?v=9",
  "./amora-app-shell.css?v=2",
  "./manifest.webmanifest",
  "./amora-launch.svg?v=2",
  "./amora-mark.svg?v=2",
  "./icon.svg",
  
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


// Web Push display handler. The server must send a valid Web Push payload.
self.addEventListener("push", event => {
  let payload = {};
  try { payload = event.data ? event.data.json() : {}; }
  catch { payload = { body: event.data?.text() || "" }; }
  const title = typeof payload.title === "string" ? payload.title.slice(0, 90) : "Amora update";
  const body = typeof payload.body === "string" ? payload.body.slice(0, 220) : "You have a new notification.";
  const page = ["notifications","discover","messages","moments","communities","events","music-discovery"].includes(payload.page)
    ? payload.page : "notifications";
  event.waitUntil(self.registration.showNotification(title, {
    body,
    icon: "./amora-launch.svg?v=2",
    badge: "./amora-launch.svg?v=2",
    tag: typeof payload.tag === "string" ? payload.tag.slice(0, 100) : "amora-notification",
    data: { page }
  }));
});

self.addEventListener("notificationclick", event => {
  event.notification.close();
  const page = event.notification.data?.page;
  const allowed = ["notifications","discover","messages","moments","communities","events","music-discovery"];
  const targetPage = allowed.includes(page) ? page : "notifications";
  event.waitUntil((async () => {
    const windows = await self.clients.matchAll({ type: "window", includeUncontrolled: true });
    for (const client of windows) {
      if ("focus" in client) {
        await client.focus();
        client.postMessage({ type: "AMORA_NOTIFICATION_NAVIGATE", page: targetPage });
        return;
      }
    }
    await self.clients.openWindow("./?amoraPushPage=" + encodeURIComponent(targetPage));
  })());
});
