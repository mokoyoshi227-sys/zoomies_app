// Zoomies service worker: push notifications only. Pages and files always come from the network.
//
// It replaces the old web app's worker, which kept an offline copy of the old app and served it first.
// When this one takes over it deletes that copy and reloads any open app tab (with a fresh address, so the
// browser's own cache cannot hand back the old page either), so every phone moves to the new app at once.

self.addEventListener('install', () => self.skipWaiting());

self.addEventListener('activate', e => {
  e.waitUntil((async () => {
    const keys = await caches.keys();
    await Promise.all(keys.map(k => caches.delete(k)));
    await self.clients.claim();
    if (!keys.length) return;                       // nothing old was here: a new phone, no reload needed
    const tabs = await self.clients.matchAll({ type:'window' });
    for (const c of tabs) {
      if (c.url.includes('/admin/') || c.url.includes('/site/')) continue;
      try { await c.navigate(self.registration.scope + '?v=' + Date.now()); } catch (_) {}
    }
  })());
});

// push notifications (sent by the "push" Edge Function): show them, and open the app on tap
const isApp = c => c.url.startsWith(self.registration.scope) && !c.url.includes('/admin/') && !c.url.includes('/site/');
self.addEventListener('push', e => {
  let d = {}; try { d = e.data ? e.data.json() : {}; } catch (_) { d = { title:'Zoomies', body:e.data ? e.data.text() : '' }; }
  e.waitUntil((async () => {
    // a chat message or a call while the app is on the screen: the app shows it itself. (Safari must always show one.)
    if (/^(chat|call)-/.test(d.tag || '') && /Chrome|Chromium|Firefox/.test(navigator.userAgent)) {
      const tabs = await self.clients.matchAll({ type:'window', includeUncontrolled:true });
      if (tabs.some(c => isApp(c) && c.focused)) return;
    }
    const ringing = String(d.url || '').includes('#call=');       // somebody is calling: it stays until it is answered or missed
    await self.registration.showNotification(d.title || 'Zoomies', {
      body:d.body || '', tag:d.tag || undefined, renotify:!!d.tag, icon:'icons/icon-192.png', badge:'icons/icon-192.png', data:{ url:d.url || './' },
      ...(ringing ? { requireInteraction:true, vibrate:[600,400,600,400,600,400,600] } : {})
    });
  })());
});
self.addEventListener('notificationclick', e => {
  e.notification.close();
  const url = new URL((e.notification.data && e.notification.data.url) || './', self.registration.scope).href;
  e.waitUntil(self.clients.matchAll({ type:'window', includeUncontrolled:true }).then(list => {
    const open = list.find(isApp);
    if (!open) return self.clients.openWindow(url);
    open.postMessage({ zoomiesOpen:url });          // the app goes to what the notification is about (a chat)
    return open.focus();
  }));
});
