import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../icons.dart';
import '../theme.dart';

/// Stars to give: the one under the finger or the mouse rises and grows, and a word for it peeks out above.
/// A finger may also slide along them; letting go chooses. Pressing the chosen one again takes the rating back (null).
class PeekRating extends StatefulWidget {
  const PeekRating({
    super.key,
    required this.value,
    required this.onChanged,
    required this.labels,
    required this.activeColor,
    required this.idleColor,
    this.enabled = true,
    this.size = 32,
    this.lift = 7,
    this.magnify = 1.15,
    this.popScale = 1.3,
    this.rise = const Duration(milliseconds: 320),
  });

  /// 0: nothing chosen yet
  final int value;
  final ValueChanged<int?> onChanged;

  /// a word for each star, so this is also how many there are
  final List<String> labels;
  final Color activeColor, idleColor;
  final bool enabled;
  final double size, lift, magnify, popScale;
  final Duration rise;
  @override
  State<PeekRating> createState() => _PeekRatingState();
}

class _PeekRatingState extends State<PeekRating> with SingleTickerProviderStateMixin {
  static const cell = 52.0, tipH = 28.0;
  late final pop = AnimationController(vsync: this, duration: widget.rise);
  late final popSize = TweenSequence([
    TweenSequenceItem(tween: Tween(begin: 1.0, end: widget.popScale).chain(CurveTween(curve: Curves.easeOut)), weight: 40),
    TweenSequenceItem(tween: Tween(begin: widget.popScale, end: 1.0).chain(CurveTween(curve: Curves.easeInOut)), weight: 60),
  ]).animate(pop);
  int peek = 0, tip = 1, popped = 0; // tip: the last one peeked at, so its word can sink back down
  Timer? rest;

  double get width => cell * widget.labels.length;

  @override
  void dispose() {
    rest?.cancel();
    pop.dispose();
    super.dispose();
  }

  void look(int i) {
    rest?.cancel();
    if (i == peek || (i > 0 && !widget.enabled)) return;
    setState(() {
      peek = i;
      if (i > 0) tip = i;
    });
  }

  void lookAt(Offset p) => look(p.dy < -60 || p.dy > cell + tipH + 60 ? 0 : (p.dx / cell).floor().clamp(0, widget.labels.length - 1) + 1);

  void choose(int i, {bool clear = true}) {
    if (!widget.enabled || i == 0) return;
    final again = i == widget.value;
    if (again && !clear) return;
    if (!again) {
      popped = i;
      pop.forward(from: 0);
    }
    widget.onChanged(again ? null : i);
  }

  /// a finger leaves nothing behind it, so the word goes away by itself
  void letGo() => rest = Timer(const Duration(milliseconds: 900), () => look(0));

  @override
  Widget build(BuildContext context) {
    final lit = peek > 0 ? peek : widget.value;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onHover: (e) {
        if (e.kind == PointerDeviceKind.mouse) lookAt(e.localPosition);
      },
      onExit: (_) => look(0),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTapDown: (d) => lookAt(d.localPosition),
        onTapCancel: () => look(0),
        onTapUp: (d) {
          lookAt(d.localPosition);
          choose(peek);
          if (d.kind != PointerDeviceKind.mouse) letGo();
        },
        onHorizontalDragStart: (d) => lookAt(d.localPosition),
        onHorizontalDragUpdate: (d) => lookAt(d.localPosition),
        onHorizontalDragCancel: () => look(0),
        onHorizontalDragEnd: (_) {
          choose(peek, clear: false);
          letGo();
        },
        child: SizedBox(
          width: width,
          height: tipH + cell,
          child: Stack(clipBehavior: Clip.none, children: [
            _word(),
            for (var i = 1; i <= widget.labels.length; i++)
              Positioned(
                left: (i - 1) * cell,
                top: tipH,
                width: cell,
                height: cell,
                child: Semantics(button: true, selected: i == widget.value, label: '$i од', onTap: () => choose(i), child: _star(i, i <= lit)),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _star(int i, bool on) {
    final up = i == peek;
    return AnimatedContainer(
      duration: widget.rise,
      curve: Z.spring,
      transformAlignment: Alignment.center,
      transform: Matrix4.translationValues(0, up ? -widget.lift : 0, 0)..scaleByDouble(up ? widget.magnify : 1, up ? widget.magnify : 1, 1, 1),
      alignment: Alignment.center,
      child: AnimatedBuilder(
        animation: pop,
        builder: (_, child) => Transform.scale(scale: i == popped ? popSize.value : 1, child: child),
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: on ? widget.activeColor : widget.idleColor),
          duration: const Duration(milliseconds: 160),
          builder: (_, c, _) => Ico('starR', size: widget.size, color: c),
        ),
      ),
    );
  }

  /// the word over the star; it stays within the row, so the longest one is never cut at the edge
  Widget _word() {
    final text = widget.labels[tip - 1], style = Z.ui(size: 12.5, weight: FontWeight.w700, color: Z.dark ? const Color(0xFF202023) : const Color(0xFFF5F5F5));
    final ink = TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr, textScaler: TextScaler.noScaling)..layout();
    final w = ink.width.ceilToDouble() + 22;
    ink.dispose();
    return AnimatedPositioned(
      duration: widget.rise,
      curve: Z.ease,
      left: ((tip - .5) * cell - w / 2).clamp(0.0, width - w),
      top: peek > 0 ? -4 : 20,
      width: w,
      height: tipH,
      child: ExcludeSemantics(
        child: AnimatedOpacity(
          opacity: peek > 0 ? 1 : 0,
          duration: const Duration(milliseconds: 180),
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(color: Z.dark ? const Color(0xFFF5F5F5) : const Color(0xFF202023), borderRadius: BorderRadius.circular(10)),
            child: Text(text, maxLines: 1, softWrap: false, textScaler: TextScaler.noScaling, style: style),
          ),
        ),
      ),
    );
  }
}
