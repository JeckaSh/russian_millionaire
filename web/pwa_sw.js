'use strict';

const CACHE_PREFIX = 'bely-monopoly-pwa-';
const CACHE_VERSION = '__BELY_PWA_CACHE_VERSION__';
const CACHE_NAME = CACHE_PREFIX + CACHE_VERSION;

// Replaced at build time by tool/generate_pwa_cache_list.dart with the full
// list of compiled Wasm, CanvasKit, font, icon, and asset files.
const PRECACHE_URLS = /* __BELY_PWA_PRECACHE_START__ */ [
  './',
  './index.html',
  './manifest.json',
  './favicon.png',
  './flutter_bootstrap.js',
  './icons/Icon-192.png',
  './icons/Icon-512.png',
  './icons/Icon-maskable-192.png',
  './icons/Icon-maskable-512.png',
] /* __BELY_PWA_PRECACHE_END__ */;

self.addEventListener('install', (event) => {
  event.waitUntil(
    (async () => {
      const cache = await caches.open(CACHE_NAME);
      await Promise.allSettled(
        PRECACHE_URLS.map((url) =>
          cache.add(new Request(url, { cache: 'reload' })),
        ),
      );
      await self.skipWaiting();
    })(),
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    (async () => {
      const keys = await caches.keys();
      await Promise.all(
        keys
          .filter((key) => key.startsWith(CACHE_PREFIX) && key !== CACHE_NAME)
          .map((oldKey) => caches.delete(oldKey)),
      );
      await self.clients.claim();
    })(),
  );
});

self.addEventListener('message', (event) => {
  if (event.data && event.data.type === 'SKIP_WAITING') {
    self.skipWaiting();
  }
});

self.addEventListener('fetch', (event) => {
  const request = event.request;
  if (request.method !== 'GET') {
    return;
  }

  let url;
  try {
    url = new URL(request.url);
  } catch (_) {
    return;
  }

  // Only handle same-origin HTTP(S) assets; never intercept WebSocket/MQTT relays
  if (url.origin !== self.location.origin) {
    return;
  }
  if (
    url.pathname.endsWith('/pwa_sw.js') ||
    url.pathname.endsWith('/flutter_service_worker.js')
  ) {
    return;
  }

  // App-shell navigation (including ?room=123456 deep links): Network-first with offline fallback
  if (request.mode === 'navigate') {
    event.respondWith(
      (async () => {
        const cache = await caches.open(CACHE_NAME);
        try {
          const networkResponse = await fetch(request);
          if (networkResponse && networkResponse.ok) {
            cache.put('./index.html', networkResponse.clone());
          }
          return networkResponse;
        } catch (_) {
          return (
            (await cache.match('./index.html')) ||
            (await cache.match('./')) ||
            (await caches.match(request, { ignoreSearch: true }))
          );
        }
      })(),
    );
    return;
  }

  // Static engine, Wasm, JS, fonts, and icons: Cache-first with background revalidation
  event.respondWith(
    (async () => {
      const cache = await caches.open(CACHE_NAME);
      const cached = await cache.match(request);
      if (cached) {
        event.waitUntil(
          fetch(request)
            .then((fresh) => {
              if (fresh && fresh.ok) {
                return cache.put(request, fresh);
              }
            })
            .catch(() => {}),
        );
        return cached;
      }

      const response = await fetch(request);
      if (response && response.ok) {
        cache.put(request, response.clone());
      }
      return response;
    })(),
  );
});
