import 'dart:js_interop';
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
