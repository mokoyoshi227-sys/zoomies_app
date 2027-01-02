import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../icons.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/stay.dart';
import 'account.dart';
import 'adopt.dart';
import 'chats.dart' show openChats;
import 'feed.dart';
import 'home.dart';
import 'qr.dart';
import 'shop.dart';
import 'vets.dart';

/// one scroll controller per tab, so tapping the tab you are on scrolls it back to the top
final tabScroll = {for (final t in Store.tabs) t: ScrollController()};

/// the signed-in app: the tabs, four in the bottom bar beside Home; the QR collars open from the button at the top of Home
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  String shown = st.tab;
  bool back = false;
  @override
  Widget build(BuildContext context) {
    if (shown != st.tab) {
      back = st.screenBack || Store.tabs.indexOf(st.tab) < Store.tabs.indexOf(shown);
      shown = st.tab;
    }
    final Widget page = switch (st.tab) {
      'feed' => FeedTab(key: ValueKey('feed')),
      'shop' => ShopTab(key: ValueKey('shop')),
      'qr' => QrTab(key: ValueKey('qr')),
      'vets' => VetsTab(key: ValueKey('vets')),
      'adopt' => AdoptTab(key: ValueKey('adopt')),
      _ => HomeTab(key: ValueKey('home')),
    };
    final waiting = st.orgWaiting + st.complaintsWaiting;
    return Stack(children: [
      Positioned.fill(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 520),
          switchInCurve: Z.ease,
          switchOutCurve: Curves.easeIn,
          layoutBuilder: (cur, prev) => Stack(fit: StackFit.expand, children: [...prev, ?cur]),
          transitionBuilder: (c, a) {
            final incoming = c.key == page.key;
            final dx = incoming ? (back ? -.1 : .1) : (back ? .1 : -.1);
            return FadeTransition(
              opacity: a,
              child: AnimatedBuilder(animation: a, builder: (_, ch) => FractionalTranslation(translation: Offset(dx * (1 - a.value), 0), child: ch), child: c),
            );
          },
          child: page,
        ),
      ),
      Positioned(
        right: max(16, (MediaQuery.sizeOf(context).width - 640) / 2 + 16), // on a wide screen: at the edge of the page's own column
        bottom: NavBar.height + MediaQuery.of(context).padding.bottom * .75 + 14,
        // the clinics' map and the adoption page have their own things in this corner
        child: FloatBtn(show: st.hasChat && st.cloudOn && const ['home', 'feed', 'shop', 'qr'].contains(st.tab), icon: 'chat', label: st.chatNew > 0 ? 'Чат, уншаагүй ${st.chatNew}' : 'Чат', count: st.chatNew, onTap: openChats),
      ),
      // the same on the other side, only for somebody who runs a clinic or a shelter
      Positioned(
        left: max(16, (MediaQuery.sizeOf(context).width - 640) / 2 + 16),
        bottom: NavBar.height + MediaQuery.of(context).padding.bottom * .75 + 14,
        child: FloatBtn(
          show: st.org != null && st.cloudOn && const ['home', 'shop', 'qr'].contains(st.tab),
          icon: 'clinic',
          label: ['Миний байгууллага', if (st.orgNews > 0) 'шинэ мэдэгдэлтэй', if (waiting > 0) 'хариу хүлээж буй $waiting'].join(', '),
          count: waiting,
          glow: st.orgNews > 0,
          badgeRight: true,
          onTap: () => st.go('org'),
        ),
      ),
      Positioned(left: 0, right: 0, bottom: 0, child: NavBar()),
    ]);
  }
}

/// the bottom bar: the full width of the screen, round at the top, with a dip in the middle where the violet Home button sits
class NavBar extends StatelessWidget {
  const NavBar({super.key});
  static const items = [('feed', 'feed', 'Сарвуу', 'Сарвуу'), ('shop', 'shop', 'Дэлгүүр', 'Дэлгүүр'), ('vets', 'clinic', 'Эмнэлэг', 'Малын эмнэлэг, эмч'), ('adopt', 'adopt', 'Үрчлэлт', 'Үрчлэлт')];

  /// the bar without the phone's own strip below it, and how far the button stands out above it
  static const height = 64.0, rise = 30.0, button = 62.0;

  static void tap(String k) {
    closeSheet();
    if (st.tab == k) {
      final c = tabScroll[k]!;
      if (c.hasClients) c.animateTo(0, duration: const Duration(milliseconds: 500), curve: Z.ease);
      return;
    }
    st.go(k, back: Store.tabs.indexOf(k) < Store.tabs.indexOf(st.tab));
  }

  @override
  Widget build(BuildContext context) {
    final low = MediaQuery.of(context).padding.bottom * .75; // the home line of a phone without buttons may sit close to the names
    Widget item(int k) => Expanded(child: _NavItem(icon: items[k].$2, text: items[k].$3, label: items[k].$4, on: st.tab == items[k].$1, onTap: () => tap(items[k].$1)));
    return SizedBox(
      height: rise + height + low,
      child: CustomPaint(
        painter: _BarShape(Z.bar, Z.line, Z.shade(.10)),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Stack(alignment: Alignment.topCenter, children: [
              Positioned(
                left: 3, right: 3, top: rise, height: height,
                child: Row(children: [item(0), item(1), const SizedBox(width: 80), item(2), item(3)]),
              ),
              Positioned(top: 0, child: _HomeBtn(on: st.tab == 'home', onTap: () => tap('home'))),
            ]),
          ),
        ),
      ),
    );
  }
}

class _BarShape extends CustomPainter {
  const _BarShape(this.fill, this.line, this.shadow);
  final Color fill, line, shadow;

  Path shape(Size s) {
    const top = NavBar.rise, r = 26.0; // r: the bar's own corners
    const n = NavBar.button / 2 + 7, e = 14.0; // the dip follows the button at 7 px; e: how round its two edges are
    const cy = NavBar.button / 2 - top; // the button's middle, below the bar's upper edge
    final cx = s.width / 2, dx = sqrt((n + e) * (n + e) - (e - cy) * (e - cy));
    final tx = n * dx / (n + e), ty = top + cy + n * (e - cy) / (n + e);
    return Path()
      ..moveTo(0, s.height)
      ..lineTo(0, top + r)
      ..arcToPoint(const Offset(r, top), radius: const Radius.circular(r))
      ..lineTo(cx - dx, top)
      ..arcToPoint(Offset(cx - tx, ty), radius: const Radius.circular(e))
      ..arcToPoint(Offset(cx + tx, ty), radius: const Radius.circular(n), clockwise: false)
      ..arcToPoint(Offset(cx + dx, top), radius: const Radius.circular(e))
      ..lineTo(s.width - r, top)
      ..arcToPoint(Offset(s.width, top + r), radius: const Radius.circular(r))
      ..lineTo(s.width, s.height)
      ..close();
  }

  @override
  void paint(Canvas c, Size s) {
    final p = shape(s);
    c.drawPath(p.shift(const Offset(0, -3)), Paint()..color = shadow..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12));
    c.drawPath(p, Paint()..color = fill);
    c.drawPath(p, Paint()..color = line..style = PaintingStyle.stroke..strokeWidth = 1);
  }

  /// only the bar itself takes touches: beside the button, above the bar, the page is still there
  @override
  bool hitTest(Offset position) => position.dy > NavBar.rise;

  @override
  bool shouldRepaint(_BarShape o) => o.fill != fill || o.line != line || o.shadow != shadow;
}

/// the icons of the open tab are filled; `BG` is the bar's colour, for the marks inside them
const _filled = {
  'feed': '<rect x="3.5" y="4" width="17" height="16" rx="4" fill="currentColor" stroke="currentColor"/><path d="M7.5 8.5h4M7.5 12h9M7.5 15.5h6" fill="none" stroke="BG"/>',
  'shop': '<g fill="currentColor" stroke="currentColor"><path d="M4 9l1.5-5h13L20 9a2.7 2.7 0 0 1-1.5 2.4V20h-13v-8.6A2.7 2.7 0 0 1 4 9z"/></g><path d="M5.6 12.1a3 3 0 0 0 3.7-1.5 3 3 0 0 0 5.4 0 3 3 0 0 0 3.7 1.5" fill="none" stroke="BG" stroke-width="1.5"/><path d="M10 21v-4.8h4V21z" fill="BG"/>',
  'qr': '<g fill="currentColor" stroke="currentColor"><rect x="4" y="4" width="6" height="6" rx="1"/><rect x="14" y="4" width="6" height="6" rx="1"/><rect x="4" y="14" width="6" height="6" rx="1"/><path d="M14 14h2.5v2.5H14zM17.5 17.5H20V20h-2.5z"/><path d="M14 20h1M20 14v1"/></g><path d="M7 6.99v.02M17 6.99v.02M7 16.99v.02" stroke="BG" stroke-width="2.4" stroke-linecap="round"/>',
  'clinic': '<path d="M4 20.5V9.5L12 4l8 5.5v11z" fill="currentColor" stroke="currentColor"/><path d="M12 10v6.5M8.75 13.25h6.5" stroke="BG"/>',
  'adopt': '<path d="M12 20s-7-4.4-7-10a4 4 0 0 1 7-2.6A4 4 0 0 1 19 10c0 5.6-7 10-7 10z" fill="currentColor" stroke="currentColor"/><path d="M9.2 11.9l2 2 3.7-3.9" fill="none" stroke="BG"/>',
  'chat': '<path d="M12 4.5c-4.7 0-8.5 3-8.5 7 0 2.1 1.1 4 2.8 5.3L5.5 20.5l4-1.9c.8.15 1.6.2 2.5.2 4.7 0 8.5-3.1 8.5-7.3s-3.8-7-8.5-7z" fill="currentColor" stroke="currentColor"/><path d="M8.2 11.6h.01M12 11.6h.01M15.8 11.6h.01" stroke="BG" stroke-width="2.4"/>',
  'home': '<path d="M4 11l8-7 8 7v8a1 1 0 0 1-1 1h-4v-6h-6v6H5a1 1 0 0 1-1-1z" fill="currentColor" stroke="currentColor"/>',
};

class _NavIcon extends StatelessWidget {
  const _NavIcon(this.name, {required this.on, required this.size, required this.color, required this.back});
  final String name;
  final bool on;
  final double size;
  final Color color, back;
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 320),
        transitionBuilder: (c, a) => FadeTransition(opacity: a.drive(CurveTween(curve: const Interval(0, .6))), child: ScaleTransition(scale: Tween(begin: .7, end: 1.0).chain(CurveTween(curve: Z.spring)).animate(a), child: c)),
        child: on
            ? SvgArt('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">${_filled[name]!.replaceAll('currentColor', colorHex(color)).replaceAll('BG', colorHex(back))}</svg>', key: ValueKey('on$color'), width: size, height: size)
            : Ico(name, key: ValueKey('off$color'), size: size, color: color),
      );
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.icon, required this.text, required this.label, required this.on, required this.onTap});
  final String icon, text, label;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: on,
        label: label,
        excludeSemantics: true,
        onTap: onTap,
        child: Press(
          onTap: onTap,
          scale: .92,
          child: ColoredBox(
            color: Colors.transparent, // the whole cell takes the touch
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              _NavIcon(icon, on: on, size: 24, color: Z.pine, back: Z.bar),
              const SizedBox(height: 4),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 2.5), child: FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1, style: Z.ui(size: 11, weight: on ? FontWeight.w800 : FontWeight.w600, color: on ? Z.pine : Z.muted, height: 1.2)))),
            ]),
          ),
        ),
      );
}

const _alarm = Color(0xFFE5202B);

/// a round button above the bottom bar: the chats, or my organisation. It hops when its number grows;
/// with [glow] it turns red and shines until it is opened
class FloatBtn extends StatefulWidget {
  const FloatBtn({super.key, required this.show, required this.icon, required this.label, required this.count, required this.onTap, this.glow = false, this.badgeRight = false});
  final bool show, glow, badgeRight;
  final String icon, label;
  final int count;
  final VoidCallback onTap;
  @override
  State<FloatBtn> createState() => _FloatBtnState();
}

class _FloatBtnState extends State<FloatBtn> with TickerProviderStateMixin {
  late final hop = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  late final shine = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shine();
  }

  @override
  void didUpdateWidget(FloatBtn o) {
    super.didUpdateWidget(o);
    if (widget.count > o.count || (widget.glow && !o.glow)) hop.forward(from: 0);
    _shine();
  }

  void _shine() {
    if (!widget.glow || !widget.show) {
      shine.stop();
    } else if (MediaQuery.disableAnimationsOf(context)) {
      shine.value = 1; // a steady light for those who turned movement off
    } else if (!shine.isAnimating) {
      shine.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    hop.dispose();
    shine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.count, fill = widget.glow ? _alarm : Z.chatFill;
    final d = MediaQuery.sizeOf(context).width < 360 ? 52.0 : 60.0; // the smallest phones have less page to cover
    return IgnorePointer(
      ignoring: !widget.show,
      child: ExcludeSemantics(
        excluding: !widget.show,
        child: AnimatedScale(
          scale: widget.show ? 1 : 0,
          duration: Duration(milliseconds: widget.show ? 420 : 180),
          curve: widget.show ? Z.spring : Curves.easeIn,
          child: Semantics(
            button: true,
            label: widget.label,
            excludeSemantics: true,
            onTap: widget.onTap,
            child: Press(
              onTap: widget.onTap,
              scale: .9,
              child: AnimatedBuilder(
                animation: hop,
                builder: (_, child) => Transform.translate(offset: Offset(0, -(sin(hop.value * pi * 3)).abs() * 12 * (1 - hop.value)), child: child),
                child: Stack(clipBehavior: Clip.none, children: [
                  if (widget.glow)
                    Positioned.fill(
                      child: AnimatedBuilder(
                        animation: shine,
                        builder: (_, _) => DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            boxShadow: [BoxShadow(color: _alarm.withValues(alpha: .35 + .45 * shine.value), blurRadius: 14 + 14 * shine.value, spreadRadius: 2 + 7 * shine.value)],
                          ),
                        ),
                      ),
                    ),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    width: d, height: d,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: fill,
                      border: Border.all(color: Colors.white, width: 3), // keeps it apart from the coloured boxes that pass under it
                      boxShadow: const [BoxShadow(color: Color(0x4D070F36), blurRadius: 16, offset: Offset(0, 6))],
                    ),
                    alignment: Alignment.center,
                    child: _NavIcon(widget.icon, on: true, size: d * .48, color: Colors.white, back: fill),
                  ),
                  if (n > 0)
                    Positioned(
                      left: widget.badgeRight ? null : -5, right: widget.badgeRight ? -5 : null, top: -5,
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 24), height: 24, padding: const EdgeInsets.symmetric(horizontal: 6),
                        // on the red button the number is red on white
                        decoration: BoxDecoration(color: widget.glow ? Colors.white : _alarm, borderRadius: BorderRadius.circular(12), border: Border.all(color: widget.glow ? _alarm : Colors.white, width: 2)),
                        alignment: Alignment.center,
                        child: Text(n > 9 ? '9+' : '$n', style: Z.ui(size: 12, weight: FontWeight.w800, color: widget.glow ? _alarm : Colors.white, height: 1)),
                      ),
                    ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeBtn extends StatefulWidget {

  const _HomeBtn({required this.on, required this.onTap});
  final bool on;
  final VoidCallback onTap;
  @override
  State<_HomeBtn> createState() => _HomeBtnState();
}

class _HomeBtnState extends State<_HomeBtn> with SingleTickerProviderStateMixin {
  late final hop = AnimationController(vsync: this, duration: const Duration(milliseconds: 550));
  @override
  void didUpdateWidget(_HomeBtn o) {
    super.didUpdateWidget(o);
    if (widget.on && !o.on) hop.forward(from: 0);
  }

  @override
  void dispose() {
    hop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: widget.on,
        label: 'Нүүр: миний тэжээвэр амьтад',
        child: Press(
          onTap: widget.onTap,
          scale: .9,
          child: Container(
            width: NavBar.button, height: NavBar.button,
            decoration: const BoxDecoration(shape: BoxShape.circle, color: Z.chatFill, boxShadow: [BoxShadow(color: Color(0x33564CD6), blurRadius: 9, offset: Offset(0, 4))]),
            alignment: Alignment.center,
            child: AnimatedBuilder(
              animation: hop,
              builder: (_, child) => Transform.translate(offset: Offset(0, -sin(hop.value * pi) * 6), child: child),
              child: _NavIcon('home', on: widget.on, size: 29, color: Colors.white, back: Z.chatFill),
            ),
          ),
        ),
      );
}

/// the open header at the top of every tab: a small line, a big title, and buttons on the right
class TabHeader extends StatelessWidget {
  const TabHeader({super.key, this.hi = '', required this.title, this.trailing, this.bottom, this.padBottom = 6});
  final String hi, title;
  final Widget? trailing, bottom;
  final double padBottom;
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 18, 20, padBottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (hi.isNotEmpty) Text(hi, style: Z.ui(size: 13.5, weight: FontWeight.w600, color: Z.muted)),
                if (hi.isNotEmpty) const SizedBox(height: 2),
                title.contains(" ") ? Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: Z.ui(size: 30, weight: FontWeight.w800, color: Z.pine, spacing: -1, height: 1.12)) : FittedBox(fit: BoxFit.scaleDown, child: Text(title, maxLines: 1, style: Z.ui(size: 30, weight: FontWeight.w800, color: Z.pine, spacing: -1, height: 1.12))),
              ]),
            ),
            if (trailing != null) ...[const SizedBox(width: 10), trailing!],
          ]),
          ?bottom,
        ]),
      );
}

/// the bell: number of unread notes; it rings when a new one arrives
class BellBtn extends StatefulWidget {
  const BellBtn({super.key, this.size = 42});
  final double size;
  @override
  State<BellBtn> createState() => _BellBtnState();
}

class _BellBtnState extends State<BellBtn> with SingleTickerProviderStateMixin {
  late final ring = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  void Function()? prev;
  @override
  void initState() {
    super.initState();
    prev = st.onBellRing;
    st.onBellRing = () {
      if (mounted) ring.forward(from: 0);
    };
  }

  @override
  void dispose() {
    ring.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CircleBtn(
        icon: 'bell',
        size: widget.size,
        label: 'Мэдэгдэл',
        badge: st.unread,
        onTap: openNotes,
        child: AnimatedBuilder(
          animation: ring,
          builder: (_, child) => Transform.rotate(angle: sin(ring.value * pi * 6) * .35 * (1 - ring.value), alignment: Alignment.topCenter, child: child),
          child: Ico('bell', size: 20, color: Z.pine),
        ),
      );
}

/// the round profile button: the user's photo, or a person icon
class MeBtn extends StatelessWidget {
  const MeBtn({super.key, this.size = 42});
  final double size;
  @override
  Widget build(BuildContext context) {
    final ph = st.user?.photo ?? '';
    return CircleBtn(
      icon: 'user',
      size: size,
      label: 'Профайл',
      onTap: () => sheetMode == 'profile' ? closeSheet() : openProfile(),
      child: ph.isNotEmpty ? ClipOval(child: SizedBox(width: size, height: size, child: netOrData(ph))) : null,
    );
  }
}

/// a scrolling tab body that leaves room for the bottom bar; [head] stays in its place above it,
/// and [stay] stays under [head] while the rest slides over it
class TabScroll extends StatefulWidget {
  const TabScroll({super.key, required this.tab, required this.children, this.onRefresh, this.head, this.stay});
  final String tab;
  final Widget? head;
  final List<Widget>? stay;
  final List<Widget> children;
  final Future<void> Function()? onRefresh;
  @override
  State<TabScroll> createState() => _TabScrollState();
}

class _TabScrollState extends State<TabScroll> {
  late final link = StayLink(tabScroll[widget.tab]!);

  Widget _mid(Widget c) => Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: c));

  @override
  Widget build(BuildContext context) {
    final head = widget.head, stay = widget.stay, onRefresh = widget.onRefresh;
    final end = EdgeInsets.only(bottom: 154 + MediaQuery.of(context).padding.bottom);
    const physics = AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics());
    final rows = [for (final c in widget.children) _mid(c)];
    final list = stay == null
        ? ListView(controller: tabScroll[widget.tab], padding: end, physics: physics, children: rows)
        : LayoutBuilder(
            builder: (_, box) {
              link.room = box.maxHeight - NavBar.height - MediaQuery.paddingOf(context).bottom; // what the bottom bar leaves
              return CustomScrollView(
                controller: tabScroll[widget.tab],
                physics: physics,
                paintOrder: SliverPaintOrder.lastIsTop,
                slivers: [
                  SliverToBoxAdapter(child: Stay(link: link, child: _mid(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: stay)))),
                  StaySheet(link: link, sliver: SliverPadding(padding: end, sliver: SliverList.list(children: rows))),
                ],
              );
            },
          );
    final body = onRefresh == null ? list : RefreshIndicator(color: Z.pine, onRefresh: onRefresh, child: list);
    return head == null ? body : _FixedHead(head: head, from: stay == null ? null : () => link.end - 10, child: body);
  }
}

/// [head] above a scrolling page: it never moves, and what scrolls fades away under it
class _FixedHead extends StatefulWidget {
  const _FixedHead({required this.head, required this.child, this.from});
  final Widget head, child;
  final double Function()? from; // scrolled this far, the page reaches [head]
  @override
  State<_FixedHead> createState() => _FixedHeadState();
}

class _FixedHeadState extends State<_FixedHead> {
  bool away = false; // the page is scrolled down

  bool _see(ScrollMetrics m, int depth) {
    final now = m.pixels > max(1, widget.from?.call() ?? 1);
    if (depth == 0 && m.axis == Axis.vertical && now != away) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => away = now);
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: widget.head)),
        Expanded(
          child: Stack(children: [
            Positioned.fill(
              child: NotificationListener<ScrollMetricsNotification>(
                onNotification: (n) => _see(n.metrics, n.depth),
                child: NotificationListener<ScrollNotification>(onNotification: (n) => _see(n.metrics, n.depth), child: widget.child),
              ),
            ),
            Positioned(
              left: 0, right: 0, top: 0, height: 16,
              child: IgnorePointer(
                child: AnimatedOpacity(
                  opacity: away ? 1 : 0,
                  duration: const Duration(milliseconds: 160),
                  child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Z.mint, Z.mint.withValues(alpha: 0)]))),
                ),
              ),
            ),
          ]),
        ),
      ]);
}
