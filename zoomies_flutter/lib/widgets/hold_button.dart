import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../icons.dart';
import '../theme.dart';
import 'common.dart';

/// Deleting is done by holding, never by a tap: red runs in from the left with a wavy edge for two seconds,
/// and runs back at once when the finger lets go.
const holdTime = Duration(milliseconds: 2000);
const _red = Color(0xFFDC3745), _back = Duration(milliseconds: 200);

enum HoldStep { idle, holding, busy, done }

/// what the three shapes below share: the finger, the filling and what follows
class Hold extends StatefulWidget {
  const Hold({super.key, required this.label, required this.onHold, required this.builder, this.showDone = false, this.tip, this.onTouch});
  final String label;

  /// runs once the two seconds are over
  final FutureOr<void> Function() onHold;
  final Widget Function(BuildContext context, Animation<double> fill, HoldStep step) builder;

  /// say "deleted" for a moment before [onHold]; only for what cannot fail (nothing is asked of the server)
  final bool showDone;

  /// told to someone who only tapped
  final String? tip;

  /// true when a finger comes down, false when it leaves without having deleted
  final ValueChanged<bool>? onTouch;
  @override
  State<Hold> createState() => _HoldState();
}

class _HoldState extends State<Hold> with SingleTickerProviderStateMixin {
  late final fill = AnimationController(vsync: this, duration: holdTime, reverseDuration: _back)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed && step == HoldStep.holding) fire();
    });
  var step = HoldStep.idle;
  final since = Stopwatch();

  @override
  void dispose() {
    fill.dispose();
    super.dispose();
  }

  void start() {
    if (step != HoldStep.idle) return;
    since
      ..reset()
      ..start();
    setState(() => step = HoldStep.holding);
    HapticFeedback.selectionClick();
    fill.animateTo(1, duration: holdTime * (1 - fill.value));
    widget.onTouch?.call(true);
  }

  void stop() {
    if (step != HoldStep.holding) return;
    setState(() => step = HoldStep.idle);
    fill.animateBack(0, duration: _back);
    widget.onTouch?.call(false);
  }

  Future<void> fire() async {
    final go = widget.onHold; // it runs even if this button is gone by then
    HapticFeedback.mediumImpact();
    if (widget.showDone) {
      setState(() => step = HoldStep.done);
      await Future.delayed(const Duration(milliseconds: 450));
      await go();
      await Future.delayed(const Duration(milliseconds: 750));
    } else {
      setState(() => step = HoldStep.busy);
      await go();
    }
    if (!mounted) return;
    setState(() => step = HoldStep.idle);
    fill.animateBack(0, duration: _back);
  }

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: widget.label,
        hint: 'Дараад 2 секунд барина',
        excludeSemantics: true,
        onLongPress: () {
          if (step == HoldStep.idle) fire();
        },
        child: Listener(
          onPointerUp: (_) {
            if (widget.tip != null && step == HoldStep.holding && since.elapsedMilliseconds < 400) toast(widget.tip!);
          },
          child: RawGestureDetector(
            behavior: HitTestBehavior.opaque,
            gestures: {
              // a short wait, so that a finger that is only scrolling past does not hold the button
              LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
                () => LongPressGestureRecognizer(duration: const Duration(milliseconds: 90)),
                (g) => g
                  ..onLongPressDown = ((_) => start())
                  ..onLongPressCancel = stop
                  ..onLongPressUp = stop
                  ..onLongPressMoveUpdate = (d) {
                    final box = context.size;
                    if (box != null && !(Offset.zero & box).inflate(28).contains(d.localPosition)) stop();
                  },
              ),
            },
            child: AnimatedScale(scale: step == HoldStep.holding ? .97 : 1, duration: _back, child: widget.builder(context, fill, step)),
          ),
        ),
      );
}

/// the red that runs in, clipped to a rounded box
class HoldFill extends CustomPainter {
  HoldFill(this.fill, {this.radius = 14, this.wave = 6}) : super(repaint: fill);
  final Animation<double> fill;
  final double radius, wave;
  @override
  void paint(Canvas canvas, Size size) {
    final v = fill.value;
    if (v == 0) return;
    final amp = wave * min(1, min(v, 1 - v) * 8), at = size.width * v, turn = v * 2 * pi * 3;
    final p = Path()..moveTo(0, 0);
    for (var i = 0; i <= 16; i++) {
      final y = size.height * i / 16;
      p.lineTo(at + amp * sin(i / 16 * 2 * pi + turn), y);
    }
    p
      ..lineTo(0, size.height)
      ..close();
    canvas
      ..clipRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)))
      ..drawPath(p, Paint()..color = _red);
  }

  @override
  bool shouldRepaint(HoldFill old) => old.fill != fill || old.radius != radius;
}

/// The wide button (or, [small], a little one that sits in a row). [note] stands under it: what else goes with it.
class HoldButton extends StatelessWidget {
  const HoldButton(this.text, {super.key, required this.onHold, this.doneText, this.note, this.small = false});
  final String text;
  final FutureOr<void> Function() onHold;

  /// shown before [onHold] runs: leave it out when the server may still say no
  final String? doneText;
  final String? note;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final r = small ? 11.0 : 14.0;
    final button = Hold(
      label: text,
      onHold: onHold,
      showDone: doneText != null,
      tip: small ? 'Дараад 2 секунд барина уу.' : null,
      builder: (_, fill, step) => AnimatedBuilder(
        animation: fill,
        builder: (_, child) => Container(
          height: small ? 34 : 56,
          decoration: BoxDecoration(
            color: Z.dark ? const Color(0xFF232B52) : Z.navy,
            borderRadius: BorderRadius.circular(r),
            boxShadow: fill.value == 0 ? null : [BoxShadow(color: _red.withValues(alpha: .4 * fill.value), blurRadius: small ? 10 : 20, offset: const Offset(0, 4))],
          ),
          child: CustomPaint(painter: HoldFill(fill, radius: r, wave: small ? 4 : 6), child: child),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: small ? 12 : 18),
          child: Center(
            widthFactor: small ? 1 : null,
            child: AnimatedSwitcher(
              duration: _back,
              child: KeyedSubtree(
                key: ValueKey(step == HoldStep.busy || step == HoldStep.done ? step : HoldStep.idle),
                child: switch (step) {
                  HoldStep.busy => Spinner(size: small ? 16 : 22),
                  HoldStep.done => Row(mainAxisSize: MainAxisSize.min, children: [
                      Ico('check', size: small ? 14 : 19, color: Colors.white),
                      const SizedBox(width: 7),
                      Flexible(child: _line(doneText!, small ? 12.5 : 15.5)),
                    ]),
                  _ => small
                      ? _line(text, 12.5)
                      : Column(mainAxisSize: MainAxisSize.min, children: [
                          _line(text, 15.5),
                          const SizedBox(height: 1),
                          Text(step == HoldStep.holding ? 'Барьсаар байгаарай…' : 'Дараад 2 секунд барина', maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 11.5, weight: FontWeight.w600, color: const Color(0xCCFFFFFF), height: 1.3)),
                        ]),
                },
              ),
            ),
          ),
        ),
      ),
    );
    if (note == null) return button;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      button,
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 9, 4, 0),
        child: Text(note!, textAlign: TextAlign.center, style: Z.ui(size: 12.5, color: Z.muted, height: 1.4)),
      ),
    ]);
  }

  static Widget _line(String t, double size) => Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: size, weight: FontWeight.w700, color: Colors.white, height: 1.25));
}

/// a round button with only a picture: the ✕ of a row, the bin of a status
class HoldIcon extends StatelessWidget {
  const HoldIcon({super.key, required this.icon, required this.label, required this.tip, required this.onHold, this.size = 34, this.iconSize = 16, this.color, this.back, this.onTouch});
  final String icon, label, tip;
  final FutureOr<void> Function() onHold;
  final double size, iconSize;
  final Color? color, back;
  final ValueChanged<bool>? onTouch;
  @override
  Widget build(BuildContext context) => Hold(
        label: label,
        tip: tip,
        onHold: onHold,
        onTouch: onTouch,
        builder: (_, fill, step) => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(color: back, shape: BoxShape.circle),
          child: CustomPaint(
            painter: HoldFill(fill, radius: size / 2, wave: 3),
            child: Center(child: step == HoldStep.busy ? Spinner(size: iconSize) : Ico(icon, size: iconSize, color: step == HoldStep.idle ? color ?? Z.muted : (back == null && !Z.dark && color == null ? Z.navy : Colors.white))),
          ),
        ),
      );
}

/// a line of a pop-up menu that has to be held
class HoldMenuItem extends PopupMenuEntry<String> {
  const HoldMenuItem(this.value, this.icon, this.text, {super.key});
  final String value, icon, text;
  @override
  double get height => 54;
  @override
  bool represents(String? value) => value == this.value;
  @override
  State<HoldMenuItem> createState() => _HoldMenuItemState();
}

class _HoldMenuItemState extends State<HoldMenuItem> {
  @override
  Widget build(BuildContext context) => Hold(
        label: widget.text,
        onHold: () {
          if (mounted) Navigator.pop(context, widget.value);
        },
        builder: (_, fill, step) {
          final ink = step == HoldStep.idle ? Z.dangerInk : (Z.dark ? Colors.white : Z.navy);
          return SizedBox(
            height: widget.height,
            child: CustomPaint(
              painter: HoldFill(fill, radius: 0),
              child: AnimatedBuilder(
                animation: fill,
                builder: (_, _) {
                  final c = fill.value > .3 ? Colors.white : ink;
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(children: [
                      Ico(widget.icon, size: 19, color: c),
                      const SizedBox(width: 12),
                      Flexible(
                        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(widget.text, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 14, weight: FontWeight.w700, color: c, height: 1.25)),
                          Text('Дараад 2 секунд барина', maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 11, color: c.withValues(alpha: .8), height: 1.3)),
                        ]),
                      ),
                    ]),
                  );
                },
              ),
            ),
          );
        },
      );
}
