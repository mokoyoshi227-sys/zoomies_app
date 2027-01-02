import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui_web' as ui_web;

import 'package:video_player/video_player.dart';
import 'package:web/web.dart' as web;

/// the part of the address after '#' when the app was opened (a friend link #p=… or a collar #t=…)
String initialHash() => web.window.location.hash;

/// takes the link out of the address bar so a reload does not open it again
void clearHash() {
  try {
    web.window.history.replaceState(null, '', web.window.location.pathname + web.window.location.search);
  } catch (_) {}
}

/* ---------- signing in with Google ---------- */
const canGoogle = true;

/// what a sign-in page sent back in the address (?code= or ?error=); taken out of it, so a reload does not use it again
Future<({String code, String error})> takeAuthReturn() async {
  final q = Uri.base.queryParameters, code = q['code'] ?? '', error = q['error_code'] ?? q['error'] ?? '';
  if (code.isEmpty && error.isEmpty) return (code: '', error: '');
  try {
    web.window.history.replaceState(null, '', web.window.location.pathname);
  } catch (_) {}
  return (code: code, error: error);
}

/// the web app is always opened anew by Google's page, so nothing comes later
void onAuthReturn(void Function(({String code, String error}) back) f) {}

/// a page opened inside Messenger, Facebook or Instagram: Google does not let anyone sign in there
bool inAppBrowser() => RegExp(r'FBAN|FBAV|FB_IAB|Instagram|Line/|MicroMessenger|; wv\)').hasMatch(web.window.navigator.userAgent);

/// this app's own address, without anything after it
String appAddress() => web.window.location.origin + web.window.location.pathname.replaceFirst(RegExp(r'index\.html$'), '');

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
Future<String> startLink() async => ''; // on the web it is in the address: [initialHash]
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

/* ---------- notifications while the app is closed (Web Push) ---------- */
const _pushItem = 'zoomies_push'; // whose notifications this browser gets; without a dot, so migrateOldStorage leaves it alone

/// who turned notifications on here ('' = nobody)
String pushOwner() {
  try {
    return web.window.localStorage.getItem(_pushItem) ?? '';
  } catch (_) {
    return '';
  }
}

void pushMark(String user) {
  try {
    user.isEmpty ? web.window.localStorage.removeItem(_pushItem) : web.window.localStorage.setItem(_pushItem, user);
  } catch (_) {}
}

/// the browser is asked each time, in [pushState]: nothing to get ready
Future<bool> pushLoad() async => false;
void clearNotice(String tag) {} // the browser's go away when they are tapped
const hasPushSettings = false; // a page cannot open the browser's settings
void openPushSettings() {}

// only an installed app can do these (platform_io.dart). A browser asks about notifications only after a tap
Future<void> pushAsk() async {}
bool pushAllowed() => false;
List<String> callNeeds() => const [];
void openCallSettings(String what) {}
void phoneInCall(bool on) {}

/// 'on' or 'off' for [user]; 'denied' (blocked in the phone's settings); 'install' (an iPhone allows it only from
/// the Home Screen); '' where it is not possible at all
String pushState(String user) {
  final nav = web.window.navigator, js = nav as JSObject;
  if (!js.has('serviceWorker') || !globalContext.has('PushManager') || !globalContext.has('Notification')) {
    final ios = RegExp('iP(hone|ad|od)').hasMatch(nav.userAgent) || (nav.userAgent.contains('Macintosh') && nav.maxTouchPoints > 1);
    return ios && !web.window.matchMedia('(display-mode: standalone)').matches ? 'install' : '';
  }
  final p = web.Notification.permission;
  if (p == 'denied') return 'denied';
  return p == 'granted' && user.isNotEmpty && pushOwner() == user ? 'on' : 'off';
}

/// signs this browser up and returns where to send; null if it was not allowed. The question must come first:
/// an iPhone only shows it straight from a tap
Future<({String endpoint, String p256dh, String auth})?> pushOn(String key, {bool ask = true}) async {
  final p = ask ? (await web.Notification.requestPermission().toDart).toDart : web.Notification.permission;
  if (p != 'granted') return null;
  final want = base64Url.decode(base64Url.normalize(key));
  final reg = await web.window.navigator.serviceWorker.ready.toDart.timeout(const Duration(seconds: 12));
  var sub = await reg.pushManager.getSubscription().toDart;
  final have = sub?.options.applicationServerKey?.toDart.asUint8List();
  if (sub != null && (have == null || base64Url.encode(have) != base64Url.encode(want))) {
    await sub.unsubscribe().toDart; // made with an older key: nothing sent now would reach it
    sub = null;
  }
  sub ??= await reg.pushManager.subscribe(web.PushSubscriptionOptionsInit(userVisibleOnly: true, applicationServerKey: want.toJS)).toDart;
  String part(String name) => base64Url.encode(sub!.getKey(name)!.toDart.asUint8List()).replaceAll('=', '');
  return (endpoint: sub.endpoint, p256dh: part('p256dh'), auth: part('auth'));
}

/// stops them on this browser and returns the address that was used, so the server can forget it too
Future<String> pushOff() async {
  final reg = await web.window.navigator.serviceWorker.ready.toDart.timeout(const Duration(seconds: 4));
  final sub = await reg.pushManager.getSubscription().toDart;
  if (sub == null) return '';
  final e = sub.endpoint;
  await sub.unsubscribe().toDart;
  return e;
}

/* ---------- sound and video ---------- */


/// plays one sound; [onTick] gets the second it is at and whether it is playing
class SoundBox {
  SoundBox({this.loop = false});
  final bool loop;
  void Function(double at, bool playing)? onTick;
  void Function()? onEnd;
  web.HTMLAudioElement? _a;
  final _subs = <StreamSubscription<web.Event>>[];

  /// false when the browser did not allow it (nobody has touched the page yet) or the file cannot be played here
  Future<bool> play(String url, {double from = 0, double rate = 1}) async {
    final a = _a ??= _make();
    if (a.src != url) {
      a.src = url;
      a.load();
    }
    a
      ..loop = loop
      ..playbackRate = rate;
    try {
      if ((a.currentTime - from).abs() > .3) a.currentTime = from;
    } catch (_) {}
    try {
      await a.play().toDart;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> playAsset(String asset) => play(Uri.base.resolve(ui_web.assetManager.getAssetUrl(asset)).toString());

  web.HTMLAudioElement _make() {
    final a = web.HTMLAudioElement();
    void tick(web.Event _) => onTick?.call(a.currentTime, !a.paused);
    _subs.addAll([
      const web.EventStreamProvider<web.Event>('timeupdate').forTarget(a).listen(tick),
      const web.EventStreamProvider<web.Event>('play').forTarget(a).listen(tick),
      const web.EventStreamProvider<web.Event>('pause').forTarget(a).listen(tick),
      const web.EventStreamProvider<web.Event>('ended').forTarget(a).listen((_) => onEnd?.call()),
    ]);
    return a;
  }

  void rate(double r) => _a?.playbackRate = r;
  void seek(double s) => _a?.currentTime = s;
  void pause() => _a?.pause();
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _a?.pause();
    _a?.removeAttribute('src');
    _a = null;
  }
}

/// how long and how big a video is, with a small picture from it (w, h, dur, thumb); empty when the browser cannot read it
Future<Map<String, dynamic>> videoInfo(String path, Uint8List bytes, String mime) async {
  final url = web.URL.createObjectURL(web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mime)));
  final v = web.HTMLVideoElement()
    ..muted = true
    ..preload = 'auto'
    ..setAttribute('playsinline', '');
  Future<void> on(String e) => web.EventStreamProvider<web.Event>(e).forTarget(v).first;
  final out = <String, dynamic>{};
  try {
    await Future(() async {
      final ready = on('loadeddata');
      v.src = url;
      v.load();
      v.play().toDart.then((_) => v.pause(), onError: (_) {}); // iPhones read the first frame only once it plays
      await ready;
      final d = v.duration;
      out.addAll({'w': v.videoWidth, 'h': v.videoHeight, if (d.isFinite && d > 0) 'dur': d});
      if (d.isFinite && d > .4) {
        final there = on('seeked');
        v.currentTime = min(1, d / 3);
        await there;
      }
      for (final (side, q) in [(320, .6), (240, .5), (160, .4)]) {
        final k = min(1.0, side / max(v.videoWidth, v.videoHeight));
        final c = web.HTMLCanvasElement()
          ..width = max(1, (v.videoWidth * k).round())
          ..height = max(1, (v.videoHeight * k).round());
        (c.getContext('2d') as web.CanvasRenderingContext2D).drawImage(v, 0, 0, c.width, c.height);
        final t = c.toDataURL('image/jpeg', q.toJS).split(',').last;
        if (t.length <= 30000) {
          out['thumb'] = t;
          break;
        }
      }
    }).timeout(const Duration(seconds: 9));
  } catch (_) {}
  v.removeAttribute('src');
  web.URL.revokeObjectURL(url);
  return out;
}

/// a video that is not sent yet, ready to play; call the second one when it is no longer needed
Future<(VideoPlayerController, void Function())> bytesVideo(Uint8List bytes, String ext, String mime) async {
  final url = web.URL.createObjectURL(web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mime)));
  return (VideoPlayerController.networkUrl(Uri.parse(url)), () => web.URL.revokeObjectURL(url));
}

/// where a voice recording is written (the browser keeps it in memory)
String recordPath() => '';

void buzz(List<int> pattern) {
  try {
    web.window.navigator.vibrate(pattern.map((x) => x.toJS).toList().toJS);
  } catch (_) {}
}

/// how the phone is held: which way is up, measured along its right side, its top and out of the screen.
/// An iPhone's browser sends nothing unless it is asked with a question on the screen, and this app does not ask
Stream<(double, double, double)> tilts() {
  late final StreamController<(double, double, double)> out;
  final hear = ((web.DeviceOrientationEvent e) {
    final b = e.beta, g = e.gamma;
    if (b == null || g == null) return; // a computer
    final x = b * pi / 180, y = g * pi / 180;
    out.add((-cos(x) * sin(y), sin(x), cos(x) * cos(y)));
  }).toJS;
  out = StreamController(
    onListen: () => web.window.addEventListener('deviceorientation', hear),
    onCancel: () => web.window.removeEventListener('deviceorientation', hear),
  );
  return out.stream;
}
