import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../util.dart';

/// A smooth line over equal steps of time, drawn from left to right: a dot where there is something, a fading tint
/// under the line, and the value in a bubble for the step under the finger or the mouse.
class SimpleGraph extends StatefulWidget {
  const SimpleGraph({super.key, required this.values, required this.count, required this.top, required this.ticks, required this.color, required this.tip, this.label = '', this.tick});

  /// one for each step so far; steps still to come have none, so the line stops at today
  final List<double> values;

  /// how many steps the whole width stands for
  final int count;
  final double top;
  final List<int> ticks; // counted from 1
  final String Function(int t)? tick; // what is written under one, when it is not its number
  final Color color;

  /// what a step is called and its value, e.g. ('12-р сарын 5', '150 гр')
  final (String, String) Function(int i) tip;
  final String label;
  @override
  State<SimpleGraph> createState() => _SimpleGraphState();
}

class _SimpleGraphState extends State<SimpleGraph> with SingleTickerProviderStateMixin {
  late final draw = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  int? on;
  bool begun = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (begun) return;
    begun = true;
    MediaQuery.disableAnimationsOf(context) ? draw.value = 1 : draw.forward();
  }

  @override
  void dispose() {
    draw.dispose();
    super.dispose();
  }

  int? at(double x, double w) {
    final cell = (w - GraphPainter.left - GraphPainter.right) / widget.count, i = ((x - GraphPainter.left) / cell).floor();
    return i >= 0 && i < widget.values.length ? i : null;
  }

  void pick(int? i) {
    if (i != on) setState(() => on = i);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth, size = Size(w, (w * .44).clamp(150, 200));
        return Semantics(
          label: widget.label,
          child: MouseRegion(
            onHover: (e) => pick(at(e.localPosition.dx, w)),
            onExit: (_) => pick(null),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) {
                final i = at(d.localPosition.dx, w);
                pick(i == on && d.kind != PointerDeviceKind.mouse ? null : i);
              },
              onHorizontalDragStart: (d) => pick(at(d.localPosition.dx, w)),
              onHorizontalDragUpdate: (d) => pick(at(d.localPosition.dx, w) ?? on),
              child: CustomPaint(size: size, painter: GraphPainter(widget, on, draw, MediaQuery.textScalerOf(context))),
            ),
          ),
        );
      });
}

/// a curve through [p] that never goes past the two points it is between, so nothing looks higher or lower than it was
Path smooth(List<Offset> p) {
  final path = Path();
  if (p.isEmpty) return path;
  path.moveTo(p[0].dx, p[0].dy);
  final n = p.length;
  if (n < 2) return path;
  final d = [for (var i = 0; i < n - 1; i++) (p[i + 1].dy - p[i].dy) / (p[i + 1].dx - p[i].dx)];
  final m = [d[0], for (var i = 1; i < n - 1; i++) d[i - 1] * d[i] <= 0 ? 0.0 : 2 * d[i - 1] * d[i] / (d[i - 1] + d[i]), d[n - 2]];
  for (var i = 0; i < n - 1; i++) {
    final h = (p[i + 1].dx - p[i].dx) / 3;
    path.cubicTo(p[i].dx + h, p[i].dy + m[i] * h, p[i + 1].dx - h, p[i + 1].dy - m[i + 1] * h, p[i + 1].dx, p[i + 1].dy);
  }
  return path;
}

class GraphPainter extends CustomPainter {
  GraphPainter(this.g, this.on, this.draw, this.scaler) : super(repaint: draw);
  final SimpleGraph g;
  final int? on;
  final Animation<double> draw;
  final TextScaler scaler;
  static const left = 36.0, right = 10.0, above = 14.0, below = 24.0;

  TextPainter text(InlineSpan s) => TextPainter(text: s, textDirection: TextDirection.ltr, textScaler: scaler.clamp(maxScaleFactor: 1.3))..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final base = size.height - below, high = base - above, cell = (size.width - left - right) / g.count;
    double px(int i) => left + cell * (i + .5);
    final pts = [for (final (i, v) in g.values.indexed) Offset(px(i), base - v / g.top * high)];

    // the grid and its numbers
    final ink = TextStyle(color: Z.muted);
    final rule = Paint()..color = Z.line;
    for (final t in g.ticks) {
      canvas.drawLine(Offset(px(t - 1), above), Offset(px(t - 1), base), rule);
      final tp = text(TextSpan(text: g.tick?.call(t) ?? '$t', style: Z.ui(size: 10.5).merge(ink)));
      tp.paint(canvas, Offset(px(t - 1) - tp.width / 2, base + 7));
    }
    for (final (part, digits) in [(0.0, 0), (.5, 1), (1.0, 0)]) {
      final y = base - high * part;
      canvas.drawLine(Offset(left, y), Offset(size.width - right, y), part == 0 ? (Paint()..color = Z.pine.withValues(alpha: .2)) : rule);
      final tp = text(TextSpan(text: num0(g.top * part, digits), style: Z.ui(size: 10.5).merge(ink)));
      tp.paint(canvas, Offset(left - 6 - tp.width, y - tp.height / 2));
    }
    if (pts.isEmpty) return;

    // the line as far as it has been drawn, and the tint under that much of it
    final whole = smooth(pts), m = whole.computeMetrics().firstOrNull;
    final e = Curves.easeInOutCubic.transform(draw.value);
    var tip = pts.first.dx;
    if (m != null) {
      final to = m.length * e;
      tip = e == 1 ? pts.last.dx : m.getTangentForOffset(to)!.position.dx;
      final area = Path.from(whole)
        ..lineTo(pts.last.dx, base)
        ..lineTo(pts.first.dx, base)
        ..close();
      canvas
        ..save()
        ..clipRect(Rect.fromLTRB(0, 0, tip, base))
        ..drawPath(
          area,
          Paint()
            ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [g.color.withValues(alpha: .25), g.color.withValues(alpha: 0)])
                .createShader(Rect.fromLTRB(0, above, size.width, base)),
        )
        ..restore()
        ..drawPath(
          m.extractPath(0, to),
          Paint()
            ..color = g.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
    }

    // a dot where something was logged, popping up as the line gets there
    void dot(Offset p, double r) {
      canvas
        ..drawCircle(p, r + 2, Paint()..color = Z.card)
        ..drawCircle(p, r, Paint()..color = g.color);
    }

    final r = min(5.0, cell * .42);
    for (final (i, v) in g.values.indexed) {
      if (i == on || (v <= 0 && pts.length > 1)) continue;
      final pop = pts.length == 1 ? e : ((tip - pts[i].dx) / 14 + (e == 1 ? 1 : 0)).clamp(0.0, 1.0);
      if (pop > 0) dot(pts[i], r * pop);
    }
    if (on == null || on! >= pts.length) return;

    // the chosen step: a dashed rule down to the baseline, a bigger dot and the bubble
    final p = pts[on!];
    for (var y = p.dy + 8; y < base; y += 7) {
      canvas.drawLine(Offset(p.dx, y), Offset(p.dx, min(y + 4, base)), Paint()..color = g.color..strokeWidth = 1.5);
    }
    canvas.drawCircle(p, 12, Paint()..color = g.color.withValues(alpha: .18));
    dot(p, 6);
    final (day, value) = g.tip(on!);
    final tp = text(TextSpan(children: [
      TextSpan(text: '$day  ', style: Z.ui(size: 11.5, weight: FontWeight.w600, color: Z.onPine.withValues(alpha: .75))),
      TextSpan(text: value, style: Z.ui(size: 12.5, weight: FontWeight.w800, color: Z.onPine)),
    ]));
    final bw = tp.width + 20, bh = tp.height + 12;
    final over = p.dy - 14 - bh >= 0; // no room above a high point: beside it
    final x = over || p.dx + 16 + bw <= size.width ? (over ? p.dx - bw / 2 : p.dx + 16) : p.dx - 16 - bw;
    final box = Rect.fromLTWH(x.clamp(0, max(0, size.width - bw)), over ? p.dy - 14 - bh : max(0, p.dy - bh / 2), bw, bh);
    canvas.drawRRect(RRect.fromRectAndRadius(box, const Radius.circular(10)), Paint()..color = Z.pine);
    tp.paint(canvas, box.topLeft + const Offset(10, 6));
  }

  @override
  bool shouldRepaint(GraphPainter o) => o.on != on || o.g != g || o.scaler != scaler;
}
