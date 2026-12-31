import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/* ---------- words placed on a status: the same on every screen ---------- */

/// Everything is measured on a 360 × 640 stage (9:16) that is scaled to the screen, so lines break at the same place for everybody.
const stageW = 360.0, stageH = 640.0;

/// words never go wider than this: longer lines go down to the next one
const _wrap = 324.0;

/// the top and the bottom of the stage are left to the name, the time and the buttons
const _edge = 72.0;

const textMin = 14.0, textMax = 110.0, statusChars = 300, statusTexts = 10;

const statusInks = [Colors.white, Z.navy, Z.lime, Z.blue, Z.chatFill, Color(0xFFE5202B), Color(0xFFFF9A3D), Color(0xFFFFD84D), Color(0xFF3DDC5B), Color(0xFFFF7EB6)];

const statusBacks = [
  [Color(0xFF6E64E8), Color(0xFF3B31B5)],
  [Color(0xFF1B2A6B), Color(0xFF070F36)],
  [Color(0xFF7FDBFF), Color(0xFF899DFE)],
  [Color(0xFFFF9A8B), Color(0xFFC2408F)],
  [Color(0xFFFFB347), Color(0xFFE5532B)],
  [Color(0xFF43C59E), Color(0xFF14665C)],
  [Color(0xFF9B5DE5), Color(0xFFF15BB5)],
  [Color(0xFF4A4E69), Color(0xFF16161D)],
];

/// all of these have the Mongolian letters Ө and Ү
final statusFonts = <(String, TextStyle Function(double, Color))>[
  ('Энгийн', (z, c) => GoogleFonts.manrope(fontSize: z, fontWeight: FontWeight.w800, color: c, height: 1.28)),
  ('Сонгодог', (z, c) => GoogleFonts.playfairDisplay(fontSize: z, fontWeight: FontWeight.w700, color: c, height: 1.28)),
  ('Бичмэл', (z, c) => GoogleFonts.caveat(fontSize: z * 1.18, fontWeight: FontWeight.w700, color: c, height: 1.1)),
  ('Өндөр', (z, c) => GoogleFonts.oswald(fontSize: z, fontWeight: FontWeight.w600, color: c, height: 1.32)),
  ('Гоёмсог', (z, c) => GoogleFonts.lobster(fontSize: z * 1.05, color: c, height: 1.26)),
];

class StatusText {
  StatusText({this.s = '', this.x = .5, this.y = .5, this.z = 30, this.r = 0, this.ink = 0, this.back = 0, this.align = 1, this.font = 0});
  StatusText.from(Map m)
      : s = (m['s'] ?? '').toString(),
        x = _n(m['x'], .5).clamp(0, 1),
        y = _n(m['y'], .5).clamp(0, 1),
        z = _n(m['z'], 30).clamp(6, textMax),
        r = _n(m['r'], 0),
        ink = _n(m['c'], 0).round().clamp(0, statusInks.length - 1),
        back = _n(m['b'], 0).round().clamp(0, 2),
        align = _n(m['a'], 1).round().clamp(0, 2),
        font = _n(m['f'], 0).round().clamp(0, statusFonts.length - 1);

  static double _n(Object? v, double or) => v is num && v.isFinite ? v.toDouble() : or;

  String s;
  double x, y; // the middle of the words, 0..1 of the stage
  double z; // letter size on the stage
  double r; // turned, in radians
  int ink, back, align, font; // back: 0 none, 1 filled, 2 dark glass

  StatusText copy() => StatusText(s: s, x: x, y: y, z: z, r: r, ink: ink, back: back, align: align, font: font);
  Map<String, dynamic> toJson() => {'s': s, 'x': _r(x), 'y': _r(y), 'z': _r(z), 'r': _r(r), 'c': ink, 'b': back, 'a': align, 'f': font};
  static double _r(double v) => (v * 10000).round() / 10000;

  Color get _fill => statusInks[ink];
  Color get letters => back == 1 ? (_fill.computeLuminance() > .4 ? Z.navy : Colors.white) : _fill;
  Color get box => back == 1 ? _fill : back == 2 ? const Color(0x8C000000) : Colors.transparent;
  TextAlign get textAlign => const [TextAlign.left, TextAlign.center, TextAlign.right][align];

  /// [k]: how much bigger than the stage it is drawn
  TextStyle style([double k = 1]) {
    final t = statusFonts[font].$2(z * k, letters);
    if (back != 0) return t;
    return t.copyWith(shadows: [Shadow(color: ink == 1 ? const Color(0x59FFFFFF) : const Color(0x8C000000), blurRadius: z * k * .22, offset: Offset(0, z * k * .03))]);
  }

  EdgeInsets pad([double k = 1]) => EdgeInsets.symmetric(horizontal: (6 + z * .28) * k, vertical: (3 + z * .12) * k);
  double radius([double k = 1]) => min(20, 6 + z * .3) * k;

  /// its size on the stage before it is turned, and the width of its longest word
  (Size, double) measure() {
    final p = pad(), t = TextPainter(text: TextSpan(text: s, style: style()), textAlign: textAlign, textDirection: TextDirection.ltr, textWidthBasis: TextWidthBasis.longestLine)..layout(maxWidth: _wrap - p.horizontal);
    final out = (Size(t.width + p.horizontal, t.height + p.vertical), t.minIntrinsicWidth + p.horizontal);
    t.dispose();
    return out;
  }

  /// the upright box around the turned words
  Size bounds(Size b) => Size(b.width * cos(r).abs() + b.height * sin(r).abs(), b.width * sin(r).abs() + b.height * cos(r).abs());

  /// keeps every word whole and on the stage: too big gets smaller, too far comes back
  void fit() {
    const w = stageW - 12, h = stageH - 2 * _edge;
    z = z.clamp(6, textMax);
    var (b, word) = measure();
    var o = bounds(b);
    while (z > 6 && (word > _wrap + .5 || o.width > w || o.height > h)) {
      z = max(6, z * .97);
      (b, word) = measure();
      o = bounds(b);
    }
    double keep(double at, double half, double from, double to) => to - from <= half * 2 ? (from + to) / 2 : at.clamp(from + half, to - half);
    x = keep(x * stageW, o.width / 2, 6, stageW - 6) / stageW;
    y = keep(y * stageH, o.height / 2, _edge, stageH - _edge) / stageH;
  }

  /// is this point of the stage on the words? (a little around them counts too)
  bool hit(Offset p) {
    final d = p - Offset(x * stageW, y * stageH), b = measure().$1;
    final q = Offset(d.dx * cos(r) + d.dy * sin(r), -d.dx * sin(r) + d.dy * cos(r));
    return q.dx.abs() <= max(b.width / 2 + 8, 24) && q.dy.abs() <= max(b.height / 2 + 8, 24);
  }
}

/// what is saved with a status: the background (of a status of words alone) and the words
class StatusLook {
  StatusLook(this.texts, {this.back = 0});
  final List<StatusText> texts;
  final int back;

  static StatusLook? from(Object? j) {
    if (j is! Map || j['t'] is! List) return null;
    final t = [for (final x in j['t'] as List) if (x is Map) StatusText.from(x)]..removeWhere((x) => x.s.trim().isEmpty);
    return t.isEmpty ? null : StatusLook(t, back: StatusText._n(j['g'], 0).round().clamp(0, statusBacks.length - 1));
  }

  Map<String, dynamic> toJson() => {'g': back, 't': [for (final t in texts) t.toJson()]};
  String get plain => texts.map((t) => t.s).join('\n');
}

/// the 9:16 stage in the middle of the screen: the photo or video, with the words on it
class StatusStage extends StatelessWidget {
  const StatusStage({super.key, this.media, required this.texts, this.dim});
  final Widget? media;
  final List<StatusText> texts;
  final StatusText? dim; // about to be deleted

  /// how big the stage is on a screen of this size
  static double scale(Size s) => min(s.width / stageW, s.height / stageH);

  @override
  Widget build(BuildContext context) => Center(
        child: AspectRatio(
          aspectRatio: stageW / stageH,
          child: Stack(fit: StackFit.expand, children: [
            ?media,
            FittedBox(
              child: SizedBox(
                width: stageW, height: stageH,
                child: Stack(clipBehavior: Clip.none, children: [
                  for (final t in texts)
                    Positioned(
                      left: t.x * stageW, top: t.y * stageH,
                      child: FractionalTranslation(
                        translation: const Offset(-.5, -.5),
                        child: Transform.rotate(
                          angle: t.r,
                          child: AnimatedScale(
                            scale: t == dim ? .5 : 1,
                            duration: const Duration(milliseconds: 160),
                            child: Opacity(
                              opacity: t == dim ? .6 : 1,
                              child: Container(
                                constraints: const BoxConstraints(maxWidth: _wrap),
                                padding: t.pad(),
                                decoration: BoxDecoration(color: t.box, borderRadius: BorderRadius.circular(t.radius())),
                                child: Text(t.s, textAlign: t.textAlign, textWidthBasis: TextWidthBasis.longestLine, textScaler: TextScaler.noScaling, style: t.style()),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ]),
              ),
            ),
          ]),
        ),
      );
}

/// the whole screen behind the stage: a colour, or the photo itself, blurred
class StatusBack extends StatelessWidget {
  const StatusBack({super.key, this.thumb, this.back});
  final String? thumb;
  final int? back;
  @override
  Widget build(BuildContext context) {
    if (back != null) return DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: statusBacks[back!])), child: const SizedBox.expand());
    if (thumb == null) return const ColoredBox(color: Colors.black, child: SizedBox.expand());
    return ClipRect(
      child: Stack(fit: StackFit.expand, children: [
        ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28, tileMode: TileMode.clamp), child: Image.memory(base64Decode(thumb!), fit: BoxFit.cover, gaplessPlayback: true)),
        const ColoredBox(color: Color(0x73000000)),
      ]),
    );
  }
}
