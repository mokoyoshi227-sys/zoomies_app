// Draws a Zoomies desktop wallpaper in the app icon's look, with no words.
//
//   cd zoomies_flutter
//   flutter test tool/icon/make_wallpaper_test.dart
//
// The icon's blue, the puppy peeking in from the bottom right with its wave rings (plus a few wider,
// fainter ones), soft light and a few sparkles. The left and the middle stay calm for desktop icons.
// Drawn in a 1920 × 1080 design space and rendered at 1920 × 1080, 2560 × 1440 and 3840 × 2160 into brand/.
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import 'make_icon_test.dart' as icon;

const w = 1920.0, h = 1080.0;
const _bgTop = Color(0xFF8293FF), _bgBottom = Color(0xFF3B4FE6);

/// the four-point sparkle from the puppy's eyes
Path _star(Offset c, double s) {
  final p = Path()..moveTo(c.dx, c.dy - s);
  for (final (dx, dy) in [(1.0, 0.0), (0.0, 1.0), (-1.0, 0.0), (0.0, -1.0)]) {
    p.quadraticBezierTo(c.dx, c.dy, c.dx + dx * s, c.dy + dy * s);
  }
  return p..close();
}

void _glow(Canvas g, Offset c, double r, Color color) => g.drawCircle(
    c, r, Paint()..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: c, radius: r)));

void paintWallpaper(Canvas g) {
  const full = Rect.fromLTWH(0, 0, w, h);
  g.clipRect(full);
  g.drawRect(full, Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [_bgTop, _bgBottom]).createShader(full));
  // soft light: a wide glow upper left, a deeper blue pooling lower left
  _glow(g, const Offset(430, 240), 760, const Color(0x2EFFFFFF));
  _glow(g, const Offset(120, 1080), 620, const Color(0x332A3BC9));
  _glow(g, const Offset(1660, 640), 700, const Color(0x1FFFFFFF));

  // the puppy, its face a little right of the middle of the right half
  const k = .86, face = Offset(1540, 700);
  g.save();
  g.translate(face.dx - 626 * k, face.dy - 680 * k);
  g.scale(k);
  // wider, fainter waves beyond the icon's own three
  final head = icon.puppyHead();
  for (final (d, a) in [(470.0, .035), (360.0, .05), (275.0, .065)]) {
    final paint = Paint()..color = Color.fromRGBO(255, 255, 255, a);
    g.drawPath(head, paint);
    g.drawPath(head, Paint()..color = paint.color..style = PaintingStyle.stroke..strokeWidth = d * 2..strokeJoin = StrokeJoin.round);
  }
  icon.paintIcon(g, 1024, tile: false);
  g.restore();

  // a few sparkles, kept away from the puppy
  const white = Color(0xFFFFFFFF);
  for (final (x, y, s, a) in [
    (210.0, 170.0, 15.0, .75), (520.0, 330.0, 9.0, .5), (860.0, 140.0, 12.0, .6), (1180.0, 250.0, 8.0, .45),
    (330.0, 620.0, 7.0, .4), (760.0, 560.0, 13.0, .55), (1010.0, 840.0, 9.0, .45), (130.0, 900.0, 11.0, .5),
    (1460.0, 110.0, 10.0, .5), (600.0, 930.0, 6.0, .35), (1830.0, 120.0, 7.0, .4),
  ]) {
    final c = Offset(x, y);
    g.drawCircle(c, s * 2.2, Paint()..color = white.withValues(alpha: a * .18)..maskFilter = MaskFilter.blur(BlurStyle.normal, s * .9));
    g.drawPath(_star(c, s), Paint()..color = white.withValues(alpha: a));
  }
  // and small dots in between
  final rnd = Random(11);
  for (var i = 0; i < 26; i++) {
    final c = Offset(rnd.nextDouble() * w, rnd.nextDouble() * h);
    if ((c - const Offset(1600, 900)).distance < 620) continue;
    g.drawCircle(c, 2 + rnd.nextDouble() * 3, Paint()..color = white.withValues(alpha: .18 + rnd.nextDouble() * .25));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('write the wallpaper', () async {
    final out = Platform.environment['WALLPAPER_OUT'] ?? '../brand';
    for (final (pw, ph) in [(1920, 1080), (2560, 1440), (3840, 2160)]) {
      final rec = ui.PictureRecorder();
      final g = Canvas(rec)..scale(pw / w);
      paintWallpaper(g);
      final img = await rec.endRecording().toImage(pw, ph);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$out/wallpaper-${pw}x$ph.png').writeAsBytesSync(png!.buffer.asUint8List());
    }
  });
}
