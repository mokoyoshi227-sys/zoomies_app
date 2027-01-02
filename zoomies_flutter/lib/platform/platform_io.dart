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

/// a tapped notification, while the app was open behind other apps
void onNotificationTap(void Function(String url) f) {
  if (!Platform.isAndroid) return;
  _pushCh.setMethodCallHandler((c) async {
    if (c.method == 'open' && c.arguments is String) f(c.arguments as String);
  });
}

/// the link of the notification that started the app; '' when it was started in any other way
Future<String> startLink() async {
  if (!Platform.isAndroid) return '';
  try {
    return await _pushCh.invokeMethod<String>('first') ?? '';
  } catch (_) {
    return '';
  }
}

/// only the web app took over data from the old web app
void migrateOldStorage(String authKey) {}

/* ---------- notifications while the app is closed ---------- */
// Android: Firebase Cloud Messaging, in Push.kt. The phone's address there goes to the server as 'fcm:…', next to the
// browsers' own; supabase/functions/push tells them apart by that. An iPhone app would need Apple's service: not set up
const _pushCh = MethodChannel('zoomies/push');
var _push = (ready: false, allowed: false, blocked: false, owner: '', call: '');

/// asks the phone how things stand ([pushState] answers from this); true when something changed.
/// At the start, and when the app comes back: the person may have been in the phone's settings
Future<bool> pushLoad() async {
  if (!Platform.isAndroid) return false;
  try {
    final m = await _pushCh.invokeMapMethod<String, dynamic>('state') ?? {};
    final was = _push;
    _push = (ready: m['ready'] == true, allowed: m['allowed'] == true, blocked: m['blocked'] == true, owner: (m['owner'] ?? '').toString(), call: ((m['call'] as List?) ?? const []).join(' '));
    return was != _push;
  } catch (_) {
    return false;
  }
}

/// 'on', 'off', 'denied' (only the phone's settings can allow them) or '' (not possible here)
String pushState(String user) => !_push.ready
    ? ''
    : _push.allowed
        ? (user.isNotEmpty && _push.owner == user ? 'on' : 'off')
        : _push.blocked
            ? 'denied'
            : 'off';
String pushOwner() => _push.owner;
void pushMark(String user) {
  if (!_push.ready) return;
  _push = (ready: true, allowed: _push.allowed, blocked: _push.blocked, owner: user, call: _push.call);
  _pushCh.invokeMethod<void>('mark', user).ignore();
}

Future<({String endpoint, String p256dh, String auth})?> pushOn(String key, {bool ask = true}) async {
  try {
    final id = await _pushCh.invokeMethod<String>('on', ask) ?? '';
    return id.isEmpty ? null : (endpoint: 'fcm:$id', p256dh: 'fcm', auth: 'fcm');
  } finally {
    await pushLoad();
  }
}

Future<String> pushOff() async {
  final id = await _pushCh.invokeMethod<String>('off') ?? '';
  return id.isEmpty ? '' : 'fcm:$id';
}

/// Android's own question about notifications, once in the life of the app on this phone; later calls do nothing
Future<void> pushAsk() async {
  if (!Platform.isAndroid) return;
  try {
    await _pushCh.invokeMethod<void>('ask');
  } catch (_) {}
  await pushLoad();
}

/// the phone lets this app show notifications: they can be turned on without asking anything
bool pushAllowed() => _push.ready && _push.allowed;

/// what must still be allowed in the phone's settings before a call can fill the screen: 'full', 'over', 'xiaomi' (Push.kt)
List<String> callNeeds() => _push.call.isEmpty ? const [] : _push.call.split(' ');
void openCallSettings(String what) => _pushCh.invokeMethod<void>('callSettings', what).ignore();

/// a call is going on here: the screen stays on. When it ends, a phone that was locked is locked again
void phoneInCall(bool on) {
  if (Platform.isAndroid) _pushCh.invokeMethod<void>('inCall', on).ignore();
}

/// takes a notification off the phone's screen, by its tag: a chat's once it is read here
void clearNotice(String tag) {
  if (Platform.isAndroid) _pushCh.invokeMethod<void>('clear', tag).ignore();
}

/// the phone's own page with this app's notification settings
final hasPushSettings = Platform.isAndroid;
void openPushSettings() => _pushCh.invokeMethod<void>('settings').ignore();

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
