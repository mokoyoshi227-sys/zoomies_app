// Draws the Zoomies app icon and writes every size the app needs.
//
//   cd zoomies_flutter
//   flutter test tool/icon/make_icon_test.dart
//
// A white puppy peeks in from the bottom-right corner of a periwinkle tile; soft wave rings around it
// follow its outline. Everything is drawn in a 1024 × 1024 design space and rendered at each size,
// so small icons stay sharp. Files go to the web app (icons/ and web/icons/), the Android launcher
// and brand/play-store-hd/app-icon-512.png.
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

const _bgTop = Color(0xFF8293FF), _bgBottom = Color(0xFF3B4FE6);
const _navy = Color(0xFF070F36), _lime = Color(0xFFB2EB06), _brow = Color(0xFF3B4FE6);

/// the puppy's head: a big circle with soft fur bumps along its top, and two ears
Path _head() {
  const c = Offset(700, 905), r = 470.0;
  var p = Path()..addOval(Rect.fromCircle(center: c, radius: r));
  Offset at(double deg, double d) => c + Offset(cos(deg * pi / 180), sin(deg * pi / 180)) * d;
  // fur: small bumps along the upper edge
  var i = 0;
  for (double a = 182; a <= 334; a += 15, i++) {
    final bump = Path()..addOval(Rect.fromCircle(center: at(a, r - 26), radius: i.isEven ? 58 : 48));
    p = Path.combine(PathOperation.union, p, bump);
  }
  // ears: soft rounded triangles leaning out from the top of the head
  Path ear(double a0, double a1, Offset tip, Offset c0, Offset c1) => Path()
    ..moveTo(at(a0, r - 40).dx, at(a0, r - 40).dy)
    ..quadraticBezierTo(c0.dx, c0.dy, tip.dx, tip.dy)
    ..quadraticBezierTo(c1.dx, c1.dy, at(a1, r - 40).dx, at(a1, r - 40).dy)
    ..close();
  p = Path.combine(PathOperation.union, p, ear(203, 238, const Offset(250, 395), const Offset(196, 560), const Offset(330, 380)));
  p = Path.combine(PathOperation.union, p, ear(268, 302, const Offset(905, 238), const Offset(760, 300), const Offset(940, 300)));
  return p;
}

/// the puppy's outline in the 1024 design space, for pictures that draw more waves around it
Path puppyHead() => _head();

Path _innerEar(Offset tip, Offset base, double w) {
  final d = (tip - base), n = Offset(-d.dy, d.dx) / d.distance * w;
  return Path()
    ..moveTo(base.dx + n.dx, base.dy + n.dy)
    ..quadraticBezierTo(tip.dx + n.dx * .2, tip.dy + n.dy * .2, tip.dx, tip.dy)
    ..quadraticBezierTo(tip.dx - n.dx * .2, tip.dy - n.dy * .2, base.dx - n.dx, base.dy - n.dy)
    ..close();
}

Path _star(Offset c, double s) {
  final p = Path()..moveTo(c.dx, c.dy - s);
  for (final (dx, dy) in [(1.0, 0.0), (0.0, 1.0), (-1.0, 0.0), (0.0, -1.0)]) {
    p.quadraticBezierTo(c.dx, c.dy, c.dx + dx * s, c.dy + dy * s);
  }
  return p..close();
}

void _eye(Canvas g, Offset c, double r, double look) {
  // the white of the eye shows as a crescent below and to the right, like a glance up and to the left
  final white = c + Offset(r * .16, r * .14);
  g.drawCircle(white + Offset(0, r * .06), r * 1.2, Paint()..color = const Color(0x553B4FE6)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14));
  g.drawCircle(white, r * 1.17, Paint()..color = const Color(0xFFFFFFFF));
  final iris = Rect.fromCircle(center: c, radius: r);
  g.drawCircle(c, r, Paint()..shader = RadialGradient(center: const Alignment(-.35, -.4), radius: 1.05, colors: const [Color(0xFF3346C8), Color(0xFF111A6B), _navy], stops: const [0, .55, 1]).createShader(iris));
  // a soft blue glow in the lower part of the eye
  g.save();
  g.clipPath(Path()..addOval(iris));
  g.drawCircle(c + Offset(r * .25, r * .75), r * .7, Paint()..color = const Color(0x553B4FE6)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18));
  g.restore();
  g.drawPath(_star(c + Offset(r * .28, -r * .34), r * .3), Paint()..color = const Color(0xFFFFFFFF));
  g.drawCircle(c + Offset(r * .56, -r * .02), r * .085, Paint()..color = const Color(0xFFFFFFFF));
}

/// paints the icon; [round] cuts the tile's corners, [zoom] < 1 shows more around the middle (for masks)
/// [tile]: false draws just the puppy and its waves, for a picture that has its own background
void paintIcon(Canvas g, double size, {bool round = true, double zoom = 1, bool tile = true}) {
  final s = size / 1024;
  g.save();
  g.scale(s);
  const full = Rect.fromLTWH(0, 0, 1024, 1024);
  if (tile && round) g.clipRRect(RRect.fromRectAndRadius(full, const Radius.circular(230)));
  if (tile) g.drawRect(full, Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [_bgTop, _bgBottom]).createShader(full));
  // everything else zooms around the middle; the background always fills the tile
  g.translate(512, 512);
  g.scale(zoom);
  g.translate(-512, -512);

  final head = _head();
  // wave rings: the head's outline, grown, in lighter and lighter blues
  for (final (d, a) in [(205.0, .09), (140.0, .11), (78.0, .14)]) {
    final paint = Paint()..color = Color.fromRGBO(255, 255, 255, a);
    g.drawPath(head, paint);
    g.drawPath(head, Paint()..color = paint.color..style = PaintingStyle.stroke..strokeWidth = d * 2..strokeJoin = StrokeJoin.round);
  }
  // soft shadow under the head
  g.drawPath(head.shift(const Offset(-8, 14)), Paint()..color = const Color(0x40101A70)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 26));
  // the head: white with a faint periwinkle shade toward the corner
  // (also stroked with round joins, which softens the ear tips)
  final fur = Paint()..shader = const RadialGradient(center: Alignment(-.2, -.35), radius: .85, colors: [Color(0xFFFFFFFF), Color(0xFFEEF1FF), Color(0xFFCFD7FF)], stops: [0, .5, 1]).createShader(const Rect.fromLTWH(180, 200, 980, 980));
  g.drawPath(head, fur);
  g.drawPath(head, Paint()..shader = fur.shader..style = PaintingStyle.stroke..strokeWidth = 26..strokeJoin = StrokeJoin.round);
  // inner ears
  final inner = Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFB7C2FF), Color(0xFFDCE2FF)]).createShader(const Rect.fromLTWH(200, 230, 760, 360));
  g.drawPath(_innerEar(const Offset(272, 432), const Offset(352, 560), 46), inner);
  g.drawPath(_innerEar(const Offset(872, 282), const Offset(808, 430), 46), inner);

  // cheeks
  final blush = Paint()..color = const Color(0x55899DFE)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22);
  g.drawOval(Rect.fromCenter(center: const Offset(452, 842), width: 120, height: 64), blush);
  g.drawOval(Rect.fromCenter(center: const Offset(880, 790), width: 130, height: 68), blush);

  // eyes and brows; the head is tilted, so the face follows the line between the eyes
  const eyeL = Offset(500, 712), eyeR = Offset(752, 650);
  _eye(g, eyeL, 92, 0);
  _eye(g, eyeR, 104, 0);
  final brow = Paint()..color = _brow..style = PaintingStyle.stroke..strokeWidth = 15..strokeCap = StrokeCap.round;
  g.drawArc(Rect.fromCircle(center: const Offset(482, 640), radius: 70), pi * 1.2, pi * .32, false, brow);
  g.drawArc(Rect.fromCircle(center: const Offset(770, 560), radius: 74), pi * 1.38, pi * .3, false, brow);

  // nose, mouth and a little lime tongue: centred below the eyes and tilted with them
  final along = eyeR - eyeL, tilt = along.direction, down = Offset(-along.dy, along.dx) / along.distance;
  final nose = (eyeL + eyeR) / 2 + down * 138;
  g.save();
  g.translate(nose.dx, nose.dy);
  g.rotate(tilt);
  g.translate(-nose.dx, -nose.dy);
  g.drawRRect(RRect.fromRectAndCorners(Rect.fromCenter(center: nose, width: 78, height: 50), topLeft: const Radius.circular(24), topRight: const Radius.circular(24), bottomLeft: const Radius.circular(30), bottomRight: const Radius.circular(30)), Paint()..color = _navy);
  g.drawOval(Rect.fromCenter(center: nose + const Offset(-14, -10), width: 22, height: 10), Paint()..color = const Color(0x66FFFFFF));
  final mouth = Path()
    ..moveTo(nose.dx - 52, nose.dy + 46)
    ..quadraticBezierTo(nose.dx - 26, nose.dy + 74, nose.dx, nose.dy + 44)
    ..quadraticBezierTo(nose.dx + 26, nose.dy + 74, nose.dx + 52, nose.dy + 46);
  g.drawPath(Path()..addOval(Rect.fromCenter(center: nose + const Offset(0, 82), width: 46, height: 52)), Paint()..color = _lime);
  g.drawLine(nose + const Offset(0, 22), nose + const Offset(0, 46), Paint()..color = _navy..strokeWidth = 10..strokeCap = StrokeCap.round);
  g.drawPath(mouth, Paint()..color = _navy..style = PaintingStyle.stroke..strokeWidth = 10..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round);
  g.restore();
  g.restore();
}

/// the puppy in one colour for the top of an Android phone and the corner of a notification: Android paints every dot of such a
/// picture in its own colour, so the eyes, the nose and the ears are holes. Simpler than the icon: it is seen at 12–24 dp
void paintNotify(Canvas g, double size) {
  const from = Offset(188, 186), side = 980.0;
  g.save();
  g.scale(size / side);
  g.translate(-from.dx, -from.dy);
  final box = from & const Size(side, side);
  g.clipRRect(RRect.fromRectAndCorners(box, bottomLeft: const Radius.circular(360), bottomRight: const Radius.circular(360)));
  g.saveLayer(box, Paint());
  final ink = Paint()..color = const Color(0xFFFFFFFF);
  final head = _head();
  g.drawPath(head, ink);
  g.drawPath(head, Paint()..color = ink.color..style = PaintingStyle.stroke..strokeWidth = 26..strokeJoin = StrokeJoin.round);
  final hole = Paint()..blendMode = BlendMode.clear;
  const eyeL = Offset(500, 712), eyeR = Offset(752, 650);
  for (final (c, r) in [(eyeL, 104.0), (eyeR, 116.0)]) {
    g.drawCircle(c, r, hole);
    g.drawCircle(c + Offset(r * .32, -r * .32), r * .36, ink);
  }
  final along = eyeR - eyeL, down = Offset(-along.dy, along.dx) / along.distance, nose = (eyeL + eyeR) / 2 + down * 168;
  g.translate(nose.dx, nose.dy);
  g.rotate(along.direction);
  g.drawOval(Rect.fromCenter(center: Offset.zero, width: 118, height: 84), hole);
  g.restore();
  g.restore();
}

Future<void> _writeNotify(String path, int px) async {
  final rec = ui.PictureRecorder();
  paintNotify(Canvas(rec), px.toDouble());
  final png = await (await rec.endRecording().toImage(px, px)).toByteData(format: ui.ImageByteFormat.png);
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(png!.buffer.asUint8List());
}

Future<void> _write(String path, int px, {bool round = true, double zoom = 1}) async {
  final rec = ui.PictureRecorder();
  paintIcon(Canvas(rec), px.toDouble(), round: round, zoom: zoom);
  final img = await rec.endRecording().toImage(px, px);
  final png = await img.toByteData(format: ui.ImageByteFormat.png);
  final f = File(path);
  f.parent.createSync(recursive: true);
  f.writeAsBytesSync(png!.buffer.asUint8List());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('write the app icon', () async {
    final only = Platform.environment['ICON_PREVIEW'];
    if (only != null) {
      // a quick look while designing: one big tile and a small one
      await _write('$only/icon-preview-1024.png', 1024);
      await _write('$only/icon-preview-maskable.png', 512, round: false, zoom: .84);
      await _write('$only/icon-preview-android.png', 432, round: false, zoom: .68);
      for (final px in [24, 36, 48, 72, 96, 384]) {
        await _writeNotify('$only/notify-$px.png', px);
      }
      return;
    }
    const root = '..', web = 'web/icons', res = 'android/app/src/main/res';
    for (final dir in ['$root/icons', web]) {
      await _write('$dir/icon-512.png', 512);
      await _write('$dir/icon-192.png', 192);
      await _write('$dir/icon-180.png', 180, round: false);            // iPhone home screen: iOS rounds it itself
      await _write('$dir/icon-maskable-512.png', 512, round: false, zoom: .84);
    }
    // Android: an adaptive icon (the launcher cuts its own shape out of a 108dp tile; the middle 72dp shows)
    // and the plain icon for older phones
    for (final (dpi, k) in [('mdpi', 1.0), ('hdpi', 1.5), ('xhdpi', 2.0), ('xxhdpi', 3.0), ('xxxhdpi', 4.0)]) {
      await _write('$res/mipmap-$dpi/ic_launcher.png', (48 * k).round());
      await _write('$res/mipmap-$dpi/ic_launcher_background.png', (108 * k).round(), round: false, zoom: .68);
      await _writeNotify('$res/drawable-$dpi/ic_notify.png', (24 * k).round());
    }
    // Google Play: a full square, Play rounds the corners
    await _write('$root/brand/play-store-hd/app-icon-512.png', 512, round: false);
  });
}
