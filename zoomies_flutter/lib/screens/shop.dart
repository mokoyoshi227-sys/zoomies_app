import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../art.dart';
import '../config.dart';
import '../icons.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'map.dart';
import 'shell.dart';

/* ---------- the shop tab ---------- */
final _chipsScroll = ScrollController();
final _arrivalsKey = GlobalKey();

void scrollToProducts() => Future.delayed(const Duration(milliseconds: 450), () {
      final c = _arrivalsKey.currentContext;
      if (c != null && c.mounted) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 600), curve: Z.ease, alignment: .02);
    });

List<Product> visibleProducts() {
  if (st.filter != 'all') return st.products.where((p) => p.pets.contains(st.filter)).toList();
  final mine = st.products.where((p) => p.pets.any(st.pets.contains)).toList();
  return mine.isNotEmpty ? mine : st.products;
}

class ShopTab extends StatelessWidget {
  const ShopTab({super.key});
  @override
  Widget build(BuildContext context) {
    final t = st.cartTotals();
    final list = st.featFirst(visibleProducts());
    final names = st.profiles.map((p) => p.name).where((n) => n.isNotEmpty).take(3).toList();
    final addr = st.user?.address ?? '';
    final mine = st.petTypes.where((p) => st.pets.contains(p.k)).toList(), rest = st.petTypes.where((p) => !st.pets.contains(p.k)).toList();
    return TabScroll(tab: 'shop', onRefresh: st.refreshCatalog, children: [
      // open header: where it goes, the cart and the bell; a big title; the search pill
      Padding(
        padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 16, 20, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: Press(
                onTap: () => openLoc(),
                scale: .97,
                child: Row(children: [
                  Container(width: 46, height: 46, decoration: BoxDecoration(color: Z.card, shape: BoxShape.circle, border: Border.all(color: Z.line)), alignment: Alignment.center, child: Ico('pin', size: 20, color: Z.pine)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Хүргүүлэх хаяг', style: Z.ui(size: 12, weight: FontWeight.w600, color: Z.muted)),
                      Text(addr.isNotEmpty ? addr : 'Хаягаа оруулна уу', maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 14.5, weight: FontWeight.w800, color: Z.pine)),
                    ]),
                  ),
                ]),
              ),
            ),
            const SizedBox(width: 8),
            CartBtn(key: cartBtnKey, count: t.count),
            const SizedBox(width: 8),
            BellBtn(size: 46),
          ]),
          const SizedBox(height: 20),
          if (names.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(children: [
                Ico('paw', size: 14, color: Z.muted),
                const SizedBox(width: 4),
                Expanded(child: Text(names.join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 13, weight: FontWeight.w700, color: Z.muted))),
              ]),
            ),
          Text('Хайртай амьтандаа\nхэрэгтэй бүхнийг нь', style: Z.ui(size: 30, weight: FontWeight.w800, color: Z.pine, spacing: -1.2, height: 1.1)),
          const SizedBox(height: 16),
          Semantics(
            button: true,
            label: 'Хайх',
            child: Press(
              onTap: openSearch,
              scale: .98,
              child: Row(children: [
                Expanded(
                  child: Container(
                    height: 54,
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(27), border: Border.all(color: Z.line)),
                    child: Row(children: [
                      Ico('search', size: 19, color: Z.muted),
                      const SizedBox(width: 10),
                      Expanded(child: Text('Хоол, тоглоом, хэрэгсэл хайх…', maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 14.5, color: Z.muted))),
                    ]),
                  ),
                ),
                const SizedBox(width: 10),
                Container(width: 54, height: 54, decoration: BoxDecoration(color: Z.dark ? Z.lime : Z.navy, shape: BoxShape.circle), alignment: Alignment.center, child: Ico('search', size: 21, color: Z.dark ? Z.navy : Z.lime)),
              ]),
            ),
          ),
        ]),
      ),
      // bonus stars: a dark banner with a lime call to action
      Container(
        margin: const EdgeInsets.fromLTRB(16, 22, 16, 0),
        padding: const EdgeInsets.fromLTRB(20, 18, 16, 18),
        decoration: BoxDecoration(color: Z.bar, borderRadius: BorderRadius.circular(28)),
        clipBehavior: Clip.antiAlias,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned(right: -40, top: -50, child: Container(width: 150, height: 150, decoration: BoxDecoration(color: Z.blue.withValues(alpha: .22), shape: BoxShape.circle))),
          Positioned(right: 40, bottom: -70, child: Container(width: 110, height: 110, decoration: BoxDecoration(color: (Z.dark ? Z.blue : Z.lime).withValues(alpha: .14), shape: BoxShape.circle))),
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Бонус од', style: Z.ui(size: 13, weight: FontWeight.w700, color: Z.lime)),
                const SizedBox(height: 2),
                Text('Танд ${st.points} од байна', style: Z.ui(size: 22, weight: FontWeight.w800, color: Colors.white, spacing: -.6)),
                const SizedBox(height: 2),
                Text('10 од = 10,000₮ хөнгөлөлт', style: Z.ui(size: 12.5, color: Colors.white.withValues(alpha: .7))),
                const SizedBox(height: 12),
                Press(
                  onTap: () => toast('Танд ${st.points} бонус од байна. 10 од = 10,000₮ хөнгөлөлт.'),
                  child: Container(
                    height: 38,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(color: Z.lime, borderRadius: BorderRadius.circular(19)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text('Үзэх', style: Z.ui(size: 13, weight: FontWeight.w800, color: Z.navy)),
                      const SizedBox(width: 6),
                      RotatedBox(quarterTurns: 2, child: Ico('back', size: 16, color: Z.navy)),
                    ]),
                  ),
                ),
              ]),
            ),
            Container(width: 74, height: 74, decoration: const BoxDecoration(color: Z.lime, shape: BoxShape.circle), alignment: Alignment.center, child: const Ico('star', size: 38)),
          ]),
        ]),
      ),
      _SecRow('Ангилал', link: 'Бүгдийг үзэх', onLink: openCats),
      // categories as round buttons with a name under each
      SizedBox(
        height: 98,
        child: ListView(
          controller: _chipsScroll,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          children: [
            _CatCircle(label: 'Бүгд', on: st.filter == 'all', onTap: () => _filter('all'), child: Ico('pawF', size: 26, color: Z.pine)),
            for (final p in [...mine, ...rest]) _CatCircle(label: p.n, on: st.filter == p.k, dim: !st.pets.contains(p.k), onTap: () => _filter(p.k), child: Padding(padding: const EdgeInsets.all(9), child: PetTypePic(p.k))),
          ],
        ),
      ),
      _SecRow('Бүтээгдэхүүнүүд', key: _arrivalsKey),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: LayoutBuilder(builder: (context, c) {
          final w = (c.maxWidth - 10) / 2;
          return Wrap(spacing: 10, runSpacing: 10, children: [
            for (var i = 0; i < list.length; i++)
              // odd count: the last card spans both columns so nothing sits alone
              SizedBox(width: list.length.isOdd && i == list.length - 1 ? c.maxWidth : w, child: ProductCard(list[i], i: i, key: ValueKey('${st.filter}-${list[i].id}'))),
          ]);
        }),
      ),
    ]);
  }

  void _filter(String f) {
    st.filter = f;
    st.changed();
  }
}

class _SecRow extends StatelessWidget {
  const _SecRow(this.title, {super.key, this.link, this.onLink});
  final String title;
  final String? link;
  final VoidCallback? onLink;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 16, 12),
        child: Row(children: [
          Expanded(child: Text(title, style: Z.h())),
          if (link != null) TextLink('', bold: link!, onTap: onLink!),
        ]),
      );
}

/// the cart button with its count; it bounces when something is added
/// the cart button in the Shop header: where added products fly to
final cartBtnKey = GlobalKey();

/// Adds [qty] of [p] to the cart. The product's picture lifts off at [from] (a widget's spot on screen),
/// arcs up and into the cart button while it shrinks and turns, and the item joins the cart as it lands,
/// so the badge bumps right then. Without a cart button on screen (or with reduced motion) it is added at once.
void flyToCart(BuildContext? from, Product p, int qty, {double size = 92}) {
  final ov = navKey.currentState?.overlay;
  final src = from != null && from.mounted ? from.findRenderObject() : null;
  final dst = cartBtnKey.currentContext?.findRenderObject();
  final host = ov?.context.findRenderObject();
  final still = from != null && from.mounted && MediaQuery.disableAnimationsOf(from);
  if (ov == null || still || src is! RenderBox || !src.attached || dst is! RenderBox || !dst.attached || host is! RenderBox) {
    st.addToCart(p.id, qty);
    return;
  }
  final a = host.globalToLocal(src.localToGlobal(src.size.center(Offset.zero)));
  var b = host.globalToLocal(dst.localToGlobal(dst.size.center(Offset.zero)));
  // the header (and its cart button) may have scrolled away: then it flies to the top corner where the button sits
  b = Offset(b.dx, max(b.dy, MediaQuery.paddingOf(from!).top + 24));
  late final OverlayEntry e;
  e = OverlayEntry(
    builder: (_) => _Flyer(p: p, from: a, to: b, size: size, onDone: () {
      e.remove();
      st.addToCart(p.id, qty);
    }),
  );
  ov.insert(e);
}

class _Flyer extends StatefulWidget {
  const _Flyer({required this.p, required this.from, required this.to, required this.size, required this.onDone});
  final Product p;
  final Offset from, to;
  final double size;
  final VoidCallback onDone;
  @override
  State<_Flyer> createState() => _FlyerState();
}

class _FlyerState extends State<_Flyer> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(milliseconds: 720))..forward().whenComplete(widget.onDone);
  late final t = CurvedAnimation(parent: c, curve: const Cubic(.45, 0, .4, 1));

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: t,
        builder: (_, child) {
          final v = t.value, a = widget.from, b = widget.to;
          // a curve that rises first, then drops into the button
          final lift = Offset(0, -min(140.0, 60 + (a - b).distance * .25));
          final ctrl = Offset.lerp(a, b, .4)! + lift;
          final pos = a * ((1 - v) * (1 - v)) + ctrl * (2 * v * (1 - v)) + b * (v * v);
          final scale = v < .45 ? 1 - .35 * (v / .45) : .65 - .53 * ((v - .45) / .55);
          final turn = (v < .45 ? -12 * (v / .45) : -12 + 22 * ((v - .45) / .55)) * pi / 180;
          final fade = v < .45 ? 1.0 : 1 - .6 * ((v - .45) / .55);
          return Positioned(
            left: pos.dx - widget.size / 2,
            top: pos.dy - widget.size / 2,
            child: IgnorePointer(child: Opacity(opacity: fade, child: Transform.rotate(angle: turn, child: Transform.scale(scale: scale, child: child)))),
          );
        },
        child: SizedBox(width: widget.size, height: widget.size, child: ProductPic(widget.p, size: widget.size)),
      );
}

class CartBtn extends StatefulWidget {
  const CartBtn({super.key, required this.count});
  final int count;
  @override
  State<CartBtn> createState() => _CartBtnState();
}

class _CartBtnState extends State<CartBtn> with SingleTickerProviderStateMixin {
  late final bump = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
  @override
  void didUpdateWidget(CartBtn o) {
    super.didUpdateWidget(o);
    if (widget.count > o.count) bump.forward(from: 0);
  }

  @override
  void dispose() {
    bump.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: bump,
        builder: (_, child) => Transform.scale(scale: 1 + sin(bump.value * pi) * .18, child: child),
        child: CircleBtn(icon: 'cart', size: 46, label: 'Сагс', badge: widget.count, onTap: openCart),
      );
}

/// a category as a round button with its name under it; the chosen one is lime with a dark ring
class _CatCircle extends StatelessWidget {
  const _CatCircle({required this.label, required this.on, required this.onTap, required this.child, this.dim = false});
  final String label;
  final bool on, dim;
  final VoidCallback onTap;
  final Widget child;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: on,
        label: label,
        child: Press(
          onTap: onTap,
          scale: .92,
          child: Opacity(
            opacity: dim && !on ? .6 : 1,
            child: SizedBox(
              width: 76,
              child: Column(children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: 62, height: 62,
                  decoration: BoxDecoration(
                    color: on ? Z.lime : Z.card,
                    shape: BoxShape.circle,
                    border: Border.all(color: on ? Z.pine : Z.line, width: on ? 2 : 1),
                  ),
                  clipBehavior: Clip.antiAlias,
                  alignment: Alignment.center,
                  child: child,
                ),
                const SizedBox(height: 6),
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 12, weight: on ? FontWeight.w800 : FontWeight.w600, color: on ? Z.pine : Z.muted)),
              ]),
            ),
          ),
        ),
      );
}

/// a product tile (shop grid, the pet page's picks)
class ProductCard extends StatelessWidget {
  const ProductCard(this.p, {super.key, this.i = 0});
  final Product p;
  final int i;
  @override
  Widget build(BuildContext context) {
    final feat = st.featOn(p);
    return Rise(
      delay: min(i, 10) * 55,
      child: Semantics(
        button: true,
        label: '${p.n}, ${fmt(p.price)}${feat ? ', онцлох' : ''}',
        child: Press(
          onTap: () => openProduct(p.id),
          scale: .97,
          // white card; the picture sits on a pastel panel (lime and periwinkle in a checker)
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(26), border: feat ? Border.all(color: Z.orange.withValues(alpha: .55), width: 2) : null),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Builder(builder: (pic) => Container(
                height: 116,
                decoration: BoxDecoration(color: (i ~/ 2 + i % 2).isEven ? Z.limeSoft : Z.blueSoft, borderRadius: BorderRadius.circular(20)),
                child: Stack(children: [
                  Center(child: ProductPic(p, size: 92)),
                  if (feat)
                    const Positioned(left: 8, top: 8, child: FeatPill())
                  else if (p.isNew)
                    Positioned(
                      left: 8, top: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: Z.navy, borderRadius: BorderRadius.circular(8)),
                        child: Text('ШИНЭ', style: Z.ui(size: 10, weight: FontWeight.w800, color: Z.lime, spacing: .6)),
                      ),
                    ),
                  Positioned(
                    right: 8, bottom: 8,
                    child: Semantics(
                      button: true,
                      label: '${p.n} сагсанд нэмэх',
                      child: Press(
                        scale: .85,
                        onTap: () {
                          if (p.id == tagId) return openProduct(tagId);
                          flyToCart(pic, p, 1);
                          HapticFeedback.lightImpact();
                          toast('${p.n} сагсанд нэмэгдлээ.');
                        },
                        child: Container(width: 34, height: 34, decoration: BoxDecoration(color: Z.pine, shape: BoxShape.circle), alignment: Alignment.center, child: Ico('plus', size: 18, color: Z.onPine)),
                      ),
                    ),
                  ),
                ]),
              )),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 10, 6, 4),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(height: 34, child: Text(p.n, maxLines: 2, overflow: TextOverflow.ellipsis, style: Z.ui(size: 13, weight: FontWeight.w700, color: Z.pine, height: 1.3))),
                  const SizedBox(height: 4),
                  Text(fmt(p.price), style: Z.ui(size: 18, weight: FontWeight.w800, spacing: -.5)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/* ---------- product page ---------- */
void openProduct(String id, {String? pet}) {
  final p = st.prodBy(id);
  if (p == null) return toast('Энэ бараа одоо худалдаанд байхгүй байна.');
  openSheet('product', (_) => _ProductSheet(p: p, pet: pet));
}

class _ProductSheet extends StatefulWidget {
  const _ProductSheet({required this.p, this.pet});
  final Product p;
  final String? pet;
  @override
  State<_ProductSheet> createState() => _ProductSheetState();
}

class _ProductSheetState extends State<_ProductSheet> with SingleTickerProviderStateMixin {
  int q = 1;
  late final isTag = widget.p.id == tagId;
  late final ready = isTag ? st.tagReady() : <Pet>[];
  late final Set<String> sel;
  late final float = AnimationController(vsync: this, duration: const Duration(milliseconds: 3600))..repeat(reverse: true);
  final stageKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    sel = {};
    if (isTag) {
      if (st.cart.containsKey(tagId)) sel.addAll(st.tagPets.where((x) => ready.any((r) => r.id == x)));
      final first = widget.pet ?? (ready.any((r) => r.id == st.cur) ? st.cur : ready.firstOrNull?.id);
      if (sel.isEmpty && first != null) sel.add(first);
      q = sel.length;
    }
  }

  @override
  void dispose() {
    float.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final rel = isTag ? <Product>[] : st.featFirst(st.products.where((x) => x.id != p.id && x.pets.any(p.pets.contains)).toList()).take(3).toList();
    final inCart = st.cart.containsKey(tagId);
    final btnText = isTag && q == 0 && inCart ? 'Сагснаас хасах' : (isTag && inCart ? 'Сагсыг шинэчлэх' : 'Сагсанд нэмэх');
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 6, 20, 22 + MediaQuery.of(context).padding.bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 6),
          child: Row(children: [
            CircleBtn(icon: 'back', label: 'Буцах', onTap: closeSheet),
            Expanded(child: Text('Дэлгэрэнгүй', textAlign: TextAlign.center, style: Z.h(size: 18))),
            CircleBtn(icon: 'share', label: 'Хуваалцах', onTap: () async {
              final text = '${p.n} · ${fmt(p.price)} — Zoomies';
              try {
                final r = await SharePlus.instance.share(ShareParams(text: '$text $publicApp', subject: p.n));
                if (r.status != ShareResultStatus.unavailable) return;
              } catch (_) {}
              toast(await copyText(text) ? 'Хуулагдлаа: $text' : text);
            }),
          ]),
        ),
        Text(p.n, style: Z.ui(size: 22, weight: FontWeight.w700, spacing: -.4, height: 1.25)),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final k in p.pets) _Pill(st.petBy(k).n),
          if (p.isNew) _Pill('Шинэ', color: Z.orangeDeep),
        ]),
        const SizedBox(height: 14),
        // the picture on a soft stage; up to three related products float around it
        Container(
          height: 210,
          decoration: BoxDecoration(color: Z.blueSoft, borderRadius: BorderRadius.circular(26)),
          clipBehavior: Clip.antiAlias,
          child: Stack(alignment: Alignment.center, children: [
            Container(width: 180, height: 180, decoration: BoxDecoration(color: Colors.white.withValues(alpha: .75), shape: BoxShape.circle)),
            AnimatedBuilder(
              animation: float,
              builder: (_, child) => Transform.translate(offset: Offset(0, -6 + 12 * Curves.easeInOut.transform(float.value)), child: child),
              child: SizedBox(key: stageKey, height: 170, width: 220, child: ProductPic(p)),
            ),
            for (var i = 0; i < rel.length; i++)
              Positioned(
                left: i == 0 ? 14 : null, right: i == 0 ? null : 14,
                top: i == 2 ? null : 14, bottom: i == 2 ? 14 : null,
                child: Semantics(
                  button: true,
                  label: rel[i].n,
                  child: Press(
                    onTap: () => openProduct(rel[i].id),
                    child: Container(width: 56, height: 56, padding: const EdgeInsets.all(6), decoration: BoxDecoration(color: Z.card, shape: BoxShape.circle, boxShadow: Z.soft(.12)), child: ProductPic(rel[i])),
                  ),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 14),
        if (!isTag)
          Row(children: [
            _Half(icon: 'minus', label: 'Хасах', left: true, onTap: () => setState(() => q = max(1, q - 1))),
            Expanded(
              child: Column(children: [
                AnimatedSwitcher(duration: const Duration(milliseconds: 250), transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c), child: Text('$q', key: ValueKey(q), style: Z.ui(size: 56, weight: FontWeight.w700, height: 1, spacing: -1.6))),
                Text('ширхэг', style: Z.ui(size: 12, weight: FontWeight.w700, color: Z.muted)),
              ]),
            ),
            _Half(icon: 'plus', label: 'Нэмэх', left: false, onTap: () => setState(() => q = min(20, q + 1))),
          ])
        else
          Container(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(24)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(ready.isEmpty ? 'QR код хараахан үүсээгүй байна' : 'Аль амьтанд?', style: Z.ui(size: 15, weight: FontWeight.w700, color: Z.pine)),
              const SizedBox(height: 4),
              Text(ready.isEmpty ? 'Тэжээвэр амьтнаа нэмээд интернэтэд холбогдоход QR код нь үүснэ. Дараа нь захиалах боломжтой.' : 'Сонгосон амьтан бүрт өөрийнх нь QR кодтой хүзүүвч хийнэ.', style: Z.ui(size: 12.5, color: Z.muted, height: 1.45)),
              if (ready.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final r in ready)
                    Press(
                      onTap: () => setState(() {
                        sel.contains(r.id) ? sel.remove(r.id) : sel.add(r.id);
                        q = sel.length;
                      }),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        height: 44,
                        padding: const EdgeInsets.fromLTRB(5, 0, 12, 0),
                        decoration: BoxDecoration(color: sel.contains(r.id) ? const Color(0x33899DFE) : Z.mint, borderRadius: BorderRadius.circular(22), border: Border.all(color: sel.contains(r.id) ? Z.orange : Colors.transparent, width: 2)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Container(width: 34, height: 34, decoration: BoxDecoration(color: Z.card, shape: BoxShape.circle), clipBehavior: Clip.antiAlias, child: PetPic(photo: r.photo, k: r.k, size: 34)),
                          const SizedBox(width: 8),
                          Text(r.name, style: Z.ui(size: 13.5, weight: FontWeight.w700, color: Z.pine)),
                          if (sel.contains(r.id)) ...[const SizedBox(width: 6), Container(width: 20, height: 20, decoration: const BoxDecoration(color: Z.orange, shape: BoxShape.circle), alignment: Alignment.center, child: Ico('check', size: 12, color: Z.navy))],
                        ]),
                      ),
                    ),
                ]),
              ],
            ]),
          ),
        const SizedBox(height: 10),
        Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 11),
            decoration: BoxDecoration(color: Z.lime, borderRadius: BorderRadius.circular(24)),
            child: Text(fmt(q * p.price), style: Z.ui(size: 20, weight: FontWeight.w800, color: Z.navy, spacing: -.4)),
          ),
        ),
        Padding(padding: const EdgeInsets.fromLTRB(4, 14, 4, 18), child: Text(p.d, textAlign: TextAlign.center, style: Z.ui(size: 14, color: Z.muted, height: 1.6))),
        ZButton(btnText, icon: isTag && q == 0 && inCart ? null : 'cart', height: 62, onTap: isTag && (ready.isEmpty || (q == 0 && !inCart))
            ? null
            : () {
                if (isTag) {
                  st.tagPets = sel.toList();
                  st.cart.remove(tagId);
                  if (q == 0) {
                    st.save();
                    closeSheet();
                    st.changed();
                    toast('QR хүзүүвчийг сагснаас хаслаа.');
                    return;
                  }
                }
                final from = stageKey.currentContext;
                flyToCart(from, p, q, size: 140); // measured before the sheet slides away
                closeSheet();
                HapticFeedback.lightImpact();
                toast('${p.n} сагсанд нэмэгдлээ.');
              }),
      ]),
    );
  }
}

class _Pill extends StatelessWidget {
  _Pill(this.text, {Color? color}) : color = color ?? Z.pine;
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(12)),
        child: Text(text, style: Z.ui(size: 12, weight: FontWeight.w700, color: color)),
      );
}

class _Half extends StatelessWidget {
  const _Half({required this.icon, required this.label, required this.left, required this.onTap});
  final String icon, label;
  final bool left;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: Press(
          onTap: onTap,
          scale: .9,
          child: Container(
            width: 76, height: 64,
            decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.horizontal(left: Radius.circular(left ? 32 : 16), right: Radius.circular(left ? 16 : 32))),
            alignment: Alignment.center,
            child: Ico(icon, size: 24, color: Z.pine),
          ),
        ),
      );
}

/* ---------- categories ---------- */
void openCats() => openSheet('cats', (_) {
      void pick(String f) {
        st.filter = f;
        closeSheet();
        st.changed();
        scrollToProducts();
      }

      Widget row(Widget pic, String name, int n, String f) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Press(
              onTap: () => pick(f),
              scale: .97,
              child: Container(
                padding: const EdgeInsets.fromLTRB(10, 8, 16, 8),
                decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(18)),
                child: Row(children: [
                  SizedBox(width: 48, height: 48, child: pic),
                  const SizedBox(width: 12),
                  Expanded(child: Text(name, style: Z.ui(size: 15, weight: FontWeight.w700, color: Z.pine))),
                  Text('$n бараа', style: Z.ui(size: 12.5, weight: FontWeight.w600, color: Z.muted)),
                ]),
              ),
            ),
          );
      return SheetBody(title: 'Ангилал', children: [
        row(SvgArt(pawSvg()), 'Танд зориулсан', st.products.where((p) => p.pets.any(st.pets.contains)).length, 'all'),
        for (final t in st.petTypes) row(PetTypePic(t.k), t.n, st.products.where((x) => x.pets.contains(t.k)).length, t.k),
      ]);
    });

/* ---------- search ---------- */
const _popular = ['Хоол', 'Аяга', 'Тоглоом', 'Элс', 'Өвс', 'Үр'];

void openSearch() => openSheet('search', (_) => const _Search());

class _Search extends StatefulWidget {
  const _Search();
  @override
  State<_Search> createState() => _SearchState();
}

class _SearchState extends State<_Search> {
  final q = TextEditingController();
  final focus = FocusNode();
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 420), () {
      if (mounted) focus.requestFocus();
    });
  }

  @override
  void dispose() {
    q.dispose();
    focus.dispose();
    super.dispose();
  }

  String text(Product p) => '${p.n} ${p.d} ${p.pets.map((k) => st.petBy(k).n).join(' ')}'.toLowerCase();

  Widget hl(String name, String s) {
    final i = name.toLowerCase().indexOf(s);
    final base = Z.ui(size: 13.5, weight: FontWeight.w600, height: 1.3);
    if (s.isEmpty || i < 0) return Text(name, style: base);
    return Text.rich(TextSpan(style: base, children: [
      TextSpan(text: name.substring(0, i)),
      TextSpan(text: name.substring(i, i + s.length), style: TextStyle(backgroundColor: Z.dark ? const Color(0x66899DFE) : const Color(0x66B2EB06), fontWeight: FontWeight.w800)),
      TextSpan(text: name.substring(i + s.length)),
    ]));
  }

  @override
  Widget build(BuildContext context) {
    final s = q.text.trim().toLowerCase();
    List<Product> hits;
    if (s.isEmpty) {
      hits = st.products.where((p) => p.pets.any(st.pets.contains)).take(4).toList();
    } else {
      int b(bool v) => v ? 1 : 0;
      hits = st.products.where((p) => text(p).contains(s)).toList()
        ..sort((a, c) {
          final n = b(c.n.toLowerCase().contains(s)) - b(a.n.toLowerCase().contains(s));
          return n != 0 ? n : b(c.pets.any(st.pets.contains)) - b(a.pets.any(st.pets.contains));
        });
    }
    return SheetBody(title: 'Хайлт', children: [
      Container(
        height: 54,
        padding: const EdgeInsets.only(left: 16, right: 6),
        decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(27)),
        child: Row(children: [
          Ico('search', size: 20, color: Z.muted),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: q,
              focusNode: focus,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.search,
              style: Z.ui(size: 15, weight: FontWeight.w600),
              decoration: InputDecoration(isDense: true, border: InputBorder.none, hintText: 'Хоол, аяга, тоглоом…', hintStyle: Z.ui(size: 15, color: Z.pine.withValues(alpha: .45))),
            ),
          ),
          if (s.isNotEmpty)
            IconButton(
              tooltip: 'Цэвэрлэх',
              onPressed: () => setState(() {
                q.clear();
                focus.requestFocus();
              }),
              icon: Ico('close', size: 18, color: Z.muted),
            ),
        ]),
      ),
      if (s.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            SizedBox(width: double.infinity, child: Text('ТҮГЭЭМЭЛ ХАЙЛТ', style: Z.lbl())),
            for (final w in _popular)
              ZChip(label: w, on: false, bg: Z.card, onTap: () => setState(() {
                    q.text = w;
                    q.selection = TextSelection.collapsed(offset: w.length);
                  })),
          ]),
        ),
      Padding(padding: const EdgeInsets.only(top: 18, bottom: 10), child: Text((s.isEmpty ? 'Танд санал болгох' : hits.isEmpty ? '' : '${hits.length} бараа олдлоо').toUpperCase(), style: Z.lbl())),
      if (s.isNotEmpty && hits.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Column(children: [
            Text('“${q.text.trim()}” олдсонгүй', style: Z.ui(size: 15, weight: FontWeight.w700, color: Z.pine)),
            const SizedBox(height: 4),
            Text('Өөр үгээр хайж үзээрэй. Жишээ: хоол, аяга, тоглоом.', textAlign: TextAlign.center, style: Z.ui(size: 13, color: Z.muted)),
          ]),
        ),
      for (var i = 0; i < hits.length; i++)
        Rise(
          key: ValueKey('$s${hits[i].id}'),
          delay: min(i, 8) * 30,
          child: CartRow(
            pic: ProductPic(hits[i]),
            title: hl(hits[i].n, s),
            price: fmt(hits[i].price),
            onTap: () => openProduct(hits[i].id),
            trailing: Semantics(
              button: true,
              label: '${hits[i].n} сагсанд нэмэх',
              child: Builder(builder: (btn) => Press(
                onTap: () {
                  if (hits[i].id == tagId) return openProduct(tagId);
                  flyToCart(btn, hits[i], 1, size: 56);
                  toast('${hits[i].n} сагсанд нэмэгдлээ.');
                },
                child: Container(width: 40, height: 40, decoration: BoxDecoration(color: Z.pine, shape: BoxShape.circle), alignment: Alignment.center, child: Ico('plus', size: 18, color: Z.onPine)),
              )),
            ),
          ),
        ),
    ]);
  }
}

class CartRow extends StatelessWidget {
  const CartRow({super.key, required this.pic, required this.title, required this.price, this.sub, this.trailing, this.onTap});
  final Widget pic, title;
  final String price;
  final String? sub;
  final Widget? trailing;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Press(
          onTap: onTap,
          scale: .98,
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
            decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(24)),
            child: Row(children: [
              Container(width: 62, height: 62, padding: const EdgeInsets.all(5), decoration: BoxDecoration(color: Z.mint, borderRadius: BorderRadius.circular(16)), child: pic),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  title,
                  if (sub != null) Text(sub!, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 12, weight: FontWeight.w600, color: Z.muted)),
                  Text(price, style: Z.ui(size: 15, weight: FontWeight.w800)),
                ]),
              ),
              ?trailing,
            ]),
          ),
        ),
      );
}

/* ---------- cart and checkout ---------- */
void openCart() {
  final u = st.user;
  if (u != null) {
    if (u.address.isNotEmpty) st.coAddr = u.address;
    if (u.addrLat != null) {
      st.coLat = u.addrLat;
      st.coLng = u.addrLng;
    }
    if (st.coPhone.isEmpty) st.coPhone = u.phone;
  }
  openSheet('cart', (_) => ListenableBuilder(listenable: st, builder: (_, _) => _Cart()));
}

class _Cart extends StatefulWidget {
  const _Cart();
  @override
  State<_Cart> createState() => _CartState();
}

class _CartState extends State<_Cart> {
  late final addr = TextEditingController(text: st.coAddr);
  late final phone = TextEditingController(text: fmtPhone(st.coPhone));
  String badF = '';
  int tries = 0;
  bool busy = false;

  Future<void> submit() async {
    void bad(String f) => setState(() {
          badF = f;
          tries++;
        });
    st.coAddr = (st.user?.address.isNotEmpty ?? false) ? st.user!.address : addr.text;
    st.coPhone = phone.text;
    if (st.coAddr.trim().length < 3) return bad('addr');
    if (!phoneOk(st.coPhone)) return bad('phone');
    if (!st.cloudOn) return toast('Захиалга өгөхийн тулд нэвтэрч, интернэтэд холбогдсон байх хэрэгтэй.');
    if (st.cart.containsKey(tagId) && !st.tagPets.any((x) => st.tagReady().any((r) => r.id == x))) {
      toast('QR хүзүүвч аль амьтанд болохыг сонгоно уу.');
      return openProduct(tagId);
    }
    setState(() => busy = true);
    final err = await st.checkout();
    if (!mounted) return;
    setState(() => busy = false);
    if (err != null) return toast(err);
    closeSheet();
    Future.delayed(const Duration(milliseconds: 250), () => st.go('done'));
  }

  @override
  Widget build(BuildContext context) {
    final t = st.cartTotals();
    if (t.count == 0) {
      return SheetBody(title: 'Миний сагс', children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(children: [
            const SizedBox(width: 180, child: _SadDog()),
            const SizedBox(height: 10),
            Text('Сагс хоосон байна', style: Z.h()),
            const SizedBox(height: 6),
            Text('Таны тэжээвэрт таалагдах зүйл олдоно.', style: Z.ui(size: 14, color: Z.muted)),
            const SizedBox(height: 18),
            ZButton('Дэлгүүр хэсэх', onTap: () {
              closeSheet();
              st.go('shop');
            }),
          ]),
        ),
      ]);
    }
    final addrSet = st.user?.address.isNotEmpty ?? false;
    final left = 50000 - t.sub;
    final canStars = t.starsMax >= 10, onStars = t.stars > 0;
    Widget sumRow(String a, String b, {Color? color, bool bold = false}) => Padding(
          padding: const EdgeInsets.only(bottom: 9),
          child: Row(children: [
            Expanded(child: Text(a, style: Z.ui(size: bold ? 17 : 14, weight: bold ? FontWeight.w800 : FontWeight.w500))),
            Text(b, style: Z.ui(size: bold ? 17 : 14, weight: bold || color != null ? FontWeight.w800 : FontWeight.w500, color: color ?? Z.ink)),
          ]),
        );
    return SheetBody(title: 'Миний сагс', children: [
      for (final e in st.cart.entries.toList())
        if (st.prodBy(e.key) case final p?)
          Dismissible(
            key: ValueKey('cart${e.key}'),
            direction: DismissDirection.endToStart,
            onDismissed: (_) {
              st.cart.remove(e.key);
              st.save();
              st.changed();
            },
            child: e.key == tagId
                ? CartRow(
                    pic: ProductPic(p),
                    title: Text(p.n, style: Z.ui(size: 13.5, weight: FontWeight.w600, height: 1.3)),
                    sub: () {
                      final names = st.tagPets.map((x) => st.profiles.where((r) => r.id == x).firstOrNull?.name).whereType<String>().toList();
                      return names.isNotEmpty ? '${names.join(', ')}-д' : 'Амьтнаа сонгоно уу';
                    }(),
                    price: fmt(p.price * e.value),
                    trailing: TextLink('', bold: 'Өөрчлөх', onTap: () => openProduct(tagId)),
                  )
                : CartRow(
                    pic: ProductPic(p),
                    title: Text(p.n, style: Z.ui(size: 13.5, weight: FontWeight.w600, height: 1.3)),
                    price: fmt(p.price * e.value),
                    trailing: QtyStepper(
                      value: e.value,
                      onChanged: (v) {
                        if (v <= 0) {
                          st.cart.remove(e.key);
                        } else {
                          st.cart[e.key] = v;
                        }
                        st.save();
                        st.changed();
                      },
                    ),
                  ),
          ),
      // bonus stars: a switch (all usable stars), plus a stepper in tens when more than 10 can be used
      SwitchRow(
        icon: const Ico('star', size: 22),
        title: 'Бонус од ашиглах',
        sub: canStars
            ? (onStars ? '${t.stars} од · −${fmt(t.starDisc)}' : 'Танд ${st.points} од байна · 10 од = 10,000₮')
            : (st.points >= 10 ? 'Танд ${st.points} од байна · 10,000₮-өөс дээш бараанд ашиглана' : 'Танд ${st.points} од байна · 10 од цуглуулбал ашиглана'),
        value: onStars,
        onChanged: canStars
            ? (v) {
                st.coStars = v ? t.starsMax : 0;
                st.changed();
              }
            : null,
      ),
      if (onStars && t.starsMax > 10)
        Container(
          margin: const EdgeInsets.only(top: 6),
          padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
          decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(24)),
          child: Row(children: [
            Expanded(child: Text('Ашиглах од', style: Z.ui(size: 13.5, weight: FontWeight.w700, color: Z.pine))),
            QtyStepper(value: t.stars, step: 10, minV: 10, maxV: t.starsMax, onChanged: (v) {
              st.coStars = v;
              st.changed();
            }),
          ]),
        ),
      Container(
        margin: const EdgeInsets.only(top: 12, bottom: 16),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 5),
        decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(24)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          sumRow('Барааны дүн', fmt(t.sub)),
          if (t.disc > 0) sumRow('Эхний захиалгын 10% хөнгөлөлт', '−${fmt(t.disc)}', color: Z.orangeDeep),
          if (t.starDisc > 0) sumRow('Бонус од (${t.stars} од)', '−${fmt(t.starDisc)}', color: Z.orangeDeep),
          sumRow('Хүргэлт', t.ship > 0 ? fmt(t.ship) : 'Үнэгүй', color: t.ship > 0 ? null : Z.pine),
          if (left > 0) Padding(padding: const EdgeInsets.only(bottom: 9), child: Text('Дахиад ${fmt(left)}-ийн бараа авбал Улаанбаатар хотод үнэгүй хүргэнэ.', style: Z.ui(size: 11.5, color: Z.muted, height: 1.5))),
          Divider(color: Z.line, height: 1),
          const SizedBox(height: 10),
          sumRow('Төлөх дүн', fmt(t.total), bold: true),
        ]),
      ),
      if (addrSet)
        FieldBox(
          label: 'Хүргүүлэх хаяг',
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
            decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(16)),
            child: Row(children: [
              IconTile(icon: 'pin', fg: Z.pine, bg: Z.mint, size: 36),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(st.user!.address, style: Z.ui(size: 14, weight: FontWeight.w700, color: Z.pine)),
                  if (st.coLat != null) Text('Газрын зураг дээр тэмдэглэсэн', style: Z.ui(size: 11.5, weight: FontWeight.w600, color: Z.muted)),
                ]),
              ),
              TextLink('', bold: 'Солих', onTap: () => openLoc(back: openCart)),
            ]),
          ),
        )
      else
        ZField(key: ValueKey('a$tries'), label: 'Хүргүүлэх хаяг', controller: addr, hint: 'Дүүрэг, хороо, байр, орц, тоот', lines: 2, maxLength: 300, bad: badF == 'addr', error: 'Хүргүүлэх хаягаа оруулна уу.', onChanged: (v) {
          st.coAddr = v;
          if (badF == 'addr') setState(() => badF = '');
        }),
      ZField(key: ValueKey('p$tries'), label: 'Утас', controller: phone, keyboard: TextInputType.number, maxLength: 9, formatters: [PhoneFormatter()], bad: badF == 'phone', error: '8 оронтой дугаар оруулна уу.', onChanged: (v) {
        st.coPhone = v;
        setState(() => badF = badF == 'phone' ? '' : badF);
      }),
      const Lbl('Төлбөрийн хэлбэр', top: 0),
      for (final (k, n, d) in payOpts)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Press(
            onTap: () {
              st.coPay = k;
              st.changed();
            },
            scale: .98,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(color: st.coPay == k ? const Color(0x33899DFE) : Z.card, borderRadius: BorderRadius.circular(18), border: Border.all(color: st.coPay == k ? Z.orange : Colors.transparent, width: 2)),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(n, style: Z.ui(size: 14, weight: FontWeight.w700, color: Z.pine)),
                    Text(d, style: Z.ui(size: 12, color: Z.muted)),
                  ]),
                ),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  width: 22, height: 22,
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: st.coPay == k ? Z.orange : Z.leaf, width: st.coPay == k ? 7 : 2)),
                ),
              ]),
            ),
          ),
        ),
      AnimatedSize(
        duration: const Duration(milliseconds: 350),
        curve: Z.ease,
        child: st.coPay == 'transfer' ? BankBox(phone: phone.text) : const SizedBox(width: double.infinity),
      ),
      const SizedBox(height: 8),
      ZButton('Захиалах · ${fmt(t.total)}', icon: 'arrow', busy: busy, onTap: submit),
    ]);
  }
}

class _SadDog extends StatelessWidget {
  const _SadDog();
  @override
  Widget build(BuildContext context) => AspectRatio(
        aspectRatio: 300 / 230,
        child: LayoutBuilder(builder: (_, c) {
          final w = c.maxWidth;
          // the head sighs behind the ledge, the paws rest on it
          return Stack(clipBehavior: Clip.none, children: [
            Positioned(left: 0, right: 0, top: 0, child: PetHead(cat: false, sad: true, width: w)),
            Positioned(left: 0, right: 0, top: w * 170 / 300, child: SvgArt(dogPawsSvg(), width: w)),
          ]);
        }),
      );
}

/// − n + in a white pill
class QtyStepper extends StatelessWidget {
  const QtyStepper({super.key, required this.value, required this.onChanged, this.step = 1, this.minV = 0, this.maxV = 99});
  final int value, step, minV, maxV;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) {
    Widget b(String i, String label, int d, bool on) => Semantics(
          button: true,
          label: label,
          child: Press(
            onTap: on ? () => onChanged(value + d) : null,
            scale: .85,
            child: Opacity(opacity: on ? 1 : .35, child: SizedBox(width: 32, height: 32, child: Center(child: Ico(i, size: 16, color: Z.pine)))),
          ),
        );
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 2),
      decoration: BoxDecoration(color: Z.mint, borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        b('minus', 'Хасах', -step, value - step >= minV),
        SizedBox(width: 26, child: Text('$value', textAlign: TextAlign.center, style: Z.ui(size: 14, weight: FontWeight.w800))),
        b('plus', 'Нэмэх', step, value + step <= maxV),
      ]),
    );
  }
}

/// where bank transfers go; the phone number is the transfer reference
class BankBox extends StatelessWidget {
  const BankBox({super.key, required this.phone});
  final String phone;
  @override
  Widget build(BuildContext context) {
    final ref = phone.replaceAll(RegExp(r'\D'), '');
    Widget row(String a, String b, [String? copy]) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(a, style: Z.ui(size: 11.5, weight: FontWeight.w600, color: Z.muted)),
                Text(b, style: Z.ui(size: 14.5, weight: FontWeight.w800)),
              ]),
            ),
            if (copy != null) _CopyBtn(copy),
          ]),
        );
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(18), border: Border.all(color: Z.leaf, width: 1.5)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [Ico('bank', size: 18, color: Z.pine), const SizedBox(width: 8), Text('Дансаар шилжүүлэх', style: Z.ui(size: 14, weight: FontWeight.w800, color: Z.pine))]),
        row('Дансны дугаар', bankAccount, bankCopy),
        row('Данс эзэмшигч', bankHolder),
        row('Гүйлгээний утга', ref.isNotEmpty ? ref : 'таны утасны дугаар', ref.isNotEmpty ? ref : null),
        const SizedBox(height: 8),
        Text('Гүйлгээний утга дээр утасны дугаараа бичнэ үү.', style: Z.ui(size: 12, color: Z.muted)),
      ]),
    );
  }
}

class _CopyBtn extends StatefulWidget {
  const _CopyBtn(this.v);
  final String v;
  @override
  State<_CopyBtn> createState() => _CopyBtnState();
}

class _CopyBtnState extends State<_CopyBtn> {
  bool done = false;
  @override
  Widget build(BuildContext context) => Press(
        onTap: () async {
          if (!await copyText(widget.v)) return toast('Хуулж чадсангүй. Дугаарыг гараар бичнэ үү.');
          toast('Хуулагдлаа: ${widget.v}');
          setState(() => done = true);
          Future.delayed(const Duration(milliseconds: 1600), () {
            if (mounted) setState(() => done = false);
          });
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(color: done ? Z.pine : Z.mint, borderRadius: BorderRadius.circular(17)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Ico(done ? 'check' : 'copy', size: 14, color: done ? Z.onPine : Z.pine),
            const SizedBox(width: 5),
            Text(done ? 'Хуулсан' : 'Хуулах', style: Z.ui(size: 12, weight: FontWeight.w700, color: done ? Z.onPine : Z.pine)),
          ]),
        ),
      );
}

