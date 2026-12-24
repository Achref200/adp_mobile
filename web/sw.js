// Keeps the app shell available offline. Bumping the cache name also deletes older caches.
'use strict';

const CACHE = 'adp-shell-v2';
const SHELL = ['./', './index.html', './manifest.json', './flutter_bootstrap.js'];

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches
      .open(CACHE)
      .then((cache) => cache.addAll(SHELL))
      .catch(() => {})
      .then(() => self.skipWaiting()),
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((keys) => Promise.all(keys.filter((key) => key !== CACHE).map((key) => caches.delete(key))))
      .then(() => self.clients.claim()),
  );
});

// Entry points must always be fresh, otherwise a new deploy can be masked by an
// old cached bundle. Everything else is served from cache first and refreshed
// in the background.
function isShellRequest(url) {
  const path = url.pathname;
  return (
    path.endsWith('/') ||
    path.endsWith('/index.html') ||
    path.endsWith('/flutter_bootstrap.js') ||
    path.endsWith('/main.dart.js') ||
    path.endsWith('/manifest.json')
  );
}

self.addEventListener('fetch', (event) => {
  const request = event.request;
  if (request.method !== 'GET') return;

  const url = new URL(request.url);
  if (url.origin !== self.location.origin) return;
  // Answers from the server can be personal: they are never stored here. Photos are public.
  if (url.pathname === '/health' || (url.pathname.startsWith('/v1/') && !url.pathname.startsWith('/v1/media/'))) return;

  if (request.mode === 'navigate' || isShellRequest(url)) {
    event.respondWith(
      fetch(request)
        .then((response) => {
          if (response && response.ok) {
            const copy = response.clone();
            caches.open(CACHE).then((cache) => cache.put(request, copy)).catch(() => {});
          }
          return response;
        })
        .catch(() => caches.match(request).then((cached) => cached || caches.match('./index.html'))),
    );
    return;
  }

  event.respondWith(
    caches.match(request).then((cached) => {
      const network = fetch(request)
        .then((response) => {
          if (response && response.ok) {
            const copy = response.clone();
            caches.open(CACHE).then((cache) => cache.put(request, copy)).catch(() => {});
          }
          return response;
        })
        .catch(() => cached);
      return cached || network;
    }),
  );
});
