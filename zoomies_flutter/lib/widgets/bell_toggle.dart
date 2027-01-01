import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../icons.dart';
import '../theme.dart';
import 'common.dart';

/// A wide button that turns notifications on and off. When they come on the bell rings: it swings from its top,
/// quieter each time, and sound waves leave it on both sides. [count] is the red number on the bell.
/// Also the button that follows a pet: [small] beside a post, [quiet] when a stronger button stands next to it.
class BellToggle extends StatefulWidget {
  const BellToggle({super.key, required this.on, required this.label, this.count = 0, this.height = 50, this.radius = 22, this.small = false, this.quiet = false, this.onTap});
  final bool on;
  final String label;
  final int count;
  final double height, radius;
  final bool small, quiet;

  /// null: it cannot be pressed now
  final VoidCallback? onTap;
  @override
  State<BellToggle> createState() => _BellToggleState();
}

class _BellToggleState extends State<BellToggle> with SingleTickerProviderStateMixin {
  static const swing = 17 * pi / 180, passes = 5, fade = Duration(milliseconds: 200), red = Color(0xFFE34646);
  late final ring = AnimationController(vsync: this, duration: const Duration(milliseconds: 820));

  @override
  void didUpdateWidget(BellToggle old) {
    super.didUpdateWidget(old);
    if (widget.on && !old.on) ring.forward(from: 0);
  }

  @override
  void dispose() {
    ring.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.on, small = widget.small, ink = on ? Z.pine : widget.quiet ? Z.chatInk : Z.onPine, back = on ? Z.mint : widget.quiet ? Z.blueSoft : Z.pine;
    final text = Text(widget.label, key: ValueKey((widget.label, Z.dark)), maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: small ? 12.5 : 15, weight: small ? FontWeight.w800 : FontWeight.w700, color: ink));
    return Semantics(
      button: true,
      toggled: widget.on,
      enabled: widget.onTap != null,
      label: widget.label,
      excludeSemantics: true,
      onTap: widget.onTap,
      child: Press(
        scale: .97,
        onTap: widget.onTap,
        child: AnimatedOpacity(
          opacity: widget.onTap == null ? .55 : 1,
          duration: fade,
          child: AnimatedContainer(
            duration: fade,
            height: small ? 36 : widget.height,
            padding: EdgeInsets.symmetric(horizontal: small ? 10 : 18),
            decoration: BoxDecoration(color: back, borderRadius: BorderRadius.circular(small ? 18 : widget.radius), border: Border.all(color: on ? Z.line : back, width: 1.5)),
            child: Row(mainAxisSize: small ? MainAxisSize.min : MainAxisSize.max, mainAxisAlignment: MainAxisAlignment.center, children: [
              _bell(ink, small ? 17 : 24),
              SizedBox(width: small ? 6 : widget.quiet ? 8 : 12),
              if (small) AnimatedSize(duration: fade, curve: Z.ease, alignment: Alignment.centerLeft, child: text) else Flexible(child: AnimatedSwitcher(duration: fade, child: text)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _bell(Color ink, double size) => SizedBox(
        width: size,
        height: size,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(child: CustomPaint(painter: _Waves(ring, ink))),
          AnimatedBuilder(
            animation: ring,
            builder: (_, child) => Transform.rotate(angle: sin(ring.value * pi * passes) * swing * (1 - ring.value), alignment: const Alignment(0, -.68), child: child),
            child: Ico('bell', size: size, color: ink),
          ),
          if (widget.count > 0)
            Positioned(
              right: -7,
              top: -6,
              child: Container(
                constraints: const BoxConstraints(minWidth: 17),
                height: 17,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(color: red, borderRadius: BorderRadius.circular(9)),
                alignment: Alignment.center,
                child: Text(widget.count > 9 ? '9+' : '${widget.count}', textScaler: TextScaler.noScaling, style: Z.ui(size: 10, weight: FontWeight.w800, color: Colors.white, height: 1)),
              ),
            ),
        ]),
      );
}

/// two arcs on each side of the bell, spreading out and fading while it rings
class _Waves extends CustomPainter {
  _Waves(this.ring, this.ink) : super(repaint: ring);
  final Animation<double> ring;
  final Color ink;
  @override
  void paint(Canvas canvas, Size size) {
    if (ring.value == 0 || ring.value == 1) return;
    for (final late in const [0.0, .22]) {
      final t = ((ring.value - late) / (1 - late)).clamp(0.0, 1.0);
      if (t == 0) continue;
      final pen = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 1.8
        ..color = ink.withValues(alpha: sin(t * pi) * .7);
      final box = Rect.fromCircle(center: size.center(const Offset(0, -1)), radius: size.width / 2 * (1 + (size.width < 20 ? .36 : .75) * Curves.easeOut.transform(t)));
      canvas
        ..drawArc(box, -.5, 1, false, pen)
        ..drawArc(box, pi - .5, 1, false, pen);
    }
  }

  @override
  bool shouldRepaint(_Waves old) => old.ink != ink;
}
