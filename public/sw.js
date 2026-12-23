// Makes the app installable. Business data is never cached, so figures are always live (no offline mode).
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('fetch', () => {});
