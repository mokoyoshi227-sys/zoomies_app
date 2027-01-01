import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/* ---------- the top of a page that stays while the rest slides over it ---------- */

/// what the parts of such a page know about each other
class StayLink {
  StayLink(this.scroll);
  final ScrollController scroll;
  double room = 0; // how tall the window of the page is
  RenderStay? _block;

  double get _at => scroll.hasClients ? scroll.positions.last.pixels : 0;
  double get _tall => _block != null && _block!.hasSize ? _block!.size.height : 0;

  /// what does not fit on a low screen scrolls away first, so that all of it can be seen
  double get _over => max(0, _tall + 64 - room);

  /// how much of the block is covered
  double get covered => (_at - _over).clamp(0, _tall);
  double get _line => _tall - covered;
  bool get gone => _tall > 0 && covered >= _tall;

  /// scrolled this far, the page has reached the top
  double get end => _tall + _over;
}

class _Scope extends InheritedWidget {
  const _Scope({required this.link, required super.child});
  final StayLink link;
  @override
  bool updateShouldNotify(_Scope old) => old.link != link;
}

/// The part that stays. It is the first thing in the scroll view and moves back by as much as the page has moved.
class Stay extends StatefulWidget {
  const Stay({super.key, required this.link, required this.child});
  final StayLink link;
  final Widget child;
  @override
  State<Stay> createState() => _StayState();
}

class _StayState extends State<Stay> {
  bool gone = false;

  @override
  void initState() {
    super.initState();
    widget.link.scroll.addListener(see);
  }

  @override
  void didUpdateWidget(Stay old) {
    super.didUpdateWidget(old);
    if (old.link.scroll == widget.link.scroll) return;
    old.link.scroll.removeListener(see);
    widget.link.scroll.addListener(see);
  }

  @override
  void dispose() {
    widget.link.scroll.removeListener(see);
    super.dispose();
  }

  void see() {
    final now = widget.link.gone;
    if (now != gone && mounted) setState(() => gone = now);
  }

  @override
  Widget build(BuildContext context) => _Scope(
        link: widget.link,
        child: _StayBox(link: widget.link, child: TickerMode(enabled: !gone, child: RepaintBoundary(child: widget.child))), // nothing moves while nobody sees it
      );
}

class _StayBox extends SingleChildRenderObjectWidget {
  const _StayBox({required this.link, super.child});
  final StayLink link;
  @override
  RenderStay createRenderObject(BuildContext context) => RenderStay(link);
  @override
  void updateRenderObject(BuildContext context, RenderStay r) => r.link = link;
}

mixin _Follows on RenderProxyBox {
  StayLink get link;
  void _moved() {
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    link.scroll.addListener(_moved);
  }

  @override
  void detach() {
    link.scroll.removeListener(_moved);
    super.detach();
  }
}

class RenderStay extends RenderProxyBox with _Follows {
  RenderStay(this._link) {
    _link._block = this;
  }
  StayLink _link;
  @override
  StayLink get link => _link;
  set link(StayLink v) {
    if (v == _link) return;
    if (attached) _link.scroll.removeListener(_moved);
    _link = v.._block = this;
    if (attached) v.scroll.addListener(_moved);
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) => super.paint(context, offset + Offset(0, link.covered));

  @override
  void applyPaintTransform(RenderObject child, Matrix4 transform) => transform.translateByDouble(0, link.covered, 0, 1);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => result.addWithPaintOffset(
        offset: Offset(0, link.covered),
        position: position,
        hitTest: (r, p) => super.hitTestChildren(r, position: p),
      );
}

/// What is in it loses its sharpness little by little while the page slides over it; outside a [Stay] it does nothing.
class Frost extends StatelessWidget {
  const Frost({super.key, required this.child, this.most = 16});
  final Widget child;
  final double most;
  @override
  Widget build(BuildContext context) {
    final link = context.dependOnInheritedWidgetOfExactType<_Scope>()?.link;
    return link == null ? child : _FrostBox(link: link, most: most, child: RepaintBoundary(child: child));
  }
}

class _FrostBox extends SingleChildRenderObjectWidget {
  const _FrostBox({required this.link, required this.most, super.child});
  final StayLink link;
  final double most;
  @override
  RenderFrost createRenderObject(BuildContext context) => RenderFrost(link, most);
  @override
  void updateRenderObject(BuildContext context, RenderFrost r) => r.link = link;
}

class RenderFrost extends RenderProxyBox with _Follows {
  RenderFrost(this._link, this.most);
  final double most;
  StayLink _link;
  @override
  StayLink get link => _link;
  set link(StayLink v) {
    if (v == _link) return;
    if (attached) _link.scroll.removeListener(_moved);
    _link = v;
    if (attached) v.scroll.addListener(_moved);
    markNeedsPaint();
  }

  /// how blurred it is now
  double get blur {
    final block = link._block;
    if (block == null || !block.attached || !hasSize || size.isEmpty) return 0;
    final bottom = localToGlobal(Offset(0, size.height), ancestor: block).dy - link.covered;
    return most * pow(((bottom - link._line) / size.height).clamp(0.0, 1.0), 1.15);
  }

  @override
  bool get alwaysNeedsCompositing => child != null;

  @override
  void paint(PaintingContext context, Offset offset) {
    final b = blur;
    if (b < .15) {
      layer = null;
      return super.paint(context, offset);
    }
    final l = (layer as ImageFilterLayer?) ?? ImageFilterLayer();
    l.imageFilter = ui.ImageFilter.blur(sigmaX: b, sigmaY: b, tileMode: TileMode.clamp);
    context.pushLayer(l, super.paint, offset);
    layer = l;
  }
}

/// The page that slides over a [Stay]: it becomes a sheet with round corners as soon as it starts to cover it.
class StaySheet extends StatefulWidget {
  const StaySheet({super.key, required this.link, required this.sliver});
  final StayLink link;
  final Widget sliver;
  @override
  State<StaySheet> createState() => _StaySheetState();
}

class _StaySheetState extends State<StaySheet> {
  final on = ValueNotifier<double>(0);

  @override
  void initState() {
    super.initState();
    widget.link.scroll.addListener(see);
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? see() : null);
  }

  @override
  void didUpdateWidget(StaySheet old) {
    super.didUpdateWidget(old);
    if (old.link.scroll == widget.link.scroll) return;
    old.link.scroll.removeListener(see);
    widget.link.scroll.addListener(see);
  }

  @override
  void dispose() {
    widget.link.scroll.removeListener(see);
    on.dispose();
    super.dispose();
  }

  void see() => on.value = (widget.link.covered / 14).clamp(0, 1);

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: on,
        builder: (_, v, child) => DecoratedSliver(
          decoration: BoxDecoration(
            color: Z.mint.withValues(alpha: v),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
            boxShadow: v == 0 ? null : [BoxShadow(color: (Z.dark ? Colors.black : Z.navy).withValues(alpha: (Z.dark ? .5 : .16) * v), blurRadius: 26, offset: const Offset(0, -8))],
          ),
          sliver: child,
        ),
        child: widget.sliver,
      );
}
