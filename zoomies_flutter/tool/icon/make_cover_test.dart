// Draws the Zoomies Facebook cover in the app icon's look.
//
//   cd zoomies_flutter
//   flutter test tool/icon/make_cover_test.dart
//
// 1640 × 624 (Facebook shows it at 820 × 312 on a computer). The icon's blue, the puppy peeking in from
// the bottom right with its wave rings, and on the left the logo, the headline and what the app does.
// Facebook's phone app crops the sides to about the middle 1110 px, so the words and the puppy's face stay
// inside x 265–1375; the bottom left is kept clear for the page's profile picture.
//
// Needs Manrope (the words) and Fredoka Bold (the wordmark) installed for the user (Windows:
// %LOCALAPPDATA%\Microsoft\Windows\Fonts). Writes brand/facebook-cover-1640x624.png.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'make_icon_test.dart' as icon;

const w = 1640.0, h = 624.0;
const _bgTop = Color(0xFF8293FF), _bgBottom = Color(0xFF3B4FE6), _lime = Color(0xFFB2EB06), _navy = Color(0xFF070F36);

TextStyle _manrope(double size, double weight, Color color, {double spacing = 0, double height = 1.1}) => TextStyle(
      fontFamily: 'Manrope',
      fontSize: size,
      fontVariations: [FontVariation('wght', weight)],
      color: color,
      letterSpacing: spacing,
      height: height,
    );

TextPainter _text(InlineSpan span, {double maxWidth = w}) => TextPainter(text: span, textDirection: TextDirection.ltr)..layout(maxWidth: maxWidth);

/// the app's wordmark, as the Wordmark widget draws it: "Z", two round eyes, "mies"; [s] is the font size.
/// Returns its width.
double _wordmark(Canvas g, Offset at, double s) {
  final style = TextStyle(fontFamily: 'Fredoka', fontSize: s, fontWeight: FontWeight.w700, color: const Color(0xFFFFFFFF), height: 1);
  final z = _text(TextSpan(text: 'Z', style: style)), mies = _text(TextSpan(text: 'mies', style: style));
  var x = at.dx;
  z.paint(g, Offset(x, at.dy));
  x += z.width;
  final mid = at.dy + z.height / 2 + .04 * s;
  for (final dy in [.06, -.07]) {
    x += .02 * s;
    final c = Offset(x + .28 * s, mid + dy * s);
    g.drawCircle(c, .28 * s, Paint()..color = const Color(0xFFFFFFFF));
    g.drawCircle(c, .28 * s - .035 * s, Paint()..color = _navy..style = PaintingStyle.stroke..strokeWidth = .07 * s);
    g.drawCircle(c, .12 * s, Paint()..color = _navy);
    x += .56 * s + .02 * s;
  }
  mies.paint(g, Offset(x, at.dy));
  return x + mies.width - at.dx;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('write the Facebook cover', () async {
    final fonts = '${Platform.environment['LOCALAPPDATA']}/Microsoft/Windows/Fonts';
    final manrope = File('$fonts/Manrope.ttf').readAsBytesSync();
    await (FontLoader('Manrope')..addFont(Future.value(ByteData.sublistView(manrope)))).load();
    final fredoka = File('$fonts/Fredoka-Bold.ttf').readAsBytesSync();
    await (FontLoader('Fredoka')..addFont(Future.value(ByteData.sublistView(fredoka)))).load();

    final rec = ui.PictureRecorder();
    final g = Canvas(rec);
    const full = Rect.fromLTWH(0, 0, w, h);
    g.clipRect(full);
    g.drawRect(full, Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [_bgTop, _bgBottom]).createShader(full));
    // a soft light behind the words, so the left side isn't flat
    g.drawCircle(const Offset(420, 250), 520, Paint()..shader = const RadialGradient(colors: [Color(0x26FFFFFF), Color(0x00FFFFFF)]).createShader(Rect.fromCircle(center: const Offset(420, 250), radius: 520)));

    // the puppy from the icon: its face around x 1188, ears near the top, the rest running off the bottom
    const k = .66;
    g.save();
    g.translate(1188 - 626 * k, 380 - 680 * k);
    icon.paintIcon(g, 1024 * k, tile: false);
    g.restore();

    // the words, from x 282
    const x0 = 282.0;
    var y = 108.0;
    _wordmark(g, Offset(x0, y), 100);
    y += 100 + 26;

    final white = _manrope(62, 800, const Color(0xFFFFFFFF), spacing: -1.5);
    final head = _text(TextSpan(style: white, children: [
      const TextSpan(text: 'Амьтдын тань\nбүх хэрэгцээ\n'),
      TextSpan(text: 'нэг дор', style: white.copyWith(color: _lime)),
    ]));
    // a faint shadow so the white reads on the light blue
    g.save();
    g.translate(0, 3);
    _text(TextSpan(style: white.copyWith(color: const Color(0x33101A70)), text: 'Амьтдын тань\nбүх хэрэгцээ\nнэг дор')).paint(g, Offset(x0, y));
    g.restore();
    head.paint(g, Offset(x0, y));
    y += head.height + 30;

    // what the app does, as pills
    var x = x0;
    for (final label in ['Эрүүл мэнд', 'Дэлгүүр', 'Мал эмнэлэг', 'Үрчлэлт']) {
      final t = _text(TextSpan(text: label, style: _manrope(21, 700, const Color(0xFFFFFFFF))));
      final pill = RRect.fromRectAndRadius(Rect.fromLTWH(x, y, t.width + 36, 46), const Radius.circular(23));
      g.drawRRect(pill, Paint()..color = const Color(0x2EFFFFFF));
      g.drawRRect(pill, Paint()..color = const Color(0x40FFFFFF)..style = PaintingStyle.stroke..strokeWidth = 1.5);
      t.paint(g, Offset(x + 18, y + (46 - t.height) / 2));
      x += t.width + 36 + 10;
    }

    final img = await rec.endRecording().toImage(w.toInt(), h.toInt());
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    File('../brand/facebook-cover-1640x624.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}
