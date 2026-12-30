// Draws the Zoomies wordmark ("Z", two round eyes, "mies") as transparent PNGs, the way the app's
// Wordmark widget draws it at rest.
//
//   cd zoomies_flutter
//   flutter test tool/icon/make_wordmark_test.dart
//
// Writes brand/zoomies-wordmark-navy.png (for light backgrounds) and brand/zoomies-wordmark-white.png
// (for the blue, the navy and photos). Needs Fredoka Bold installed for the user
// (Windows: %LOCALAPPDATA%\Microsoft\Windows\Fonts).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _navy = Color(0xFF070F36), _white = Color(0xFFFFFFFF);

TextPainter _text(String s, TextStyle style) => TextPainter(text: TextSpan(text: s, style: style), textDirection: TextDirection.ltr)..layout();

/// paints the wordmark with its top left at [at]; [s] is the font size. Returns its width.
double paintWordmark(Canvas g, Offset at, double s, Color ink) {
  final style = TextStyle(fontFamily: 'Fredoka', fontSize: s, fontWeight: FontWeight.w700, color: ink, height: 1);
  final z = _text('Z', style), mies = _text('mies', style);
  var x = at.dx;
  z.paint(g, Offset(x, at.dy));
  x += z.width;
  final mid = at.dy + z.height / 2 + .04 * s;
  for (final dy in [.06, -.07]) {
    x += .02 * s;
    final c = Offset(x + .28 * s, mid + dy * s);
    g.drawCircle(c, .28 * s, Paint()..color = _white);
    g.drawCircle(c, .28 * s - .035 * s, Paint()..color = _navy..style = PaintingStyle.stroke..strokeWidth = .07 * s);
    g.drawCircle(c, .12 * s, Paint()..color = _navy);
    x += .56 * s + .02 * s;
  }
  mies.paint(g, Offset(x, at.dy));
  return x + mies.width - at.dx;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('write the wordmark', () async {
    final fonts = '${Platform.environment['LOCALAPPDATA']}/Microsoft/Windows/Fonts';
    final fredoka = File('$fonts/Fredoka-Bold.ttf').readAsBytesSync();
    await (FontLoader('Fredoka')..addFont(Future.value(ByteData.sublistView(fredoka)))).load();

    const s = 240.0, pad = 24.0;
    // measure once on a throwaway canvas
    final width = paintWordmark(Canvas(ui.PictureRecorder()), Offset.zero, s, _navy);
    final pw = (width + pad * 2).ceil(), ph = (s * .96 + pad * 2).ceil();
    for (final (name, ink) in [('navy', _navy), ('white', _white)]) {
      final rec = ui.PictureRecorder();
      paintWordmark(Canvas(rec), const Offset(pad, pad), s, ink);
      final img = await rec.endRecording().toImage(pw, ph);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      File('../brand/zoomies-wordmark-$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    }
  });
}
