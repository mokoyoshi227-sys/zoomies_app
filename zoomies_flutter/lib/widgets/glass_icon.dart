import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../icons.dart';
import '../theme.dart';

/// the colours of the card behind the glass: light, deep
const glassOrange = (Color(0xFFFFB53D), Color(0xFFF4611A));
const glassGreen = (Color(0xFF3EDB80), Color(0xFF0E8A63));
const glassRed = (Color(0xFFFF6377), Color(0xFFDD1F55));
const glassIndigo = (Color(0xFF8180FF), Color(0xFF4A3DD2));

/// An icon on a piece of glass in front of a tilted coloured card, after React Bits' Glass Icons:
/// the glass bends the card behind it at its edge. While [down] the glass is pushed in and the card swings back.
class GlassIcon extends StatefulWidget {
  const GlassIcon(this.icon, this.colors, {super.key, this.size = 41, this.down = false, this.drift = Offset.zero, this.order = 0, this.calm = false, required this.on});
  final String icon;
  final (Color, Color) colors;
  final double size; // of the glass; the card reaches out of it to the right and up
  final bool down;
  final Offset drift; // where a mouse is, -1..1: the card follows it a little
  final int order; // its turn when they come in one after another
  final bool calm; // it is simply there, without coming in
  final Color on; // what it stands on
  @override
  State<GlassIcon> createState() => _GlassIconState();
}

class _GlassIconState extends State<GlassIcon> with TickerProviderStateMixin {
  late final intro = AnimationController(vsync: this, duration: Duration(milliseconds: 760 + 90 * widget.order));
  late final swing = CurvedAnimation(parent: intro, curve: Interval(90 * widget.order / (760 + 90 * widget.order), 1, curve: Curves.easeOutBack));
  late final push = AnimationController(vsync: this, duration: const Duration(milliseconds: 260));
  bool begun = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (begun) return;
    begun = true;
    widget.calm || MediaQuery.disableAnimationsOf(context) ? intro.value = 1 : intro.forward();
  }

  @override
  void didUpdateWidget(GlassIcon old) {
    super.didUpdateWidget(old);
    if (old.down != widget.down) push.animateTo(widget.down ? 1 : 0, curve: widget.down ? Curves.easeOut : Z.spring);
  }

  @override
  void dispose() {
    swing.dispose();
    intro.dispose();
    push.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.size;
    return RepaintBoundary(
      child: TweenAnimationBuilder<Offset>(
        tween: Tween(end: widget.drift),
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        builder: (_, drift, _) => AnimatedBuilder(
          animation: Listenable.merge([intro, push]),
          builder: (_, child) {
            final p = push.value, scale = 1 - .08 * p;
            return CustomPaint(
              painter: _Glass(widget.colors, widget.on, swing.value * (1 - .4 * p), scale, drift),
              child: SizedBox(width: g, height: g, child: Transform.scale(scale: scale, child: child)),
            );
          },
          child: Center(child: Ico(widget.icon, size: g * .6, color: Colors.white)),
        ),
      ),
    );
  }
}

class _Glass extends CustomPainter {
  _Glass(this.colors, this.on, this.swing, this.scale, this.drift);
  final (Color, Color) colors;
  final Color on;
  final double swing, scale; // swing: how far the card has come out, 0..1
  final Offset drift;

  static double _smooth(double a, double b, double x) {
    final t = ((x - a) / (b - a)).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  /// how far a point is from the edge of a rounded square around the middle (less than 0: inside)
  static double _edge(double x, double y, double half, double r) {
    final qx = x.abs() - half + r, qy = y.abs() - half + r;
    final ox = max(qx, 0.0), oy = max(qy, 0.0);
    return sqrt(ox * ox + oy * oy) + min(max(qx, qy), 0) - r;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final g = size.width, mid = size.center(Offset.zero);
    final (light, deep) = colors;
    // the card
    final half = g * .41, round = g * .2, a = pi / 6 * swing, ca = cos(a), sa = sin(a);
    final at = Offset(g * .37, -g * .2) * swing + drift * (g * .05);
    final card = RRect.fromRectAndRadius(Rect.fromCircle(center: Offset.zero, radius: half), Radius.circular(round));
    final paint = Paint()..shader = ui.Gradient.linear(Offset(-half * .7, -half), Offset(half * .7, half), [light, deep]);
    canvas
      ..save()
      ..translate(mid.dx + at.dx, mid.dy + at.dy)
      ..rotate(a)
      ..drawRRect(card, paint)
      ..restore();

    // the glass: every point of it looks at the card from a bent place
    canvas
      ..save()
      ..translate(mid.dx, mid.dy)
      ..scale(scale);
    final h = g / 2, r = g * .3, glass = RRect.fromRectAndRadius(Rect.fromCircle(center: Offset.zero, radius: h), Radius.circular(r));
    canvas.drawRRect(glass.shift(Offset(0, g * .05)), Paint()
      ..color = Color.lerp(deep, Z.navy, .5)!.withValues(alpha: .28)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, g * .06));
    final clear = Z.dark ? Color.lerp(on, Color.lerp(deep, Z.navy, .45), .5)! : Color.lerp(on, Color.lerp(deep, Z.navy, .12), .66)!; // where there is no card behind it
    final near = Color.lerp(light, Colors.white, .1)!, far = Color.lerp(deep, light, .45)!;
    const n = 34;
    final xy = Float32List(2 * (n + 1) * (n + 1)), ink = Int32List((n + 1) * (n + 1)), tri = Uint16List(6 * n * n);
    var v = 0;
    for (var j = 0; j <= n; j++) {
      for (var i = 0; i <= n; i++) {
        final x = (i / n * 2 - 1) * h, y = (j / n * 2 - 1) * h, d = -_edge(x, y, h, r);
        // the way out to the nearest edge
        var nx = _edge(x + .5, y, h, r) - _edge(x - .5, y, h, r), ny = _edge(x, y + .5, h, r) - _edge(x, y - .5, h, r);
        final l = max(.001, sqrt(nx * nx + ny * ny));
        nx /= l;
        ny /= l;
        final bend = pow((1 - d / (h * .62)).clamp(0.0, 1.0), 2) * h * .72;
        final sx = x - nx * bend - at.dx, sy = y - ny * bend - at.dy;
        final cx = sx * ca + sy * sa, cy = -sx * sa + sy * ca;
        final on = _smooth(g * .045, -g * .045, _edge(cx, cy, half, round));
        final c = Color.lerp(clear, Color.lerp(near, far, ((cx + cy) / half / 2.6 + .5).clamp(0, 1)), on)!;
        xy[2 * v] = x;
        xy[2 * v + 1] = y;
        ink[v++] = c.toARGB32();
      }
    }
    var t = 0;
    for (var j = 0; j < n; j++) {
      for (var i = 0; i < n; i++) {
        final k = j * (n + 1) + i;
        tri
          ..[t++] = k
          ..[t++] = k + 1
          ..[t++] = k + n + 1
          ..[t++] = k + 1
          ..[t++] = k + n + 2
          ..[t++] = k + n + 1;
      }
    }
    canvas
      ..save()
      ..clipRRect(glass)
      ..drawVertices(ui.Vertices.raw(VertexMode.triangles, xy, colors: ink, indices: tri), BlendMode.dst, Paint())
      // light falls in from above and is caught by the edge
      ..drawRRect(glass, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = g * .13
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, g * .045)
        ..shader = ui.Gradient.linear(Offset(-h * .5, -h), Offset(h * .5, h), const [Color(0x8CFFFFFF), Color(0x0DFFFFFF), Color(0x40FFFFFF)], const [0, .5, 1]))
      ..restore()
      ..drawRRect(glass.deflate(.5), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = ui.Gradient.linear(Offset(-h * .6, -h), Offset(h * .6, h), const [Color(0xE6FFFFFF), Color(0x26FFFFFF), Color(0x80FFFFFF)], const [0, .55, 1]))
      ..restore();
  }

  @override
  bool shouldRepaint(_Glass o) => o.swing != swing || o.scale != scale || o.drift != drift || o.on != on || o.colors != colors;
}
