import 'dart:async';
import 'dart:io';

import 'package:app_links/app_links.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';

String initialHash() => '';
void clearHash() {}

/* ---------- signing in with Google ---------- */
// on Android: Google's page opens in the browser and comes back through this app's own address (AndroidManifest.xml,
// and Redirect URLs in Supabase). An iPhone app would need the same address in its Info.plist
final canGoogle = Platform.isAndroid;
const _home = 'mn.zoomies.zoomies://login';
final _links = <String>{}; // each link is used once: the one that started the app also comes through the stream

/// what a sign-in page sent back in [link]; null when it is not this app's return address, or was used before
({String code, String error})? authReturn(String link) {
  final u = Uri.tryParse(link);
  if (u == null || '${u.scheme}://${u.host}' != _home || !_links.add(link)) return null;
  final q = {...Uri.splitQueryString(u.fragment), ...u.queryParameters};
  final code = q['code'] ?? '', error = q['error_code'] ?? q['error'] ?? '';
  return code.isEmpty && error.isEmpty ? null : (code: code, error: error);
}

/// the return from Google that started the app (Android had closed it in the meantime)
Future<({String code, String error})> takeAuthReturn() async {
  const none = (code: '', error: '');
  if (!canGoogle) return none;
  try {
    return authReturn(await AppLinks().getInitialLinkString().timeout(const Duration(seconds: 3)) ?? '') ?? none;
  } catch (_) {
    return none;
  }
}

/// the return from Google while the app was waiting in the background
void onAuthReturn(void Function(({String code, String error}) back) f) {
  if (!canGoogle) return;
  AppLinks().stringLinkStream.listen((l) {
    final r = authReturn(l);
    if (r != null) f(r);
  }, onError: (_) {});
}

bool inAppBrowser() => false;
String appAddress() => _home;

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

/* ---------- notifications while the app is closed ---------- */
// the installed Android app needs Google's service for this (not set up); the web app does it through the browser
String pushState(String user) => '';
String pushOwner() => '';
void pushMark(String user) {}
Future<({String endpoint, String p256dh, String auth})?> pushOn(String key, {bool ask = true}) async => null;
Future<String> pushOff() async => '';

/* ---------- sound and video ---------- */

/// plays one sound; [onTick] gets the second it is at and whether it is playing
class SoundBox {
  SoundBox({this.loop = false});
  final bool loop;
  void Function(double at, bool playing)? onTick;
  void Function()? onEnd;
  VideoPlayerController? _c;
  String _src = '';
  bool _ended = false;

  Future<bool> play(String url, {double from = 0, double rate = 1}) => _play(url, () => VideoPlayerController.networkUrl(Uri.parse(url)), from, rate);
  Future<bool> playAsset(String asset) => _play(asset, () => VideoPlayerController.asset(asset, videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true)), 0, 1);

  Future<bool> _play(String src, VideoPlayerController Function() make, double from, double rate) async {
    try {
      if (_src != src || _c == null) {
        await _c?.dispose();
        _src = src;
        final c = _c = make();
        await c.initialize();
        if (_c != c) return false;
        await c.setLooping(loop);
        c.addListener(() => _tick(c));
      }
      final c = _c!;
      _ended = false;
      await c.setPlaybackSpeed(rate);
      await c.seekTo(Duration(milliseconds: (from * 1000).round()));
      await c.play();
      return true;
    } catch (_) {
      return false;
    }
  }

  void _tick(VideoPlayerController c) {
    final v = c.value;
    onTick?.call(v.position.inMilliseconds / 1000, v.isPlaying);
    if (!loop && v.isCompleted && !_ended) {
      _ended = true;
      onEnd?.call();
    }
  }

  void rate(double r) => _c?.setPlaybackSpeed(r);
  void seek(double s) => _c?.seekTo(Duration(milliseconds: (s * 1000).round()));
  void pause() => _c?.pause();
  void dispose() {
    _c?.dispose();
    _c = null;
    _src = '';
  }
}

/// how long and how big a video is (w, h, dur); empty when the phone cannot read it
Future<Map<String, dynamic>> videoInfo(String path, Uint8List bytes, String mime) async {
  final c = VideoPlayerController.file(File(path));
  try {
    await c.initialize().timeout(const Duration(seconds: 9));
    final v = c.value;
    return {'w': v.size.width, 'h': v.size.height, 'dur': v.duration.inMilliseconds / 1000};
  } catch (_) {
    return {};
  } finally {
    unawaited(c.dispose());
  }
}

/// where a voice recording is written
Future<(VideoPlayerController, void Function())> bytesVideo(Uint8List bytes, String ext, String mime) async {
  final f = await File('${Directory.systemTemp.path}/zoomies-status-${DateTime.now().millisecondsSinceEpoch}.$ext').writeAsBytes(bytes);
  return (VideoPlayerController.file(f), () => f.delete().ignore());
}

String recordPath() => '${Directory.systemTemp.path}/zoomies-voice-${DateTime.now().millisecondsSinceEpoch}.m4a';

void buzz(List<int> pattern) => HapticFeedback.vibrate();

/// how the phone is held: which way is up, measured along its right side, its top and out of the screen.
/// Android only (MainActivity.kt); elsewhere nothing comes
Stream<(double, double, double)> tilts() => !Platform.isAndroid
    ? const Stream.empty()
    : const EventChannel('zoomies/tilt').receiveBroadcastStream().map((e) {
        final v = e as List;
        return ((v[0] as num).toDouble(), (v[1] as num).toDouble(), (v[2] as num).toDouble());
      });
