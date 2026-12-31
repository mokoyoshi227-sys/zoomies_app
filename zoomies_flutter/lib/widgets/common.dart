import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPicker, FixedExtentScrollController;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../art.dart';
import '../config.dart';
import '../icons.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../util.dart';

final navKey = GlobalKey<NavigatorState>();

/* ---------- toast ---------- */
OverlayEntry? _toastEntry;
void toast(String msg) {
  final ov = navKey.currentState?.overlay;
  if (ov == null) return;
  _toastEntry?.remove();
  final key = GlobalKey<_ToastState>();
  final e = OverlayEntry(builder: (_) => _Toast(key: key, msg: msg));
  _toastEntry = e;
  ov.insert(e);
  Future.delayed(const Duration(milliseconds: 3200), () async {
    await key.currentState?.hide();
    if (_toastEntry == e) {
      e.remove();
      _toastEntry = null;
    }
  });
}

class _Toast extends StatefulWidget {
  const _Toast({super.key, required this.msg});
  final String msg;
  @override
  State<_Toast> createState() => _ToastState();
}

class _ToastState extends State<_Toast> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(milliseconds: 450))..forward();
  Future<void> hide() async {
    if (mounted) await c.reverse();
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top + 18;
    return Positioned(
      left: 16, right: 16, top: top,
      child: IgnorePointer(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: AnimatedBuilder(
              animation: c,
              builder: (_, child) {
                final v = Z.spring.transform(c.value.clamp(0, 1));
                return Opacity(opacity: c.value, child: Transform.translate(offset: Offset(0, -20 * (1 - v)), child: Transform.scale(scale: .96 + .04 * v, child: child)));
              },
              child: Material(
                color: Z.ink,
                borderRadius: BorderRadius.circular(18),
                elevation: 10,
                shadowColor: Colors.black38,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                  child: Row(children: [
                    const Ico('star', size: 22),
                    const SizedBox(width: 10),
                    Expanded(child: Text(widget.msg, style: Z.ui(size: 13.5, weight: FontWeight.w600, color: Z.onPine, height: 1.35))),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/* ---------- sheets: one open at a time; opening another replaces it ---------- */
ModalBottomSheetRoute? _sheetRoute;
String? sheetMode;

Future<void> openSheet(String mode, Widget Function(BuildContext) builder, {bool full = false, bool drag = true}) async {
  final nav = navKey.currentState;
  if (nav == null) return;
  if (_sheetRoute != null && _sheetRoute!.isActive) {
    nav.removeRoute(_sheetRoute!);
  }
  sheetMode = mode;
  st.changed();
  final ctx = nav.context;
  final h = MediaQuery.of(ctx).size.height;
  final route = ModalBottomSheetRoute(
    builder: (c) => full ? builder(c) : _SheetFrame(child: builder(c)),
    isScrollControlled: true,
    useSafeArea: full,
    backgroundColor: Z.mint,
    enableDrag: !full && drag,
    showDragHandle: false,
    constraints: BoxConstraints(maxWidth: 640, maxHeight: full ? h : h * .88),
    shape: full ? const RoundedRectangleBorder() : const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
    clipBehavior: Clip.antiAlias,
    modalBarrierColor: const Color(0x8C070F36),
    sheetAnimationStyle: const AnimationStyle(duration: Duration(milliseconds: 500), curve: Cubic(.32, .72, 0, 1), reverseDuration: Duration(milliseconds: 300)),
  );
  _sheetRoute = route;
  await nav.push(route);
  if (_sheetRoute == route) {
    _sheetRoute = null;
    sheetMode = null;
    st.changed();
  }
}

void closeSheet() {
  final r = _sheetRoute;
  if (r != null && r.isActive) {
    navKey.currentState?.removeRoute(r);
    _sheetRoute = null;
    sheetMode = null;
    st.changed();
  }
}

bool get sheetOpen => _sheetRoute != null && _sheetRoute!.isActive;

class _SheetFrame extends StatelessWidget {
  const _SheetFrame({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 44, height: 5, margin: const EdgeInsets.only(top: 10, bottom: 4), decoration: BoxDecoration(color: Z.pine.withValues(alpha: .2), borderRadius: BorderRadius.circular(3))),
        Flexible(child: child),
      ]),
    );
  }
}

/// The scrolling body of a sheet: a header, then the content with a gentle rise-in.
class SheetBody extends StatelessWidget {
  const SheetBody({super.key, required this.title, required this.children, this.onBack});
  final String title;
  final List<Widget> children;
  final VoidCallback? onBack;
  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 6, 20, 22 + MediaQuery.of(context).padding.bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SheetHead(title, onBack: onBack),
        for (var i = 0; i < children.length; i++) Rise(delay: min(i, 5) * 50, child: children[i]),
      ]),
    );
  }
}

class SheetHead extends StatelessWidget {
  const SheetHead(this.title, {super.key, this.onBack});
  final String title;
  final VoidCallback? onBack;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 14),
        child: Row(children: [
          if (onBack != null) ...[CircleBtn(icon: 'back', onTap: onBack!), const SizedBox(width: 10)],
          Expanded(child: Text(title, style: Z.h(size: 22), maxLines: 2, overflow: TextOverflow.ellipsis)),
          CircleBtn(icon: 'close', label: 'Хаах', onTap: closeSheet),
        ]),
      );
}

/// fades and lifts its child in once, after [delay] ms
class Rise extends StatefulWidget {
  const Rise({super.key, required this.child, this.delay = 0, this.dy = 14, this.ms = 500});
  final Widget child;
  final int delay, ms;
  final double dy;
  @override
  State<Rise> createState() => _RiseState();
}

class _RiseState extends State<Rise> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: Duration(milliseconds: widget.ms));
  @override
  void initState() {
    super.initState();
    Future.delayed(Duration(milliseconds: widget.delay), () {
      if (mounted) c.forward();
    });
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: c,
        child: widget.child,
        builder: (_, child) {
          final v = Z.ease.transform(c.value);
          return Opacity(opacity: v, child: Transform.translate(offset: Offset(0, widget.dy * (1 - v)), child: child));
        },
      );
}

/* ---------- buttons ---------- */
class Press extends StatefulWidget {
  const Press({super.key, required this.child, this.onTap, this.scale = .94});
  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool down = false;
  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: widget.onTap == null ? null : (_) => setState(() => down = true),
        onTapCancel: () => setState(() => down = false),
        onTapUp: (_) => setState(() => down = false),
        onTap: widget.onTap,
        child: AnimatedScale(scale: down ? widget.scale : 1, duration: const Duration(milliseconds: 300), curve: Z.spring, child: widget.child),
      );
}

class CircleBtn extends StatelessWidget {
  const CircleBtn({super.key, required this.icon, required this.onTap, this.size = 46, this.label, this.badge = 0, this.child, this.ring = false});
  final String icon;
  final VoidCallback onTap;
  final double size;
  final String? label;
  final int badge;
  final Widget? child;
  final bool ring;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: Press(
          onTap: onTap,
          scale: .9,
          child: Stack(clipBehavior: Clip.none, children: [
            Container(
              width: size, height: size,
              decoration: BoxDecoration(color: Z.card, shape: BoxShape.circle, border: Border.all(color: Z.line)),
              clipBehavior: Clip.antiAlias,
              alignment: Alignment.center,
              child: child ?? Ico(icon, size: 20, color: Z.pine),
            ),
            if (badge > 0) Positioned(right: -3, top: -3, child: CountDot(badge)),
          ]),
        ),
      );
}

/// the small round count on a button or a picture: how many are unread
class CountDot extends StatelessWidget {
  const CountDot(this.n, {super.key});
  final int n;
  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minWidth: 19),
        height: 19,
        padding: const EdgeInsets.symmetric(horizontal: 5),
        decoration: BoxDecoration(color: Z.orange, borderRadius: BorderRadius.circular(10), border: Border.all(color: Z.card, width: 2)),
        alignment: Alignment.center,
        child: Text(n > 9 ? '9+' : '$n', style: Z.ui(size: 10, weight: FontWeight.w800, color: Z.navy, height: 1)),
      );
}

enum BtnKind { plain, ghost, danger, book, reorder }

class ZButton extends StatelessWidget {
  const ZButton(this.text, {super.key, this.onTap, this.kind = BtnKind.plain, this.icon, this.busy = false, this.height});
  final String text;
  final VoidCallback? onTap;
  final BtnKind kind;
  final String? icon;
  final bool busy;
  final double? height;
  @override
  Widget build(BuildContext context) {
    final (bg, fg, border) = switch (kind) {
      BtnKind.plain => (Z.lime, Z.navy, null),
      BtnKind.ghost => (Z.card, Z.pine, Z.line),
      BtnKind.danger => (Colors.transparent, Z.danger, const Color(0xFFF3C6BA)),
      BtnKind.book => (Z.lime, Z.navy, null),
      BtnKind.reorder => (Z.orange, Z.navy, null),
    };
    final off = onTap == null && !busy;
    return Press(
      onTap: busy ? null : onTap,
      scale: .96,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: off ? .55 : 1,
        child: Container(
          height: height ?? (kind == BtnKind.plain || kind == BtnKind.book ? 56 : 52),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            color: off && kind == BtnKind.plain ? Z.pine.withValues(alpha: .2) : bg,
            borderRadius: BorderRadius.circular(30),
            border: border == null ? null : Border.all(color: border, width: 1.5),
          ),
          alignment: Alignment.center,
          child: busy
              ? Spinner(color: fg)
              : Row(mainAxisSize: MainAxisSize.min, children: [
                  if (icon != null) ...[Ico(icon!, size: 20, color: fg), const SizedBox(width: 8)],
                  Flexible(child: Text(text, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: Z.ui(size: 15.5, weight: FontWeight.w700, color: fg))),
                ]),
        ),
      ),
    );
  }
}

class Spinner extends StatelessWidget {
  const Spinner({super.key, this.color = Colors.white, this.size = 22});
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size, child: CircularProgressIndicator(strokeWidth: 3, color: color, backgroundColor: color.withValues(alpha: .3)));
}

/// The orange swipe-to-confirm button: drag the paw ball to the right. A plain tap only wiggles it.
class SwipeButton extends StatefulWidget {
  const SwipeButton(this.text, {super.key, required this.onConfirm, this.enabled = true, this.busy = false, this.busyText = 'Шалгаж байна…'});
  final String text, busyText;
  final VoidCallback onConfirm;
  final bool enabled, busy;
  @override
  State<SwipeButton> createState() => _SwipeButtonState();
}

class _SwipeButtonState extends State<SwipeButton> with TickerProviderStateMixin {
  double x = 0, maxX = 1;
  bool dragging = false;
  late final back = AnimationController(vsync: this, duration: const Duration(milliseconds: 550));
  late final wig = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
  late final hint = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();
  Animation<double>? _anim;

  @override
  void initState() {
    super.initState();
    back.addListener(() => setState(() => x = _anim?.value ?? x));
  }

  @override
  void dispose() {
    back.dispose();
    wig.dispose();
    hint.dispose();
    super.dispose();
  }

  void _animTo(double to) {
    _anim = Tween(begin: x, end: to).animate(CurvedAnimation(parent: back, curve: Z.spring));
    back.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.enabled && !widget.busy;
    return LayoutBuilder(builder: (context, cons) {
      maxX = max(1, cons.maxWidth - 44 - 14);
      final p = (x / maxX).clamp(0.0, 1.0);
      return GestureDetector(
        onTap: on
            ? () {
                wig.forward(from: 0);
                toast('Сумтай бөмбөлгийг баруун тийш чирнэ үү');
              }
            : null,
        onHorizontalDragStart: on ? (_) => setState(() => dragging = true) : null,
        onHorizontalDragUpdate: on ? (d) => setState(() => x = (x + d.delta.dx).clamp(0, maxX)) : null,
        onHorizontalDragEnd: on
            ? (_) {
                setState(() => dragging = false);
                if (x >= maxX * .8) {
                  _animTo(maxX);
                  HapticFeedback.lightImpact();
                  Future.delayed(const Duration(milliseconds: 220), widget.onConfirm);
                  Future.delayed(const Duration(milliseconds: 800), () {
                    if (mounted) _animTo(0);
                  });
                } else {
                  _animTo(0);
                }
              }
            : null,
        child: Container(
          height: 58,
          decoration: BoxDecoration(
            color: on ? Z.lime : (Z.dark ? const Color(0x33FFFFFF) : Z.pine.withValues(alpha: .2)),
            borderRadius: BorderRadius.circular(30),
            boxShadow: on ? [BoxShadow(color: Z.orange.withValues(alpha: .35), blurRadius: 24, offset: const Offset(0, 10))] : null,
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(children: [
            if (on) Positioned(left: 0, top: 0, bottom: 0, width: x + 58, child: Container(decoration: BoxDecoration(color: Z.orange, borderRadius: BorderRadius.circular(30)))),
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.only(left: 62, right: 46),
                child: Center(
                  child: widget.busy
                      ? Row(mainAxisSize: MainAxisSize.min, children: [Text(widget.busyText, style: Z.ui(size: 16, weight: FontWeight.w700, color: Z.navy)), const SizedBox(width: 10), Spinner(color: Z.navy)])
                      : Text(widget.text, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 16, weight: FontWeight.w700, color: Z.navy.withValues(alpha: (1 - p * 1.4).clamp(0, 1)))),
                ),
              ),
            ),
            if (on)
              Positioned(
                right: 20, top: 0, bottom: 0,
                child: AnimatedBuilder(
                  animation: hint,
                  builder: (_, _) => Opacity(
                    opacity: (max(0.0, .55 - p) * (.6 + .4 * sin(hint.value * 2 * pi))).clamp(0, 1),
                    child: Center(child: Text('›››', style: Z.ui(size: 20, weight: FontWeight.w700, color: Z.navy))),
                  ),
                ),
              ),
            if (!widget.busy)
              Positioned(
                left: 7 + x, top: 7,
                child: AnimatedBuilder(
                  animation: Listenable.merge([wig, hint]),
                  builder: (_, child) {
                    final w = wig.isAnimating ? sin(wig.value * pi * 4) * 8 * (1 - wig.value) : 0.0;
                    final nudge = on && !dragging && x == 0 ? max(0.0, sin(hint.value * 2 * pi)) * 4 : 0.0;
                    return Transform.translate(offset: Offset(w + nudge, 0), child: child);
                  },
                  child: Container(
                    width: 44, height: 44,
                    decoration: BoxDecoration(color: Z.navy, shape: BoxShape.circle),
                    alignment: Alignment.center,
                    child: Ico('arrow', size: 22, color: on ? Z.lime : Z.pine.withValues(alpha: .45)),
                  ),
                ),
              ),
          ]),
        ),
      );
    });
  }
}

class TextLink extends StatelessWidget {
  TextLink(this.text, {super.key, this.bold = '', required this.onTap, Color? color}) : color = color ?? Z.pine;
  final String text, bold;
  final VoidCallback onTap;
  final Color color;
  @override
  Widget build(BuildContext context) => Press(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          child: Text.rich(
            TextSpan(children: [
              TextSpan(text: text),
              if (bold.isNotEmpty) TextSpan(text: bold, style: TextStyle(fontWeight: FontWeight.w800, decoration: TextDecoration.underline, decorationColor: Z.orange, decorationThickness: 2)),
            ]),
            textAlign: TextAlign.center,
            style: Z.ui(size: 14, weight: FontWeight.w600, color: color),
          ),
        ),
      );
}

/* ---------- form fields ---------- */
class FieldBox extends StatefulWidget {
  const FieldBox({super.key, required this.label, required this.child, this.error = '', this.bad = false});
  final String label, error;
  final Widget child;
  final bool bad;
  @override
  State<FieldBox> createState() => _FieldBoxState();
}

class _FieldBoxState extends State<FieldBox> with SingleTickerProviderStateMixin {
  late final shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 400));
  @override
  void didUpdateWidget(FieldBox old) {
    super.didUpdateWidget(old);
    if (widget.bad && (!old.bad || widget.key != old.key)) shake.forward(from: 0);
  }

  @override
  void dispose() {
    shake.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dense = DenseFields.of(context);
    return AnimatedBuilder(
        animation: shake,
        builder: (_, child) => Transform.translate(offset: Offset(sin(shake.value * pi * 5) * 6 * (1 - shake.value), 0), child: child),
        child: Padding(
          padding: EdgeInsets.only(bottom: dense ? 8 : 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (widget.label.isNotEmpty) Padding(padding: EdgeInsets.only(bottom: dense ? 4 : 6, left: 2), child: Text(widget.label, style: Z.ui(size: 12, weight: FontWeight.w700, color: Z.muted))),
            widget.child,
            AnimatedSize(
              duration: const Duration(milliseconds: 300),
              curve: Z.ease,
              child: widget.bad && widget.error.isNotEmpty
                  ? Padding(padding: const EdgeInsets.only(top: 6, left: 2), child: Text(widget.error, style: Z.ui(size: 12, weight: FontWeight.w600, color: Z.dangerInk)))
                  : const SizedBox(width: double.infinity),
            ),
          ]),
        ),
      );
  }
}

/// Makes the fields below it a little shorter, for screens that have to fit in a small phone.
class DenseFields extends InheritedWidget {
  const DenseFields({super.key, required this.dense, required super.child});
  final bool dense;
  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<DenseFields>()?.dense ?? false;
  @override
  bool updateShouldNotify(DenseFields old) => old.dense != dense;
}

InputDecoration zInput({String hint = '', bool bad = false, Color? fill, Widget? suffix, bool dense = false}) => InputDecoration(
      hintText: hint,
      hintStyle: Z.ui(size: 15, weight: FontWeight.w500, color: Z.pine.withValues(alpha: .45)),
      filled: true,
      fillColor: bad ? (Z.dark ? const Color(0x33C7361B) : const Color(0xFFFFF5F2)) : (fill ?? Z.card),
      isDense: true,
      counterText: '',
      suffixIcon: suffix,
      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: dense ? 12 : 15),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: bad ? Z.danger : Colors.transparent, width: 2)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: bad ? Z.danger : Z.pine, width: 2)),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
    );

class ZField extends StatelessWidget {
  ZField({super.key, required this.label, required this.controller, this.hint = '', this.error = '', this.bad = false, this.maxLength, this.keyboard, this.lines = 1, this.obscure = false, this.suffix, this.onChanged, this.formatters, Color? fill, this.autofill, this.caps = TextCapitalization.none, this.action, this.onSubmit}) : fill = fill ?? Z.card;
  final String label, hint, error;
  final TextEditingController controller;
  final bool bad, obscure;
  final int? maxLength;
  final int lines;
  final TextInputType? keyboard;
  final Widget? suffix;
  final ValueChanged<String>? onChanged;
  final List<TextInputFormatter>? formatters;
  final Color fill;
  final Iterable<String>? autofill;
  final TextCapitalization caps;
  final TextInputAction? action;
  final ValueChanged<String>? onSubmit;
  @override
  Widget build(BuildContext context) => FieldBox(
        label: label,
        error: error,
        bad: bad,
        child: TextField(
          controller: controller,
          maxLength: maxLength,
          keyboardType: lines > 1 ? TextInputType.multiline : keyboard,
          minLines: lines,
          maxLines: lines,
          obscureText: obscure,
          onChanged: onChanged,
          inputFormatters: formatters,
          autofillHints: autofill,
          textCapitalization: caps,
          textInputAction: action,
          onSubmitted: onSubmit,
          style: Z.ui(size: 15, weight: FontWeight.w500),
          decoration: zInput(hint: hint, bad: bad, fill: fill, suffix: suffix, dense: DenseFields.of(context)),
        ),
      );
}

/// keeps a phone box as "9911 2233"
class PhoneFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue o, TextEditingValue n) {
    final t = fmtPhone(n.text);
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}

/* ---------- pickers ---------- */
/// A segmented switch whose dark pill slides to the chosen side.
class Seg extends StatelessWidget {
  Seg({super.key, required this.items, required this.value, required this.onChanged, Color? bg}) : bg = bg ?? Z.card;
  final List<(String, String)> items;
  final String value;
  final ValueChanged<String> onChanged;
  final Color bg;
  @override
  Widget build(BuildContext context) {
    final i = max(0, items.indexWhere((e) => e.$1 == value));
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(24), border: bg == Z.card ? Border.all(color: Z.line) : null),
      child: LayoutBuilder(builder: (context, c) {
        final w = (c.maxWidth - 4.0 * (items.length - 1)) / items.length;
        return SizedBox(
          height: 40,
          child: Stack(children: [
            // the chosen side: a dark pill
            AnimatedPositioned(
              duration: const Duration(milliseconds: 550),
              curve: Z.spring,
              left: i * (w + 4), top: 0, bottom: 0, width: w,
              child: Container(decoration: BoxDecoration(color: Z.pine, borderRadius: BorderRadius.circular(20))),
            ),
            Row(children: [
              for (var k = 0; k < items.length; k++) ...[
                if (k > 0) const SizedBox(width: 4),
                SizedBox(
                  width: w,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onChanged(items[k].$1),
                    child: Center(
                      child: AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 350),
                        style: Z.ui(size: 14, weight: FontWeight.w700, color: k == i ? Z.onPine : Z.muted),
                        child: Text(items[k].$2, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ),
                ),
              ],
            ]),
          ]),
        );
      }),
    );
  }
}

/// A round chip (filters); dark when chosen.
class ZChip extends StatelessWidget {
  const ZChip({super.key, required this.label, required this.on, required this.onTap, this.leading, this.dim = false, this.bg});
  final String label;
  final bool on, dim;
  final VoidCallback onTap;
  final Widget? leading;
  final Color? bg;
  @override
  Widget build(BuildContext context) => Press(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          height: 38,
          padding: EdgeInsets.only(left: leading == null ? 14 : 6, right: 14),
          decoration: BoxDecoration(color: on ? Z.pine : (bg ?? Z.card), borderRadius: BorderRadius.circular(19), border: Border.all(color: on ? Z.pine : Z.line)),
          child: Opacity(
            opacity: dim && !on ? .6 : 1,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (leading != null) ...[SizedBox(width: 26, height: 26, child: leading), const SizedBox(width: 6)],
              Text(label, style: Z.ui(size: 13, weight: FontWeight.w700, color: on ? Z.onPine : Z.pine)),
            ]),
          ),
        ),
      );
}

/// a white row with an icon, two lines of text and a switch (stars, push, lost mode…)
class SwitchRow extends StatelessWidget {
  const SwitchRow({super.key, required this.icon, required this.title, required this.sub, required this.value, this.onChanged, this.iconBg, this.iconColor});
  final Widget icon;
  final String title, sub;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Color? iconBg, iconColor;
  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: value ? const Color(0x33899DFE) : Z.card,
          borderRadius: BorderRadius.circular(20),
          boxShadow: value ? [BoxShadow(color: Z.orange.withValues(alpha: .35), spreadRadius: 1.5)] : null,
        ),
        child: Opacity(
          opacity: onChanged == null ? .65 : 1,
          child: Row(children: [
            Container(width: 40, height: 40, decoration: BoxDecoration(color: iconBg ?? const Color(0x33899DFE), borderRadius: BorderRadius.circular(13)), alignment: Alignment.center, child: IconTheme(data: IconThemeData(color: iconColor), child: icon)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: Z.ui(size: 14, weight: FontWeight.w700, color: Z.pine)),
                const SizedBox(height: 2),
                AnimatedSwitcher(duration: const Duration(milliseconds: 340), child: Text(sub, key: ValueKey(sub), style: Z.ui(size: 12, weight: FontWeight.w500, color: Z.muted, height: 1.35))),
              ]),
            ),
            const SizedBox(width: 8),
            ZSwitch(value: value, onChanged: onChanged),
          ]),
        ),
      );
}

class ZSwitch extends StatelessWidget {
  const ZSwitch({super.key, required this.value, this.onChanged});
  final bool value;
  final ValueChanged<bool>? onChanged;
  @override
  Widget build(BuildContext context) => Semantics(
        toggled: value,
        child: GestureDetector(
          onTap: onChanged == null ? null : () => onChanged!(!value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            width: 52, height: 30,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(color: value ? Z.orange : Z.pine.withValues(alpha: .2), borderRadius: BorderRadius.circular(15)),
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 400),
              curve: Z.spring,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(width: 24, height: 24, decoration: BoxDecoration(color: Z.card, shape: BoxShape.circle, boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .18), blurRadius: 4, offset: const Offset(0, 2))])),
            ),
          ),
        ),
      );
}

class Lbl extends StatelessWidget {
  const Lbl(this.text, {super.key, this.top = 18});
  final String text;
  final double top;
  @override
  Widget build(BuildContext context) => Padding(padding: EdgeInsets.only(top: top, bottom: 10), child: Text(text.toUpperCase(), style: Z.lbl()));
}

/// a wrap of option buttons (pet types, sex, booking choices…)
class Opt extends StatelessWidget {
  const Opt({super.key, required this.label, required this.on, required this.onTap, this.leading, this.sub});
  final String label;
  final String? sub;
  final bool on;
  final VoidCallback onTap;
  final Widget? leading;
  @override
  Widget build(BuildContext context) => Press(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: EdgeInsets.fromLTRB(leading == null ? 14 : 8, 8, 14, 8),
          decoration: BoxDecoration(
            color: on ? Z.pine : Z.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: on ? Z.pine : Z.line, width: 1.5),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (leading != null) ...[leading!, const SizedBox(width: 8)],
            Flexible(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: Z.ui(size: 13.5, weight: FontWeight.w700, color: on ? Z.onPine : Z.pine)),
                if (sub != null) Text(sub!, style: Z.ui(size: 11.5, weight: FontWeight.w500, color: on ? Z.onPine.withValues(alpha: .7) : Z.muted)),
              ]),
            ),
          ]),
        ),
      );
}

/// Он / Сар / Өдөр wheels that open under a field; never later than today unless [ahead] allows it.
class DateField extends StatefulWidget {
  const DateField({super.key, required this.label, required this.value, required this.onChanged, this.back = 30, this.ahead = 0, this.empty = '', this.suggest = '', this.bad = false, this.error = 'Өнөөдөр эсвэл өмнөх өдөр сонгоно уу.', this.clearable = false, this.todayBtn = true, this.open, this.onOpen});
  final String label, value, empty, suggest, error;
  final ValueChanged<String> onChanged;
  final int back, ahead;
  final bool bad, clearable, todayBtn;
  final bool? open;
  final ValueChanged<bool>? onOpen;
  @override
  State<DateField> createState() => _DateFieldState();
}

class _DateFieldState extends State<DateField> {
  bool _open = false;
  bool get open => widget.open ?? _open;
  void setOpen(bool v) {
    if (widget.onOpen != null) {
      widget.onOpen!(v);
    } else {
      setState(() => _open = v);
    }
    if (v && widget.value.isEmpty) {
      final p = parts(widget.suggest.isNotEmpty ? widget.suggest : todayStr());
      widget.onChanged(_clampDate(p[0], p[1], p[2]));
    }
  }

  String _clampDate(int y, int m, int d) {
    final t = parts(todayStr());
    final y0 = t[0] - widget.back, yn = t[0] + widget.ahead;
    y = y.clamp(y0, yn);
    if (widget.ahead == 0 && y == t[0] && m > t[1]) m = t[1];
    var maxD = daysIn(y, m);
    if (widget.ahead == 0 && y == t[0] && m == t[1]) maxD = t[2];
    d = d.clamp(1, maxD);
    return '$y-${pad2(m)}-${pad2(d)}';
  }

  @override
  Widget build(BuildContext context) {
    final t = parts(todayStr());
    final y0 = t[0] - widget.back, yn = t[0] + widget.ahead;
    final cur = parts(widget.value.isNotEmpty ? widget.value : (widget.suggest.isNotEmpty ? widget.suggest : todayStr()));
    return FieldBox(
      label: widget.label,
      error: widget.error,
      bad: widget.bad,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PillButton(text: widget.value.isEmpty ? widget.empty : prettyDate(widget.value), empty: widget.value.isEmpty, open: open, bad: widget.bad, onTap: () => setOpen(!open)),
        WheelPanel(
          open: open,
          wheels: [
            WheelSpec(count: yn - y0 + 1, index: cur[0] - y0, label: (i) => '${y0 + i}', loop: false, flex: 3, onPick: (i) => widget.onChanged(_clampDate(y0 + i, cur[1], cur[2]))),
            WheelSpec(count: 12, index: cur[1] - 1, label: (i) => '${i + 1}-р сар', flex: 4, disabled: (i) => widget.ahead == 0 && cur[0] == t[0] && i + 1 > t[1], onPick: (i) => widget.onChanged(_clampDate(cur[0], i + 1, cur[2]))),
            WheelSpec(count: 31, index: cur[2] - 1, label: (i) => '${i + 1}', flex: 2, disabled: (i) {
              var maxD = daysIn(cur[0], cur[1]);
              if (widget.ahead == 0 && cur[0] == t[0] && cur[1] == t[1]) maxD = t[2];
              return i + 1 > maxD;
            }, onPick: (i) => widget.onChanged(_clampDate(cur[0], cur[1], i + 1))),
          ],
          left: [
            if (widget.todayBtn) TextLink('Өнөөдөр', onTap: () => widget.onChanged(todayStr())),
            if (widget.clearable) TextLink('Арилгах', onTap: () {
              widget.onChanged('');
              setOpen(false);
            }),
          ],
          onDone: () => setOpen(false),
        ),
      ]),
    );
  }
}

class PillButton extends StatelessWidget {
  const PillButton({super.key, required this.text, required this.open, required this.onTap, this.empty = false, this.bad = false});
  final String text;
  final bool open, empty, bad;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(color: bad ? const Color(0xFFFFF5F2) : Z.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: bad ? Z.danger : (open ? Z.pine : Colors.transparent), width: 2)),
          child: Row(children: [
            Expanded(child: Text(text, style: Z.ui(size: 15, weight: FontWeight.w700, color: empty ? Z.pine.withValues(alpha: .45) : Z.pine))),
            AnimatedRotation(turns: open ? .5 : 0, duration: const Duration(milliseconds: 380), curve: Z.spring, child: Ico('chev', size: 18, color: Z.muted)),
          ]),
        ),
      );
}

class WheelSpec {
  WheelSpec({required this.count, required this.index, required this.label, required this.onPick, this.loop = true, this.flex = 1, this.disabled});
  final int count, index, flex;
  final String Function(int) label;
  final ValueChanged<int> onPick;
  final bool loop;
  final bool Function(int)? disabled;
}

/// iPhone-style drum wheels in a panel that slides open under its field.
class WheelPanel extends StatelessWidget {
  const WheelPanel({super.key, required this.open, required this.wheels, this.left = const [], required this.onDone, this.sep});
  final bool open;
  final List<WheelSpec> wheels;
  final List<Widget> left;
  final VoidCallback onDone;
  final String? sep;
  @override
  Widget build(BuildContext context) => AnimatedSize(
        duration: const Duration(milliseconds: 380),
        curve: Z.ease,
        alignment: Alignment.topCenter,
        child: !open
            ? const SizedBox(width: double.infinity)
            : Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
                decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(24), boxShadow: Z.soft()),
                child: Column(children: [
                  SizedBox(
                    height: 180,
                    child: Stack(children: [
                      Center(child: Container(height: 36, decoration: BoxDecoration(color: Z.mint, borderRadius: BorderRadius.circular(12)))),
                      Row(children: [
                        for (var i = 0; i < wheels.length; i++) ...[
                          if (i > 0 && sep != null) Text(sep!, style: Z.ui(size: 20, weight: FontWeight.w800, color: Z.pine)),
                          Expanded(flex: wheels[i].flex, child: _Wheel(spec: wheels[i])),
                        ],
                      ]),
                    ]),
                  ),
                  Row(children: [
                    ...left,
                    const Spacer(),
                    TextButton(onPressed: onDone, child: Text('Болсон', style: Z.ui(size: 14, weight: FontWeight.w800, color: Z.orangeDeep))),
                  ]),
                ]),
              ),
      );
}

class _Wheel extends StatefulWidget {
  const _Wheel({required this.spec});
  final WheelSpec spec;
  @override
  State<_Wheel> createState() => _WheelState();
}

class _WheelState extends State<_Wheel> {
  late FixedExtentScrollController c;
  @override
  void initState() {
    super.initState();
    c = FixedExtentScrollController(initialItem: widget.spec.loop ? widget.spec.count * 50 + widget.spec.index : widget.spec.index);
  }

  @override
  void didUpdateWidget(_Wheel old) {
    super.didUpdateWidget(old);
    final s = widget.spec;
    final curI = c.hasClients ? c.selectedItem : 0;
    final shown = ((curI % s.count) + s.count) % s.count;
    if (shown != s.index && c.hasClients) {
      final target = s.loop ? curI - shown + s.index : s.index;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && c.hasClients) c.animateToItem(target, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      });
    }
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.spec;
    return CupertinoPicker(
      scrollController: c,
      itemExtent: 36,
      looping: s.loop,
      diameterRatio: 1.4,
      squeeze: 1.05,
      selectionOverlay: const SizedBox(),
      onSelectedItemChanged: (i) {
        HapticFeedback.selectionClick();
        final v = ((i % s.count) + s.count) % s.count;
        if (v != s.index) s.onPick(v);
      },
      children: [
        for (var i = 0; i < s.count; i++)
          Center(child: Text(s.label(i), style: Z.ui(size: 16, weight: FontWeight.w700, color: (s.disabled?.call(i) ?? false) ? Z.pine.withValues(alpha: .25) : Z.pine))),
      ],
    );
  }
}

/* ---------- pictures ---------- */
/// a photo that may be a server URL or a data: URL kept on the phone
Widget netOrData(String src, {BoxFit fit = BoxFit.cover, Widget? fallback}) {
  if (src.startsWith('data:')) {
    try {
      return Image.memory(base64Decode(src.split(',').last), fit: fit, gaplessPlayback: true);
    } catch (_) {
      return fallback ?? const SizedBox();
    }
  }
  return Image.network(src, fit: fit, gaplessPlayback: true, errorBuilder: (_, _, _) => fallback ?? Image.asset('assets/img/icon-192.png', fit: fit));
}

/// the picture of a kind of pet (the user's photos for the built-in six, a server photo, or a paw)
class PetTypePic extends StatelessWidget {
  const PetTypePic(this.k, {super.key, this.size});
  final String k;
  final double? size;
  @override
  Widget build(BuildContext context) {
    final t = st.petBy(k);
    final Widget img = t.asset.isNotEmpty
        ? Image.asset(t.asset, fit: BoxFit.contain)
        : t.url.isNotEmpty
            ? Image.network(t.url, fit: BoxFit.contain, errorBuilder: (_, _, _) => SvgArt(pawSvg()))
            : SvgArt(pawSvg());
    return SizedBox(width: size, height: size, child: img);
  }
}

/// a pet's photo, or the picture of its kind
class PetPic extends StatelessWidget {
  const PetPic({super.key, required this.photo, required this.k, this.size = 44, this.round = true, this.pad = .12});
  final String photo, k;
  final double size, pad;
  final bool round;
  @override
  Widget build(BuildContext context) {
    final inner = photo.isNotEmpty
        ? netOrData(photo, fallback: PetTypePic(k))
        : Padding(padding: EdgeInsets.all(size * pad), child: PetTypePic(k));
    return SizedBox(width: size, height: size, child: round ? ClipOval(child: inner) : inner);
  }
}

/// product picture: the photo when one is set, otherwise the drawn illustration
class ProductPic extends StatelessWidget {
  const ProductPic(this.p, {super.key, this.size});
  final Product p;
  final double? size;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: size, height: size,
        child: p.photo.isNotEmpty
            ? ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.network(webUrl(p.photo), fit: BoxFit.contain, errorBuilder: (_, _, _) => Image.asset('assets/img/icon-192.png')))
            : SvgArt(productArt(p.art)),
      );
}

/// The Zoomies logo: "Z oo mies" with two round eyes that look around.
class Wordmark extends StatefulWidget {
  Wordmark({super.key, this.size = 22, Color? color, Color? eyeRing}) : color = color ?? Z.pine, eyeRing = eyeRing ?? Z.pine;
  final double size;
  final Color color, eyeRing;
  @override
  State<Wordmark> createState() => _WordmarkState();
}

class _WordmarkState extends State<Wordmark> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(milliseconds: 4200))..repeat();
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    final pupil = Container(width: .24 * s, height: .24 * s, decoration: BoxDecoration(color: Z.navy, shape: BoxShape.circle));
    Widget eye(double dy) => Transform.translate(
          offset: Offset(0, dy * s),
          child: Container(
            width: .56 * s, height: .56 * s,
            margin: EdgeInsets.symmetric(horizontal: .02 * s),
            decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: widget.eyeRing, width: .07 * s)),
            // the pupils glide: rest, look right, look left, look down, back to rest
            child: AnimatedBuilder(
              animation: c,
              builder: (_, child) => Center(
                child: Transform.translate(offset: Offset(kf(c.value, _lookX, Z.ease) * s, kf(c.value, _lookY, Z.ease) * s), child: child),
              ),
              child: pupil,
            ),
          ),
        );
    final t = Z.logo(size: s, color: widget.color, height: 1);
    return Semantics(
      label: 'Zoomies',
      child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
        Text('Z', style: t),
        // its own layer, so the moving pupils do not repaint the screen around them
        RepaintBoundary(child: Padding(padding: EdgeInsets.only(top: .08 * s), child: Row(mainAxisSize: MainAxisSize.min, children: [eye(.06), eye(-.07)]))),
        Text('mies', style: t),
      ]),
    );
  }
}

const _lookX = [(0.0, 0.0), (.18, 0.0), (.24, .09), (.42, .09), (.48, -.09), (.66, -.09), (.72, 0.0), (.94, 0.0), (1.0, 0.0)];
const _lookY = [(0.0, 0.0), (.18, 0.0), (.24, -.03), (.42, -.03), (.48, .02), (.66, .02), (.72, .07), (.94, .07), (1.0, 0.0)];

/// Keyframes like CSS: [pts] are (time 0..1, value) pairs; each segment between two of them is eased by [curve].
double kf(double t, List<(double, double)> pts, [Curve curve = Curves.linear]) {
  if (t <= pts.first.$1) return pts.first.$2;
  for (var i = 1; i < pts.length; i++) {
    final (t1, v1) = pts[i];
    if (t <= t1) {
      final (t0, v0) = pts[i - 1];
      if (t1 <= t0) return v1;
      return v0 + (v1 - v0) * curve.transform((t - t0) / (t1 - t0));
    }
  }
  return pts.last.$2;
}

/// A peeking dog or cat head that lives a little: blinks, tilts and wiggles its ears now and then.
/// The sad dog (empty cart) sighs instead, with drooped ears and a tear rolling down.
class PetHead extends StatefulWidget {
  const PetHead({super.key, required this.cat, this.sad = false, required this.width, this.moveDelay = Duration.zero});
  final bool cat, sad;
  final double width;
  final Duration moveDelay;
  @override
  State<PetHead> createState() => _PetHeadState();
}

class _PetHeadState extends State<PetHead> with TickerProviderStateMixin {
  late final HeadLayers art = widget.cat ? catHead() : dogHead(sad: widget.sad);
  late final blink = AnimationController(vsync: this, duration: Duration(milliseconds: widget.sad ? 4000 : 4500))..repeat();
  late final move = AnimationController(vsync: this, duration: Duration(milliseconds: widget.sad ? 3200 : 6000));
  late final tear = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));
  Timer? _start;

  @override
  void initState() {
    super.initState();
    if (widget.sad) {
      move.repeat();
      tear.repeat();
    } else {
      _start = Timer(widget.moveDelay, () => mounted ? move.repeat() : null);
    }
  }

  @override
  void dispose() {
    _start?.cancel();
    blink.dispose();
    move.dispose();
    tear.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.width, h = w * 200 / 300, k = w / 300, a = art, sad = widget.sad;
    Widget layer(String svg) => RepaintBoundary(child: SvgArt(svg, width: w, height: h));
    final back = layer(a.back), earL = layer(a.earL), earR = layer(a.earR), face = layer(a.face), eyes = layer(a.eyes);
    final tearArt = a.tear == null ? null : layer(a.tear!);
    Widget spin(double deg, double x, double y, Widget child) =>
        Transform.rotate(angle: deg * pi / 180, alignment: Alignment.topLeft, origin: Offset(x * k, y * k), child: child);
    return SizedBox(
      width: w, height: h,
      child: ClipRect(
        child: AnimatedBuilder(
          animation: Listenable.merge([blink, move, tear]),
          builder: (_, _) {
            final m = move.value;
            final headY = sad ? kf(m, const [(0.0, 0.0), (.5, 9.0), (1.0, 0.0)], Curves.easeInOut) : 0.0;
            final tilt = sad ? -4.0 : kf(m, const [(0.0, 0.0), (.3, 0.0), (.38, -5.0), (.55, -5.0), (.62, 3.0), (.8, 3.0), (1.0, 0.0)], Curves.easeInOut);
            final ear = sad ? 12.0 : kf(m, const [(0.0, 0.0), (.36, 0.0), (.44, 6.0), (.52, -2.0), (1.0, 0.0)], Curves.easeInOut);
            final lid = sad
                ? kf(blink.value, const [(0.0, 1.0), (.88, 1.0), (.92, .15), (1.0, 1.0)], Curves.ease)
                : kf(blink.value, const [(0.0, 1.0), (.92, 1.0), (.95, .1), (1.0, 1.0)], Curves.ease);
            return Transform.translate(
              offset: Offset(0, headY * k),
              child: spin(tilt, 150, 200, Stack(children: [
                back,
                spin(ear, a.earLx, a.earY, earL),
                spin(-ear, a.earRx, a.earY, earR),
                face,
                Transform.scale(scaleX: 1, scaleY: lid, alignment: Alignment(0, a.eyeY / 100 - 1), child: eyes),
                if (tearArt != null)
                  Transform.translate(
                    offset: Offset(0, kf(tear.value, const [(0.0, -6.0), (.75, 26.0), (1.0, 34.0)], Curves.easeIn) * k),
                    child: Opacity(opacity: kf(tear.value, const [(0.0, 0.0), (.2, 1.0), (.75, 1.0), (1.0, 0.0)], Curves.easeIn), child: tearArt),
                  ),
              ])),
            );
          },
        ),
      ),
    );
  }
}

/* ---------- small helpers ---------- */
Future<void> openUrl(String url) async {
  try {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (_) {}
}

Future<bool> copyText(String t) async {
  try {
    await Clipboard.setData(ClipboardData(text: t));
    return true;
  } catch (_) {
    return false;
  }
}

/// A quiet empty state (icon, title, text).
class EmptyNote extends StatelessWidget {
  const EmptyNote({super.key, required this.icon, required this.title, required this.text});
  final String icon, title, text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
        decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(26)),
        child: Column(children: [
          Container(width: 76, height: 76, decoration: BoxDecoration(color: Z.limeSoft, shape: BoxShape.circle), alignment: Alignment.center, child: Ico(icon, size: 36, color: Z.pine)),
          const SizedBox(height: 10),
          Text(title, style: Z.ui(size: 15, weight: FontWeight.w700, color: Z.pine)),
          const SizedBox(height: 4),
          Text(text, textAlign: TextAlign.center, style: Z.ui(size: 13, color: Z.muted, height: 1.4)),
        ]),
      );
}

class StatusPill extends StatelessWidget {
  const StatusPill(this.text, this.color, {super.key});
  final String text;
  final int color;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(color: Color(color).withValues(alpha: .1), borderRadius: BorderRadius.circular(99)),
        child: Text(text, style: Z.ui(size: 11, weight: FontWeight.w700, color: Color(color))),
      );
}

class FeatPill extends StatelessWidget {
  const FeatPill({super.key});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(color: Z.orange, borderRadius: BorderRadius.circular(8)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Ico('starS', size: 11, color: Z.navy),
          const SizedBox(width: 3),
          Text('Онцлох', style: Z.ui(size: 10.5, weight: FontWeight.w800, color: Z.navy)),
        ]),
      );
}

/// a row of a small coloured icon tile (health types, notes…)
class IconTile extends StatelessWidget {
  const IconTile({super.key, required this.icon, required this.fg, required this.bg, this.size = 38, this.radius = 12});
  final String icon;
  final Color fg, bg;
  final double size, radius;
  @override
  Widget build(BuildContext context) => Container(width: size, height: size, decoration: BoxDecoration(color: Z.tint(bg), borderRadius: BorderRadius.circular(radius)), alignment: Alignment.center, child: Ico(icon, size: size * .55, color: Z.dark && bg.a < 1 && fg == Z.navy ? Z.pine : fg));
}

/// A two-tap delete: the first tap arms it, the second does it.
class SureButton extends StatefulWidget {
  const SureButton({super.key, required this.text, required this.sureText, required this.onSure, this.note});
  final String text, sureText;
  final VoidCallback onSure;
  final String? note;
  @override
  State<SureButton> createState() => _SureButtonState();
}

class _SureButtonState extends State<SureButton> {
  bool sure = false;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ZButton(sure ? widget.sureText : widget.text, kind: BtnKind.danger, onTap: () {
          if (!sure) {
            setState(() => sure = true);
            return;
          }
          widget.onSure();
        }),
        if (sure && widget.note != null)
          Rise(
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Ico('alert', size: 18, color: Z.danger),
                const SizedBox(width: 8),
                Expanded(child: Text(widget.note!, style: Z.ui(size: 12.5, weight: FontWeight.w600, color: Z.danger, height: 1.4))),
              ]),
            ),
          ),
      ]);
}

/// switch dark mode on or off, remember it, and redraw every screen with the new colours (keeping where you are)
void setDark(bool v) {
  if (Z.dark == v) return;
  final fade = DarkFade._key.currentState;
  if (fade != null) {
    fade.run(() => _flipDark(v));
  } else {
    _flipDark(v);
  }
}

void _flipDark(bool v) {
  Z.dark = v;
  st.prefs.setBool('zoomies.dark', v);
  void mark(Element e) {
    e.markNeedsBuild();
    e.visitChildren(mark);
  }

  final root = WidgetsBinding.instance.rootElement;
  if (root != null) mark(root);
}

/// Wraps the whole app: when the mode flips it lays a picture of the old look over the new one
/// and fades it out, so light and dark cross-fade instead of snapping.
class DarkFade extends StatefulWidget {
  DarkFade({required this.child}) : super(key: _key);
  static final _key = GlobalKey<_DarkFadeState>();
  final Widget child;
  @override
  State<DarkFade> createState() => _DarkFadeState();
}

class _DarkFadeState extends State<DarkFade> with SingleTickerProviderStateMixin {
  final box = GlobalKey();
  late final ctl = AnimationController(vsync: this, duration: const Duration(milliseconds: 480));
  late final out = CurvedAnimation(parent: ReverseAnimation(ctl), curve: Curves.easeInOut);
  ui.Image? shot;
  bool busy = false;

  Future<void> run(VoidCallback flip) async {
    if (busy) return;
    busy = true;
    ui.Image? img;
    try {
      final b = box.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (b != null) img = await b.toImage(pixelRatio: MediaQuery.devicePixelRatioOf(context));
    } catch (_) {}
    if (!mounted || img == null) {
      img?.dispose();
      flip();
      busy = false;
      return;
    }
    setState(() => shot = img);
    flip();
    await ctl.forward(from: 0);
    if (mounted) setState(() => shot = null);
    img.dispose();
    busy = false;
  }

  @override
  void dispose() {
    ctl.dispose();
    shot?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(textDirection: TextDirection.ltr, fit: StackFit.passthrough, children: [
        RepaintBoundary(key: box, child: widget.child),
        if (shot != null) Positioned.fill(child: IgnorePointer(child: FadeTransition(opacity: out, child: RawImage(image: shot, fit: BoxFit.fill)))),
      ]);
}

/// the moon / sun button next to the bell: dark mode on and off
class DarkBtn extends StatelessWidget {
  const DarkBtn({super.key, this.size = 46});
  final double size;
  @override
  Widget build(BuildContext context) => CircleBtn(
        icon: Z.dark ? 'sun' : 'moon',
        size: size,
        label: Z.dark ? 'Цайвар горим' : 'Бараан горим',
        onTap: () => setDark(!Z.dark),
        child: TweenAnimationBuilder<double>(
          key: ValueKey(Z.dark),
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 520),
          curve: Z.spring,
          builder: (_, v, child) => Transform.rotate(angle: (1 - v) * -1.6, child: Transform.scale(scale: .4 + .6 * v, child: child)),
          child: Ico(Z.dark ? 'sun' : 'moon', size: 20, color: Z.dark ? Z.lime : Z.pine),
        ),
      );
}
