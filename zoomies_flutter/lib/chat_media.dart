import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:record/record.dart';

import 'platform/platform.dart';
import 'store.dart';
import 'widgets/common.dart';

/* what goes into a chat besides text: photos, videos, files and voice messages */

final _picker = ImagePicker();

/// kinds of files that could harm the other person's computer
const _unsafe = {'exe', 'msi', 'bat', 'cmd', 'com', 'scr', 'ps1', 'vbs', 'js', 'jar', 'apk', 'app', 'dmg', 'sh', 'lnk', 'reg', 'hta', 'html', 'htm', 'svg'};

String _extOf(String name, String orElse) {
  final i = name.lastIndexOf('.');
  final e = i < 0 ? '' : name.substring(i + 1).toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
  return e.isEmpty || e.length > 8 ? orElse : e;
}

bool _starts(Uint8List b, List<int> sign, [int at = 0]) {
  if (b.length < at + sign.length) return false;
  for (var i = 0; i < sign.length; i++) {
    if (b[at + i] != sign[i]) return false;
  }
  return true;
}

/// a photo from the gallery or the camera, made at most 1600 px; null when nothing was chosen
Future<ChatFile?> pickPhoto({bool camera = false}) async {
  final XFile? f;
  try {
    f = await _picker.pickImage(source: camera ? ImageSource.camera : ImageSource.gallery, maxWidth: 1600, maxHeight: 1600, imageQuality: 82);
  } catch (_) {
    toast(camera ? 'Камер нээж чадсангүй. Утасны тохиргооноос зөвшөөрнө үү.' : 'Зураг нээж чадсангүй.');
    return null;
  }
  return f == null ? null : _photo(f);
}

/// up to [most] photos from the gallery at once
Future<List<ChatFile>> pickPhotos(int most) async {
  if (most < 2) return [?await pickPhoto()];
  try {
    final l = await _picker.pickMultiImage(maxWidth: 1600, maxHeight: 1600, imageQuality: 82, limit: most);
    return [for (final f in l.take(most)) ?await _photo(f)];
  } catch (_) {
    toast('Зураг нээж чадсангүй.');
    return const [];
  }
}

Future<ChatFile?> _photo(XFile f) async {
  final b = await f.readAsBytes();
  final (ext, mime) = _starts(b, [0x89, 0x50, 0x4E, 0x47])
      ? ('png', 'image/png')
      : _starts(b, [0x47, 0x49, 0x46])
          ? ('gif', 'image/gif')
          : _starts(b, [0x57, 0x45, 0x42, 0x50], 8)
              ? ('webp', 'image/webp')
              : ('jpg', 'image/jpeg');
  final info = await _photoInfo(b);
  if (info == null) {
    toast('Энэ зургийг нээж чадсангүй. Өөр зураг сонгоно уу.');
    return null;
  }
  return (kind: 'image', bytes: b, name: f.name, ext: ext, mime: mime, info: info);
}

/// its size, and a tiny copy that is shown (blurred) until the photo itself arrives
Future<Map<String, dynamic>?> _photoInfo(Uint8List b) async {
  try {
    final big = (await (await ui.instantiateImageCodec(b)).getNextFrame()).image;
    final w = big.width, h = big.height, k = 28 / max(w, h);
    big.dispose();
    final small = (await (await ui.instantiateImageCodec(b, targetWidth: max(1, (w * k).round()), targetHeight: max(1, (h * k).round()))).getNextFrame()).image;
    final png = await small.toByteData(format: ui.ImageByteFormat.png);
    small.dispose();
    return {'w': w, 'h': h, if (png != null) 'thumb': base64Encode(png.buffer.asUint8List())};
  } catch (_) {
    return null;
  }
}

Future<ChatFile?> pickVideo({bool camera = false}) async {
  final XFile? f;
  try {
    f = await _picker.pickVideo(source: camera ? ImageSource.camera : ImageSource.gallery, maxDuration: const Duration(minutes: 3));
  } catch (_) {
    toast('Бичлэг нээж чадсангүй.');
    return null;
  }
  return f == null ? null : _video(f);
}

Future<ChatFile?> _video(XFile f) async {
  if (await f.length() > chatMaxBytes) {
    toast('Бичлэг 50 МБ-аас том байна. Богино бичлэг сонгоно уу.');
    return null;
  }
  final b = await f.readAsBytes();
  final ext = _extOf(f.name, 'mp4');
  final mime = f.mimeType?.startsWith('video/') == true ? f.mimeType! : (ext == 'webm' ? 'video/webm' : ext == 'mov' ? 'video/quicktime' : 'video/mp4');
  return (kind: 'video', bytes: b, name: f.name, ext: ext, mime: mime, info: await videoInfo(f.path, b, mime));
}

/// any other file; a photo or video chosen here is sent as a file, in its full quality
Future<ChatFile?> pickFile() async {
  final XFile? f;
  try {
    f = await openFile();
  } catch (_) {
    toast('Файл нээж чадсангүй.');
    return null;
  }
  if (f == null) return null;
  final ext = _extOf(f.name, 'bin');
  if (_unsafe.contains(ext)) {
    toast('Аюулгүй байдлын үүднээс .$ext файл илгээх боломжгүй.');
    return null;
  }
  final n = await f.length();
  if (n == 0 || n > chatMaxBytes) {
    toast(n == 0 ? 'Энэ файл хоосон байна.' : 'Файл 50 МБ-аас том байна. Жижиг файл сонгоно уу.');
    return null;
  }
  return (kind: 'file', bytes: await f.readAsBytes(), name: f.name, ext: ext, mime: 'application/octet-stream', info: const <String, dynamic>{});
}

/// "269 КБ", "1.4 МБ"
String sizeText(num? bytes) {
  final b = (bytes ?? 0).toDouble();
  if (b < 1024) return '${b.round()} Б';
  if (b < 1024 * 1024) return '${(b / 1024).round()} КБ';
  return '${(b / 1024 / 1024).toStringAsFixed(1)} МБ';
}

/* ---------- recording a voice message ---------- */
class VoiceRecorder extends ChangeNotifier {
  static const maxSeconds = 300;
  AudioRecorder? _rec;
  StreamSubscription<Amplitude>? _amp;
  Timer? _tick;
  final levels = <double>[]; // 0..1, ten in a second
  final _clock = Stopwatch();
  bool on = false, starting = false;
  double get seconds => _clock.elapsedMilliseconds / 1000;

  Future<bool> start() async {
    if (on || starting) return on;
    starting = true;
    notifyListeners();
    final r = AudioRecorder();
    try {
      if (!await r.hasPermission()) throw 'denied';
      // every phone and browser plays AAC; the few browsers that cannot record it use Opus
      final aac = await r.isEncoderSupported(AudioEncoder.aacLc);
      await r.start(RecordConfig(encoder: aac ? AudioEncoder.aacLc : AudioEncoder.opus, bitRate: 48000, sampleRate: 44100, numChannels: 1, echoCancel: true, noiseSuppress: true, autoGain: true), path: recordPath());
    } catch (e) {
      debugPrint('record $e');
      starting = false;
      unawaited(r.dispose().catchError((_) {}));
      notifyListeners();
      toast('Микрофон ажиллуулж чадсангүй. Тохиргооноос микрофоны зөвшөөрлөө шалгана уу.');
      return false;
    }
    _rec = r;
    levels.clear();
    _clock
      ..reset()
      ..start();
    starting = false;
    on = true;
    _amp = r.onAmplitudeChanged(const Duration(milliseconds: 100)).listen((a) => levels.add(((a.current + 46) / 40).clamp(0.0, 1.0)));
    _tick = Timer.periodic(const Duration(milliseconds: 100), (_) => notifyListeners());
    notifyListeners();
    return true;
  }

  Future<String?> _end() async {
    _tick?.cancel();
    _clock.stop();
    await _amp?.cancel();
    final r = _rec;
    _rec = null;
    on = false;
    notifyListeners();
    String? path;
    try {
      path = await r?.stop().timeout(const Duration(seconds: 8));
    } catch (_) {}
    unawaited(r?.dispose().catchError((_) {}));
    return path;
  }

  Future<void> cancel() async {
    if (on) await _end();
  }

  /// the finished recording; null when it was shorter than a second or did not work
  Future<ChatFile?> finish() async {
    if (!on) return null;
    final dur = seconds, path = await _end();
    if (dur < .8) {
      toast('Арай урт ярина уу.');
      return null;
    }
    try {
      final b = await XFile(path!).readAsBytes();
      final (ext, mime) = _starts(b, [0x1A, 0x45, 0xDF, 0xA3])
          ? ('webm', 'audio/webm')
          : _starts(b, [0x4F, 0x67, 0x67, 0x53])
              ? ('ogg', 'audio/ogg')
              : _starts(b, [0x66, 0x74, 0x79, 0x70], 4)
                  ? ('m4a', 'audio/mp4')
                  : ('aac', 'audio/aac');
      return (kind: 'voice', bytes: b, name: 'voice.$ext', ext: ext, mime: mime, info: {'dur': dur, 'wave': _wave(levels)});
    } catch (e) {
      debugPrint('voice $e');
      toast('Дуу бичиж чадсангүй. Дахин оролдоно уу.');
      return null;
    }
  }

  static String _wave(List<double> l) {
    const n = 36;
    if (l.isEmpty) return '4' * n;
    return [
      for (var i = 0; i < n; i++)
        (l.sublist(min(l.length - 1, i * l.length ~/ n), max(min(l.length - 1, i * l.length ~/ n) + 1, min(l.length, (i + 1) * l.length ~/ n))).reduce(max) * 15).round().toRadixString(16),
    ].join();
  }

  @override
  void dispose() {
    _tick?.cancel();
    _amp?.cancel();
    final r = _rec;
    _rec = null;
    if (r != null) unawaited(r.cancel().then((_) => r.dispose()).catchError((_) {}));
    super.dispose();
  }
}

/* ---------- playing voice messages: one at a time ---------- */
class VoicePlayer extends ChangeNotifier {
  final _box = SoundBox();
  String? id;
  double at = 0, speed = 1;
  bool playing = false;

  VoicePlayer() {
    _box.onTick = (t, on) {
      at = t;
      playing = on;
      notifyListeners();
    };
    _box.onEnd = () {
      at = 0;
      playing = false;
      id = null;
      notifyListeners();
    };
  }

  /// [url] is already known when the bubble is on the screen, so the sound starts within the tap itself (iPhones require that)
  Future<void> toggle(String msg, String url) async {
    if (id == msg && playing) return _box.pause();
    final from = id == msg ? at : 0.0;
    id = msg;
    at = from;
    playing = true;
    notifyListeners();
    if (await _box.play(url, from: from, rate: speed)) return;
    if (id != msg) return;
    id = null;
    playing = false;
    notifyListeners();
    toast('Энэ дууг тоглуулж чадсангүй.');
  }

  void seek(double s) {
    at = s;
    _box.seek(s);
    notifyListeners();
  }

  void nextSpeed() {
    speed = speed == 1 ? 1.5 : speed == 1.5 ? 2 : 1;
    _box.rate(speed);
    notifyListeners();
  }

  void stop() {
    if (id == null) return;
    _box.pause();
    id = null;
    playing = false;
    at = 0;
    notifyListeners();
  }
}

final voices = VoicePlayer();
