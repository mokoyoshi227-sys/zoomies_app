import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../icons.dart';
import '../theme.dart';
import 'common.dart';

/* ---------- a profile on the whole screen: the photo on top stays, a white sheet slides over it, the buttons stay at the bottom ----------
   a pet of «Сарвуу» (feed_pet.dart), a vet, a clinic (vets.dart) and a shelter (adopt.dart) */
class PhotoPage extends StatelessWidget {
  const PhotoPage({super.key, required this.photo, required this.none, required this.children, this.onPhoto, this.menu, this.bottom, this.onEnd});

  /// its address; '' = none yet
  final String photo;

  /// drawn instead of a photo, for a top this tall; null = nothing known yet
  final Widget Function(double top)? none;
  final List<Widget> children;
  final VoidCallback? onPhoto;
  final Widget? menu, bottom;

  /// the end is near: more can be loaded
  final VoidCallback? onEnd;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: _page);

  Widget _page(BuildContext context, BoxConstraints box) {
    final pad = MediaQuery.paddingOf(context), bare = photo.isEmpty && none != null; // without a photo the top is lower
    final top = min(box.maxHeight * (bare ? .34 : .46), min(box.maxWidth, 640.0) * (bare ? .74 : 1.02));
    return Stack(children: [
      // the photo stays; the sheet slides over it
      Positioned(
        left: 0, right: 0, top: 0, height: top + 34,
        child: ColoredBox(
          color: Z.blueSoft,
          child: photo.isNotEmpty ? netOrData(photo, fallback: Center(child: none?.call(top))) : Padding(padding: EdgeInsets.only(top: pad.top), child: Center(child: none?.call(top))),
        ),
      ),
      NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.axis == Axis.vertical && n.metrics.extentAfter < 900) onEnd?.call();
          return false;
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          child: Column(children: [
            GestureDetector(behavior: HitTestBehavior.opaque, onTap: photo.isEmpty ? null : onPhoto, child: SizedBox(height: top, width: double.infinity)),
            Container(
              width: double.infinity,
              constraints: BoxConstraints(minHeight: box.maxHeight - top),
              decoration: BoxDecoration(color: Z.card, borderRadius: const BorderRadius.vertical(top: Radius.circular(34)), boxShadow: [BoxShadow(color: Z.shade(.1), blurRadius: 22, offset: const Offset(0, -6))]),
              child: Align(
                alignment: Alignment.topCenter, // a short page begins at the top of the sheet too
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(20, 24, 20, 100 + pad.bottom),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
      Positioned(
        left: 16, right: 16, top: pad.top + 12,
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Semantics(button: true, label: 'Буцах', child: Press(scale: .9, onTap: () => Navigator.of(context).maybePop(), child: roundDisc('left'))),
          ?menu,
        ]),
      ),
      if (bottom != null)
        Positioned(
          left: 0, right: 0, bottom: 0,
          child: Container(
            padding: EdgeInsets.fromLTRB(20, 22, 20, 16 + pad.bottom),
            decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Z.card.withValues(alpha: 0), Z.card, Z.card], stops: const [0, .42, 1])),
            child: Center(heightFactor: 1, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 600), child: bottom)),
          ),
        ),
    ]);
  }
}

/// a white round button over the photo
Widget roundDisc(String icon) => Container(width: 46, height: 46, decoration: BoxDecoration(color: Z.card.withValues(alpha: .92), shape: BoxShape.circle, boxShadow: Z.soft(.1)), alignment: Alignment.center, child: Ico(icon, size: 21, color: Z.pine));

/// the numbers of a profile side by side, with thin lines between them
class CountRow extends StatelessWidget {
  const CountRow(this.items, {super.key});
  final List<(String, String)> items; // the number and what it counts
  @override
  Widget build(BuildContext context) => Row(children: [
        for (final (i, (n, t)) in items.indexed) ...[
          if (i > 0) Container(width: 1, height: 30, color: Z.line),
          Expanded(
            child: MergeSemantics(
              child: Column(children: [
                Text(n, style: Z.ui(size: 20, weight: FontWeight.w800, color: Z.pine, height: 1.2)),
                Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 12.5, color: Z.muted)),
              ]),
            ),
          ),
        ],
      ]);
}

/// the wide button at the bottom
class WideBtn extends StatelessWidget {
  const WideBtn(this.text, {super.key, required this.on, required this.onTap, this.icon});
  final String text;
  final String? icon;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final ink = on ? Colors.white : Z.chatInk;
    return Semantics(
      button: true,
      child: Press(
        scale: .97,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 280),
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: on ? Z.chatFill : Z.blueSoft, borderRadius: BorderRadius.circular(28)),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[Ico(icon!, size: 19, color: ink), const SizedBox(width: 8)],
              Text(text, style: Z.ui(size: 16, weight: FontWeight.w800, color: ink)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// a round one beside it
class SideBtn extends StatelessWidget {
  const SideBtn(this.icon, {super.key, required this.label, required this.onTap});
  final String icon, label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: Press(
          scale: .92,
          onTap: onTap,
          child: Container(width: 56, height: 56, decoration: BoxDecoration(color: Z.blueSoft, shape: BoxShape.circle), alignment: Alignment.center, child: Ico(icon, size: 21, color: Z.chatInk)),
        ),
      );
}

/// where it is, when it is open, its number: an icon and the words; the whole line can be tapped
class FactRow extends StatelessWidget {
  const FactRow(this.icon, this.text, {super.key, this.onTap, this.under});
  final String icon, text;
  final VoidCallback? onTap;
  final Widget? under;
  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        IconTile(icon: icon, fg: Z.pine, bg: Z.mint, size: 38, radius: 12),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 9),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(text, style: Z.ui(size: 14.5, height: 1.4)),
              if (under != null) Padding(padding: const EdgeInsets.only(top: 6), child: under),
            ]),
          ),
        ),
        if (onTap != null) Padding(padding: const EdgeInsets.only(top: 11, left: 8), child: RotatedBox(quarterTurns: 2, child: Ico('back', size: 16, color: Z.muted))),
      ]),
    );
    return onTap == null ? row : Semantics(button: true, child: Press(scale: .98, onTap: onTap, child: row));
  }
}
