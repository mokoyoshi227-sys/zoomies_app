import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../platform/platform.dart';

/// A card that seems hollow: when the phone is tilted (or the mouse moves over it on a computer) what is [DepthLook.behind]
/// slides against the frame as if it stood further back, and what is in [DepthLook.front] a little the other way.
class Depth extends StatefulWidget {
  const Depth({super.key, required this.builder, this.source});
  final Widget Function(BuildContext context, DepthLook look) builder;

  /// where the tilt comes from; only the tests change it
  @visibleForTesting
  final Stream<(double, double, double)> Function()? source;
  @override
  State<Depth> createState() => _DepthState();
}

/// where the eye is, -1…1 from the middle to each side, and how far the effect has faded in (0 until something moves)
class DepthLook {
  DepthLook._(this._at);
  final ValueListenable<(Offset, double)> _at;
  static const _zoom = .1; // the picture is this much larger than the frame, so its edge never shows

  Widget behind(Widget child, {double by = 1}) => ValueListenableBuilder(
        valueListenable: _at,
        builder: (_, v, child) => FractionalTranslation(
          translation: v.$1 * (_zoom * .48 * v.$2 * by),
          child: Transform.scale(scale: 1 + _zoom * v.$2 * by, child: child),
        ),
        child: child,
      );

  Widget front(Widget child, {double by = 5}) => ValueListenableBuilder(
        valueListenable: _at,
        builder: (_, v, child) => Transform.translate(offset: v.$1 * (-by * v.$2), child: child),
        child: child,
      );

  /// the shadow the frame throws on what is behind it
  Widget rim(double radius) => IgnorePointer(child: CustomPaint(painter: _Rim(_at, radius), size: Size.infinite));
}

class _DepthState extends State<Depth> with SingleTickerProviderStateMixin {
  static const _far = 16 * pi / 180; // tilted this much, the picture has gone all the way
  final at = ValueNotifier<(Offset, double)>((Offset.zero, 0));
  late final look = DepthLook._(at);
  late final Ticker ticker = createTicker(step);
  late final AppLifecycleListener life;
  StreamSubscription<(double, double, double)>? sub;
  Offset goal = Offset.zero;
  (double, double)? rest; // how the phone is usually held: follows slowly, so any way of holding it becomes the middle
  Duration last = Duration.zero;
  final clock = Stopwatch()..start();
  int heard = 0;
  bool away = false;

  @override
  void initState() {
    super.initState();
    life = AppLifecycleListener(onStateChange: (s) {
      away = s != AppLifecycleState.resumed;
      listen();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    listen();
  }

  bool get _still => MediaQuery.disableAnimationsOf(context);

  void listen() {
    final want = !away && !_still && TickerMode.valuesOf(context).enabled;
    if (!want) {
      sub?.cancel();
      sub = null;
      rest = null;
      if (_still) go(Offset.zero);
    } else {
      sub ??= (widget.source ?? tilts)().listen(tilt, onError: (_) {});
    }
  }

  void tilt((double, double, double) v) {
    if (!mounted || ModalRoute.of(context)?.isCurrent == false) return; // a sheet lies over it
    final size = sqrt(v.$1 * v.$1 + v.$2 * v.$2 + v.$3 * v.$3);
    if (size < .01 || MediaQuery.orientationOf(context) == Orientation.landscape) return;
    final roll = -asin((v.$1 / size).clamp(-1.0, 1.0)); // right side down is more
    final r = rest;
    final pitch = (v.$2 * v.$2 + v.$3 * v.$3) / (size * size) < .06 ? r?.$2 ?? 0 : atan2(v.$2, v.$3); // top up is more
    final now = clock.elapsedMilliseconds, dt = min(now - heard, 200) / 1000;
    heard = now;
    if (r == null) {
      rest = (roll, pitch);
      return;
    }
    double turn(double a) => atan2(sin(a), cos(a));
    final dr = roll - r.$1, dp = turn(pitch - r.$2), k = 1 - exp(-dt / 2.5);
    rest = (r.$1 + dr * k, turn(r.$2 + dp * k));
    go(Offset((-dr / _far).clamp(-1, 1), (-dp / _far).clamp(-1, 1)));
  }

  void go(Offset to) {
    goal = to;
    if (!ticker.isActive && (goal - at.value.$1).distance > .004) {
      last = Duration.zero;
      ticker.start();
    }
  }

  void step(Duration t) {
    final dt = last == Duration.zero ? 1 / 60 : min((t - last).inMicroseconds / 1e6, .05);
    last = t;
    final (p, on) = at.value;
    final near = p + (goal - p) * (1 - exp(-dt / .11)), up = on + (1 - on) * (1 - exp(-dt / .3));
    if ((goal - near).distance < .002 && up > .995) {
      at.value = (goal, 1);
      ticker.stop();
    } else {
      at.value = (near, up);
    }
  }

  @override
  void dispose() {
    life.dispose();
    sub?.cancel();
    ticker.dispose();
    at.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
        opaque: false,
        onHover: (e) {
          final s = context.size;
          if (s == null || s.isEmpty || _still) return;
          go(Offset((e.localPosition.dx / s.width * 2 - 1).clamp(-1, 1), (e.localPosition.dy / s.height * 2 - 1).clamp(-1, 1)));
        },
        onExit: (_) => go(Offset.zero),
        child: widget.builder(context, look),
      );
}

class _Rim extends CustomPainter {
  _Rim(this.at, this.radius) : super(repaint: at);
  final ValueListenable<(Offset, double)> at;
  final double radius;
  @override
  void paint(Canvas canvas, Size size) {
    final (p, on) = at.value;
    if (on == 0) return;
    final box = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius));
    canvas
      ..save()
      ..clipRRect(box)
      ..drawDRRect(
        box.inflate(60),
        box.shift(p * 9).deflate(1),
        Paint()
          ..color = const Color(0xFF070F36).withValues(alpha: .5 * on)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 11),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_Rim old) => old.radius != radius || old.at != at;
}
