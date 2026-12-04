import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../icons.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'account.dart';
import 'adopt.dart';
import 'home.dart';
import 'qr.dart';
import 'shop.dart';
import 'vets.dart';

/// one scroll controller per tab, so tapping the tab you are on scrolls it back to the top
final tabScroll = {for (final t in Store.tabs) t: ScrollController()};

/// the signed-in app: the five tabs and the bottom bar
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
      'shop' => ShopTab(key: ValueKey('shop')),
      'qr' => QrTab(key: ValueKey('qr')),
      'vets' => VetsTab(key: ValueKey('vets')),
      'adopt' => AdoptTab(key: ValueKey('adopt')),
      _ => HomeTab(key: ValueKey('home')),
    };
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
      Positioned(left: 0, right: 0, bottom: 0, child: NavBar()),
    ]);
  }
}

/// the dark green bottom bar with the big orange Home button in the middle
class NavBar extends StatelessWidget {
  const NavBar({super.key});
  static const items = [('shop', 'shop', 'Дэлгүүр'), ('qr', 'qr', 'QR хүзүүвч'), ('home', 'home', 'Нүүр'), ('vets', 'clinic', 'Малын эмнэлэг, эмч'), ('adopt', 'adopt', 'Үрчлэлт')];

  void tap(String k) {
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
    final pad = MediaQuery.of(context).padding.bottom;
    final unseen = st.found.where((r) => r['seen'] != true).length;
    final i = Store.tabs.indexOf(st.tab);
    // positions: 50 + 4 + 50 + 4 + (6 + 68 + 6) + 4 + 50 + 4 + 50, inside 5px padding
    const xs = [0.0, 54.0, 0.0, 192.0, 246.0];
    return Padding(
      padding: EdgeInsets.only(bottom: 30 + pad),
      child: Center(
        child: Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(color: Z.pine, borderRadius: BorderRadius.circular(30), boxShadow: const [BoxShadow(color: Color(0x5906280A), blurRadius: 34, offset: Offset(0, 14))]),
          child: SizedBox(
            width: 296, height: 42,
            child: Stack(clipBehavior: Clip.none, children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 500),
                curve: Z.spring,
                left: i == 2 ? 123.0 : xs[i], top: 0,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 300),
                  opacity: i == 2 ? 0 : 1,
                  child: Container(width: 50, height: 42, decoration: BoxDecoration(color: Z.leaf, borderRadius: BorderRadius.circular(21))),
                ),
              ),
              Row(children: [
                for (var k = 0; k < items.length; k++) ...[
                  if (k > 0) const SizedBox(width: 4),
                  if (k == 2)
                    _HomeBtn(on: i == 2, onTap: () => tap('home'))
                  else
                    Semantics(
                      button: true,
                      selected: i == k,
                      label: items[k].$3,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => tap(items[k].$1),
                        child: SizedBox(
                          width: 50, height: 42,
                          child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                            TweenAnimationBuilder<Color?>(
                              tween: ColorTween(end: i == k ? Z.pine : const Color(0xFFCFEAC9)),
                              duration: const Duration(milliseconds: 300),
                              builder: (_, c, _) => Ico(items[k].$2, size: 22, color: c),
                            ),
                            if (k == 1)
                              Positioned(
                                top: 3, right: 7,
                                child: AnimatedScale(
                                  scale: unseen > 0 ? 1 : 0,
                                  duration: const Duration(milliseconds: 400),
                                  curve: Z.spring,
                                  child: Container(
                                    constraints: const BoxConstraints(minWidth: 16), height: 16, padding: const EdgeInsets.symmetric(horizontal: 3),
                                    decoration: BoxDecoration(color: Z.orange, borderRadius: BorderRadius.circular(8)),
                                    alignment: Alignment.center,
                                    child: Text('$unseen', style: Z.ui(size: 10, weight: FontWeight.w800, color: Colors.white, height: 1)),
                                  ),
                                ),
                              ),
                          ]),
                        ),
                      ),
                    ),
                ],
              ]),
            ]),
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
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: SizedBox(
            width: 68, height: 42,
            child: OverflowBox(
              maxHeight: 68,
              child: Press(
                onTap: widget.onTap,
                scale: .9,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 400),
                  width: 68, height: 68,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(begin: Alignment(-.6, -1), end: Alignment(.6, 1), colors: [Color(0xFFFF8A3D), Z.orange, Color(0xFFD9570A)], stops: [0, .6, 1]),
                    border: Border.all(color: widget.on ? Z.leaf : Colors.transparent, width: 3),
                    boxShadow: const [BoxShadow(color: Z.pine, spreadRadius: 4), BoxShadow(color: Color(0x59000000), blurRadius: 18, offset: Offset(0, 8))],
                  ),
                  alignment: Alignment.center,
                  child: AnimatedBuilder(
                    animation: hop,
                    builder: (_, child) => Transform.translate(offset: Offset(0, -sin(hop.value * pi) * 6), child: child),
                    child: const Ico('home', size: 33, color: Colors.white),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

/// the light green block at the top of every tab
class TabHeader extends StatelessWidget {
  const TabHeader({super.key, this.hi = '', required this.title, this.trailing, this.bottom, this.padBottom = 24});
  final String hi, title;
  final Widget? trailing, bottom;
  final double padBottom;
  @override
  Widget build(BuildContext context) => Container(
        decoration: const BoxDecoration(color: Z.leaf, borderRadius: BorderRadius.vertical(bottom: Radius.circular(34))),
        padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 14, 20, padBottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (hi.isNotEmpty) Text(hi.toUpperCase(), style: Z.ui(size: 13, weight: FontWeight.w700, color: Z.pine.withValues(alpha: .75), spacing: .5)),
                if (hi.isNotEmpty) const SizedBox(height: 4),
                Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: Z.ui(size: 25, weight: FontWeight.w700, color: Z.pine, spacing: -.5, height: 1.15)),
              ]),
            ),
            ?trailing,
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
          child: const Ico('bell', size: 20, color: Z.pine),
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

/// a scrolling tab body that leaves room for the bottom bar
class TabScroll extends StatelessWidget {
  const TabScroll({super.key, required this.tab, required this.children, this.onRefresh});
  final String tab;
  final List<Widget> children;
  final Future<void> Function()? onRefresh;
  @override
  Widget build(BuildContext context) {
    final list = ListView(
      controller: tabScroll[tab],
      padding: EdgeInsets.only(bottom: 130 + MediaQuery.of(context).padding.bottom),
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      children: [
        for (final c in children) Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: c)),
      ],
    );
    return onRefresh == null ? list : RefreshIndicator(color: Z.pine, onRefresh: onRefresh!, child: list);
  }
}
