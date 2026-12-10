/* Asset Tagger: retired root service worker.
   Before v2.4.0 the app lived at the site root and this file cached it there. The app now lives at /app/ with its own
   service worker (/app/sw.js). This replacement clears the old root caches, removes itself, so the next
   visit to the site root gets the new homepage from the network instead of the old cached app. */
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', e => {
  e.waitUntil((async () => {
    // Clear the old caches (but keep the new app's own asset-tagger-app-* cache), then remove this worker for good.
    const keys = await caches.keys();
    await Promise.all(keys.filter(k => !k.startsWith('asset-tagger-app-')).map(k => caches.delete(k)));
    await self.registration.unregister();
  })());
});
