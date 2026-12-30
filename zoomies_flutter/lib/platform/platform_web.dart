import 'dart:js_interop';
import 'dart:convert';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// the part of the address after '#' when the app was opened (a friend link #p=… or a collar #t=…)
String initialHash() => web.window.location.hash;

/// takes the link out of the address bar so a reload does not open it again
void clearHash() {
  try {
    web.window.history.replaceState(null, '', web.window.location.pathname + web.window.location.search);
  } catch (_) {}
}

/// saves a file through the browser's download
Future<bool> saveBytes(Uint8List bytes, String name, String mime) async {
  try {
    final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mime));
    final url = web.URL.createObjectURL(blob);
    final a = web.document.createElement('a') as web.HTMLAnchorElement
      ..href = url
      ..download = name;
    web.document.body?.append(a);
    a.click();
    a.remove();
    Future.delayed(const Duration(seconds: 4), () => web.URL.revokeObjectURL(url));
    return true;
  } catch (_) {
    return false;
  }
}

const isWeb = true;

/// a notification was tapped while the app was already open: sw.js passes its link on
void onNotificationTap(void Function(String url) f) {
  try {
    web.window.navigator.serviceWorker.addEventListener(
        'message',
        ((web.MessageEvent e) {
          final d = e.data.dartify();
          if (d is Map && d['zoomiesOpen'] is String) f(d['zoomiesOpen'] as String);
        }).toJS);
  } catch (_) {} // no service worker here (a private window)
}

/// The old web app (before this one, at the same address) kept its data in localStorage under
/// 'zoomies.…' and its login under 'zoomies.auth'. This app reads its data through shared_preferences
/// ('flutter.' + key, the value JSON-encoded) and its login from [authKey]. Copied once, the first time
/// this app opens on a phone, so moving over keeps the login, pets, notes, cart and food tracker.
void migrateOldStorage(String authKey) {
  try {
    final s = web.window.localStorage;
    final keys = [for (var i = 0; i < s.length; i++) s.key(i)].whereType<String>().toList();
    for (final k in keys) {
      if (!k.startsWith('zoomies.') || k.startsWith('zoomies.admin')) continue;
      final v = s.getItem(k);
      if (v == null) continue;
      if (k == 'zoomies.auth') {
        if (s.getItem(authKey) == null) s.setItem(authKey, v);
      } else if (s.getItem('flutter.$k') == null) {
        s.setItem('flutter.$k', jsonEncode(v));
      }
    }
  } catch (_) {}
}
