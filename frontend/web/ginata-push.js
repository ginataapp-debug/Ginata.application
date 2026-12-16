self.addEventListener('install', event => event.waitUntil(self.skipWaiting()));
self.addEventListener('push', event => {
  let test = false;
  try { test = event.data?.json()?.test === true; } catch {}
  const base = new URL('./',self.location.href);
  event.waitUntil(self.registration.showNotification('Ginata', {
    body: test ? 'Browser alerts are working on this device.' : 'You have a new workspace update. Open Ginata to view it.',
    tag: 'ginata-inbox',
    icon: new URL('assets/assets/images/brand_mark.png',base).href,
    badge: new URL('assets/assets/images/brand_mark.png',base).href,
    renotify: true
  }));
});
self.addEventListener('notificationclick', event => {
  event.notification.close();
  // Never follow a URL supplied by the push payload or discard edits in an open tab.
  event.waitUntil(self.clients.openWindow(new URL('./?inbox=1',self.location.href).href));
});
