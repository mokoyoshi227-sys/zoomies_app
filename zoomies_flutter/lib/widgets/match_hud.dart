import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'common.dart';
import 'match_tile.dart';
import 'pup.dart';

/// The board over the matching game: the puppy in a round window, the score, what is still to be collected, the moves
/// left and the way to the three stars. Drawn on a sheet of [sheet] and scaled to the width it gets.
class MatchHud extends StatelessWidget {
  const MatchHud({super.key, required this.beat, required this.pose, required this.wear, required this.level, required this.score, required this.moves, required this.goals, required this.marks, required this.onGear});
  static const sheet = Size(490, 168);

  final Listenable beat;
  final PupPose pose;
  final Map<String, String> wear;
  final int level, score, moves;
  final List<(int, int)> goals; // the kind, and how many are left
  final List<int> marks;
  final VoidCallback onGear;

  static const _red = Color(0xFF9B1C1C), _sky = Color(0xFFA9EBFF);

  /// where goal [i] of [n] is on the sheet
  static Offset goalAt(int i, int n) => Offset(268 + (i - (n - 1) / 2) * 68, 82);

  /// how full the bar is: each star has its fixed place on it
  static const places = [.2, .46, .76];
  static double filled(int score, List<int> marks) {
    var from = 0, at = 0.0;
    for (var i = 0; i < 3; i++) {
      if (score < marks[i]) return at + (places[i] - at) * (score - from) / max(1, marks[i] - from);
      from = marks[i];
      at = places[i];
    }
    return min(1, at + (1 - at) * (score - from) / max(1, marks[2] - marks[1]) / 1.5);
  }

  @override
  Widget build(BuildContext context) => AspectRatio(
        aspectRatio: sheet.width / sheet.height,
        child: FittedBox(
          child: SizedBox.fromSize(
            size: sheet,
            child: MediaQuery.withNoTextScaling(
              child: Stack(clipBehavior: Clip.none, children: [
                const Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _Frame()))),
                Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _Window(beat, pose, wear)))),
                Positioned(
                  left: 196, width: 144, top: 21, height: 27,
                  child: Semantics(
                    label: '$score оноо',
                    excludeSemantics: true,
                    child: Center(child: Text('– $score –', maxLines: 1, style: Z.logo(size: 20, color: _sky, height: 1))),
                  ),
                ),
                for (final (i, (kind, left)) in goals.indexed)
                  Positioned.fromRect(
                    rect: Rect.fromCenter(center: goalAt(i, goals.length), width: 64, height: 60),
                    child: Semantics(label: left == 0 ? 'Биелсэн' : '$left үлдсэн', excludeSemantics: true, child: GoalPic(kind, left)),
                  ),
                Positioned(
                  left: 393, width: 74, top: 54, height: 62,
                  child: Semantics(
                    label: '$moves нүүдэл',
                    excludeSemantics: true,
                    child: Center(child: Text('$moves', maxLines: 1, style: Z.logo(size: 43, weight: FontWeight.w700, color: moves <= 5 ? const Color(0xFFE02020) : _red, height: 1))),
                  ),
                ),
                Positioned(
                  left: 146, width: 324, top: 128, height: 36,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: filled(score, marks)),
                    duration: const Duration(milliseconds: 500),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, _) => CustomPaint(painter: _Bar(v)),
                  ),
                ),
                Positioned(
                  left: 32, width: 90, top: 141, height: 25,
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFD23F), Color(0xFFF5A300)]),
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: const Color(0xFFFFF3C4), width: 2),
                    ),
                    child: Text('$level-р үе', maxLines: 1, style: Z.ui(size: 14, weight: FontWeight.w800, color: const Color(0xFF6B3A00), height: 1)),
                  ),
                ),
                Positioned(
                  right: 0, top: 0, width: 46, height: 46,
                  child: Semantics(button: true, label: 'Тохиргоо', child: Press(onTap: onGear, child: const Center(child: CustomPaint(size: Size.square(38), painter: _Gear())))),
                ),
              ]),
            ),
          ),
        ),
      );
}

/// something to collect: its block with the number left, or a green tick
class GoalPic extends StatelessWidget {
  const GoalPic(this.kind, this.left, {super.key});
  final int kind, left;
  @override
  Widget build(BuildContext context) => Stack(clipBehavior: Clip.none, children: [
        Positioned(left: 7, top: 5, child: TilePic(tiles[kind], size: 46)),
        Positioned(
          right: 0, bottom: 0,
          child: left == 0
              ? const TweenPop(child: CustomPaint(size: Size(30, 27), painter: _Tick()))
              : Stack(children: [
                  for (final edge in [true, false])
                    Text(
                      '$left',
                      style: Z.logo(size: 24, weight: FontWeight.w700, height: 1).copyWith(
                        color: edge ? null : MatchHud._red,
                        foreground: edge ? (Paint()..style = PaintingStyle.stroke..strokeWidth = 5..strokeJoin = StrokeJoin.round..color = const Color(0xFFFFF6E0)) : null,
                      ),
                    ),
                ]),
        ),
      ]);
}

/// comes up with a small bounce
class TweenPop extends StatelessWidget {
  const TweenPop({super.key, required this.child, this.ms = 380});
  final Widget child;
  final int ms;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: ms),
        curve: Curves.easeOutBack,
        builder: (_, v, child) => Transform.scale(scale: v, child: child),
        child: child,
      );
}

Paint _down(Rect r, List<Color> c) => Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: c).createShader(r);
Paint _line(Color c, double w) => Paint()..color = c..style = PaintingStyle.stroke..strokeWidth = w..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;

const _eye = Offset(77, 82); // the middle of the round window
const _edge = Color(0xFF16B4F2), _deep = Color(0xFF025AA8);

class _Frame extends CustomPainter {
  const _Frame();
  @override
  void paint(Canvas g, Size z) {
    const r = Rect.fromLTRB(80, 17, 482, 150);
    final all = RRect.fromRectAndRadius(r, const Radius.circular(20));
    g.drawRRect(all.shift(const Offset(0, 4)), Paint()..color = const Color(0x40021B45)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
    g.drawRRect(all, _down(r, const [Color(0xFF0B93E6), Color(0xFF0673CC)]));
    g.drawRRect(all.deflate(1.5), _line(_edge, 3));
    _box(g, const Rect.fromLTRB(153, 40, 383, 119), 268, 78);
    _box(g, const Rect.fromLTRB(393, 40, 467, 119), 430, 27);
    // two arrows over the moves
    final p = _line(MatchHud._sky, 3);
    for (final (y, s) in const [(32.0, -1.0), (42.0, 1.0)]) {
      g.drawLine(Offset(430 - 7 * s, y), Offset(430 + 7 * s, y), p);
      g.drawPath(Path()..moveTo(430 + 3 * s, y - 3.5)..lineTo(430 + 7 * s, y)..lineTo(430 + 3 * s, y + 3.5), p);
    }
  }

  /// a cream box; the blue hangs a little into it from above, [half] wide to each side of [mid]
  void _box(Canvas g, Rect r, double mid, double half) {
    const c = 13.0, dip = 10.0;
    final p = Path()
      ..moveTo(r.left + c, r.top)
      ..lineTo(mid - half, r.top)
      ..cubicTo(mid - half * .72, r.top, mid - half * .75, r.top + dip, mid - half * .4, r.top + dip)
      ..lineTo(mid + half * .4, r.top + dip)
      ..cubicTo(mid + half * .75, r.top + dip, mid + half * .72, r.top, mid + half, r.top)
      ..lineTo(r.right - c, r.top)
      ..quadraticBezierTo(r.right, r.top, r.right, r.top + c)
      ..lineTo(r.right, r.bottom - c)
      ..quadraticBezierTo(r.right, r.bottom, r.right - c, r.bottom)
      ..lineTo(r.left + c, r.bottom)
      ..quadraticBezierTo(r.left, r.bottom, r.left, r.bottom - c)
      ..lineTo(r.left, r.top + c)
      ..quadraticBezierTo(r.left, r.top, r.left + c, r.top)
      ..close();
    g.drawPath(p, _line(const Color(0xFF3CC3F7), 8));
    g.drawPath(p, _line(_deep, 5));
    g.drawPath(p, _down(r, const [Color(0xFFFFF3D9), Color(0xFFFAE3B8)]));
    g.save();
    g.clipPath(p);
    g.drawPath(p, _line(const Color(0xFFD9A06B), 5)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5));
    g.restore();
  }

  @override
  bool shouldRepaint(_Frame o) => false;
}

/// the puppy looks out of a round window; its ears and hat may stand out over the top
class _Window extends CustomPainter {
  _Window(Listenable beat, this.pose, this.wear) : super(repaint: beat);
  final PupPose pose;
  final Map<String, String> wear;
  @override
  void paint(Canvas g, Size z) {
    final whole = Rect.fromCircle(center: _eye, radius: 73);
    g.drawCircle(_eye, 73, Paint()..color = const Color(0xFF0B79CC));
    g.drawCircle(_eye, 71, _down(whole, const [Color(0xFF3FE0FF), Color(0xFF0BA5EC)]));
    g.drawCircle(_eye, 61, Paint()..color = const Color(0xFF067ACB));
    g.drawCircle(_eye, 59, _down(whole, const [Color(0xFF0A3F8F), Color(0xFF062A66)]));
    const k = .47;
    g.save();
    g.clipPath(Path()
      ..addOval(Rect.fromCircle(center: _eye, radius: 59))
      ..addRect(Rect.fromLTRB(_eye.dx - 59, -60, _eye.dx + 59, _eye.dy)));
    g.translate(_eye.dx - 160 * k, _eye.dy + 2 - 232 * k + pose.jump * .28);
    g.scale(k);
    paintPup(g, pose, wear: wear, shadow: false);
    g.restore();
  }

  @override
  bool shouldRepaint(_Window o) => true;
}

/// a star with round points, [r] big
Path roundStar(Offset c, double r) {
  final p = Path();
  for (var i = 0; i < 10; i++) {
    final a = -pi / 2 + i * pi / 5, q = c + Offset(cos(a), sin(a)) * (i.isEven ? r : r * .56);
    i == 0 ? p.moveTo(q.dx, q.dy) : p.lineTo(q.dx, q.dy);
  }
  return p..close();
}

void paintStar(Canvas g, Offset c, double r, bool on) {
  final p = roundStar(c, r * .72), box = Rect.fromCircle(center: c, radius: r);
  g.drawPath(p, _line(const Color(0xFF16A6EA), r * .95));
  g.drawPath(p, _line(const Color(0xFFFFF3D9), r * .6));
  g.drawPath(p, _line(on ? const Color(0xFFE99A00) : const Color(0xFF7A2A10), r * .2));
  g.drawPath(p, _down(box, on ? const [Color(0xFFFFE14D), Color(0xFFFFB400)] : const [Color(0xFF8E3A1A), Color(0xFF9F4520)]));
  if (on) g.drawCircle(c + Offset(-r * .16, -r * .22), r * .12, Paint()..color = const Color(0xCCFFFFFF));
}

class StarPic extends StatelessWidget {
  const StarPic(this.on, {super.key, required this.size});
  final bool on;
  final double size;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _Star(on));
}

class _Star extends CustomPainter {
  const _Star(this.on);
  final bool on;
  @override
  void paint(Canvas g, Size z) => paintStar(g, z.center(Offset(0, z.height * .03)), z.width * .42, on);
  @override
  bool shouldRepaint(_Star o) => o.on != on;
}

class _Bar extends CustomPainter {
  const _Bar(this.v);
  final double v;
  @override
  void paint(Canvas g, Size z) {
    final r = Rect.fromLTRB(0, 9, z.width, 27), all = RRect.fromRectAndRadius(r, const Radius.circular(9));
    g.drawRRect(all, Paint()..color = _deep);
    g.drawRRect(all.deflate(1.2), _line(const Color(0xFF2CC4FF), 2.4));
    final w = (r.width - 7) * v;
    if (w > 2) {
      g.save();
      g.clipRRect(all.deflate(3.5));
      final f = Rect.fromLTRB(r.left + 3.5, r.top + 3.5, r.left + 3.5 + w, r.bottom - 3.5);
      g.drawRRect(RRect.fromRectAndRadius(f, const Radius.circular(6)), _down(f, const [Color(0xFF9BEA4A), Color(0xFF3FAE1E)]));
      g.drawRRect(RRect.fromLTRBR(f.left + 4, f.top + 1.8, max(f.left + 4, f.right - 4), f.top + 4, const Radius.circular(2)), Paint()..color = const Color(0x80FFFFFF));
      g.restore();
    }
    for (final p in MatchHud.places) {
      paintStar(g, Offset(z.width * p, 18), 15, v >= p - .0001);
    }
  }

  @override
  bool shouldRepaint(_Bar o) => o.v != v;
}

class _Tick extends CustomPainter {
  const _Tick();
  @override
  void paint(Canvas g, Size z) {
    final p = Path()..moveTo(5, z.height * .56)..lineTo(z.width * .36, z.height - 6)..lineTo(z.width - 5, 5);
    Paint flat(Color c, double w) => _line(c, w)..strokeCap = StrokeCap.square..strokeJoin = StrokeJoin.miter;
    g.drawPath(p, flat(const Color(0xFF0B6B1C), 9));
    g.drawPath(p, flat(const Color(0xFF2FC53B), 5.5));
    g.drawPath(p.shift(const Offset(-.4, -1)), flat(const Color(0xFF8FF08A), 1.4));
  }

  @override
  bool shouldRepaint(_Tick o) => false;
}

class _Gear extends CustomPainter {
  const _Gear();
  @override
  void paint(Canvas g, Size z) {
    final c = z.center(Offset.zero), r = z.width / 2, box = Offset.zero & z;
    g.drawCircle(c + const Offset(0, 2), r, Paint()..color = const Color(0x40021B45));
    g.drawCircle(c, r, Paint()..color = const Color(0xFF087C93));
    g.drawCircle(c, r - 1.8, _down(box, const [Color(0xFF4FE3DE), Color(0xFF109DB0)]));
    // drawn piece by piece: joined into one shape, the browser fills the gaps between the teeth
    for (final (dy, color) in const [(1.5, Color(0xFF0B7F95)), (0.0, Color(0xFFFFF3D0))]) {
      final p = Paint()..color = color;
      g.save();
      g.translate(c.dx, c.dy + dy);
      g.drawCircle(Offset.zero, r * .46, p);
      for (var i = 0; i < 4; i++) {
        g.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: r * .26, height: r * 1.36), Radius.circular(r * .08)), p);
        g.rotate(pi / 4);
      }
      g.restore();
    }
    g.drawCircle(c, r * .21, Paint()..color = const Color(0xFF23A9B8));
  }

  @override
  bool shouldRepaint(_Gear o) => false;
}
