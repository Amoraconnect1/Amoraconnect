const CACHE_NAME = "amora-shell-v102";
const APP_SHELL = [
  "./",
  "./index.html",
  "./styles.css?v=74",
  "./premium.css?v=28",
  "./amora-homepage.css",
  "./discover.css?v=3",
  "./app.js?v=84",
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


// Browser Push delivery and notification deep-link routing.
self.addEventListener("push", event => {
  let payload = {};
  try {
    payload = event.data ? event.data.json() : {};
  } catch {
    payload = { body: event.data ? event.data.text() : "" };
  }
  if (!payload || typeof payload !== "object" || Array.isArray(payload)) payload = {};

  const pushData = payload && typeof payload.data === "object" && payload.data
    ? payload.data
    : {};
  const notificationId = typeof pushData.notificationId === "string"
    ? pushData.notificationId
    : (typeof payload.notificationId === "string" ? payload.notificationId : null);
  const page = typeof pushData.page === "string"
    ? pushData.page
    : (typeof payload.page === "string" ? payload.page : "notifications");

  const options = {
    body: typeof payload.body === "string" && payload.body
      ? payload.body
      : "You have a new notification. Open Amora to see what's new.",
    icon: new URL("./amora-icon-192.png", APP_SCOPE).href,
    badge: new URL("./amora-icon-192.png", APP_SCOPE).href,
    tag: typeof payload.tag === "string" && payload.tag
      ? payload.tag
      : (notificationId ? "amora-" + notificationId : "amora-notification"),
    renotify: false,
    data: { page, notificationId }
  };

  event.waitUntil(self.registration.showNotification(
    typeof payload.title === "string" && payload.title ? payload.title : "Amora update",
    options
  ));
});

self.addEventListener("notificationclick", event => {
  event.notification.close();
  const data = event.notification.data || {};
  const targetUrl = new URL("./", APP_SCOPE);
  if (typeof data.page === "string") targetUrl.searchParams.set("amoraPage", data.page);
  if (typeof data.notificationId === "string") {
    targetUrl.searchParams.set("amoraNotificationId", data.notificationId);
  }

  event.waitUntil((async () => {
    const windows = await self.clients.matchAll({ type: "window", includeUncontrolled: true });
    const scopeUrl = new URL(APP_SCOPE);
    const existing = windows.find(client => {
      try {
        const clientUrl = new URL(client.url);
        return clientUrl.origin === scopeUrl.origin && clientUrl.pathname.startsWith(scopeUrl.pathname);
      } catch {
        return false;
      }
    });

    if (existing) {
      if ("navigate" in existing) await existing.navigate(targetUrl.href);
      await existing.focus();
      return;
    }
    await self.clients.openWindow(targetUrl.href);
  })());
});
