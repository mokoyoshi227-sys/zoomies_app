import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

String initialHash() => '';
void clearHash() {}

/// on a phone a picture is handed to the share sheet (save to gallery, send to a chat…)
Future<bool> saveBytes(Uint8List bytes, String name, String mime) async {
  try {
    await SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, name: name, mimeType: mime)], fileNameOverrides: [name]));
    return true;
  } catch (_) {
    return false;
  }
}

const isWeb = false;

/// the web app hears about a tapped notification from its service worker
void onNotificationTap(void Function(String url) f) {}

/// only the web app took over data from the old web app
void migrateOldStorage(String authKey) {}
