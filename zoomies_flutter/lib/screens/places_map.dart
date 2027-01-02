import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../icons.dart';
import '../theme.dart';
import '../util.dart';
import '../week.dart';
import '../widgets/common.dart';
import 'map.dart';

/* ---------- clinics / shelters on a full-screen map: paw pins, and a row of cards to swipe through at the bottom ---------- */

/// what one card shows: its picture, a line under the name, a status pill, and whether it has a place to go to
typedef PlaceView = ({String photo, String sub, Widget? score, Widget? status, bool canGo, String phone});

/// a small pill for the status line on a card
Widget placePill(String t, {bool on = true}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: on ? Z.limeSoft : Z.mint, borderRadius: BorderRadius.circular(99)),
      child: Text(t, style: Z.ui(size: 11.5, weight: FontWeight.w800, color: on ? Z.pine : Z.muted)),
    );

/// open now, from that day's opening and closing times; else its hours as written
Widget? openStatus(Map c) {
  final now = openAt(c, DateTime.now());
  if (now != null) {
    final (open, text) = now;
    return Row(children: [
      placePill(open ? 'Нээлттэй' : 'Хаалттай', on: open),
      const SizedBox(width: 6),
      Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 12, weight: FontWeight.w600, color: Z.muted))),
    ]);
  }
  final h = (c['hours'] ?? '').toString();
  return h.isEmpty ? null : Text(h, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 12, weight: FontWeight.w600, color: Z.muted));
}

class PlacesMap extends StatefulWidget {
  const PlacesMap({
    super.key,
    required this.items,
    required this.view,
    required this.icon,
    required this.onOpen,
    required this.onGo,
    required this.head,
    required this.headH,
    required this.emptyTitle,
    required this.emptyText,
  });
  final List<Map<String, dynamic>> items;
  final PlaceView Function(Map<String, dynamic>) view;
  final String icon, emptyTitle, emptyText;
  final void Function(Map<String, dynamic>) onOpen, onGo;

  /// the header that floats over the top of the map, and about how tall it is
  final Widget head;
  final double headH;
  @override
  State<PlacesMap> createState() => _PlacesMapState();
}

class _PlacesMapState extends State<PlacesMap> with SingleTickerProviderStateMixin {
  final map = MapController();
  final pc = PageController(viewportFraction: .9);
  late final fly = AnimationController(vsync: this, duration: const Duration(milliseconds: 650));
  final spots = <String, LatLng>{};
  bool ready = false, locating = false, fitted = false;
  int sel = 0, looking = 0;
  String keys = '';
  LatLng? me;

  static const cardH = 156.0;
  double get bottomInset => 104 + MediaQuery.of(context).padding.bottom;
  double get cardsTop => bottomInset + cardH + 14;

  String idOf(Map m) => (m['id'] ?? m['name'] ?? '').toString();

  @override
  void initState() {
    super.initState();
    _look();
  }

  @override
  void didUpdateWidget(PlacesMap o) {
    super.didUpdateWidget(o);
    final k = widget.items.map(idOf).join('|');
    if (k != keys) {
      // the search changed the list: start from the first card again
      sel = 0;
      if (pc.hasClients) pc.jumpToPage(0);
      _look();
    }
  }

  @override
  void dispose() {
    fly.dispose();
    pc.dispose();
    super.dispose();
  }

  /// where each place is: its saved spot, else looked up by its address (one lookup a second, as Nominatim asks)
  Future<void> _look() async {
    keys = widget.items.map(idOf).join('|');
    final run = ++looking;
    for (final m in widget.items) {
      final id = idOf(m);
      if (spots.containsKey(id)) continue;
      final lat = (m['lat'] as num?)?.toDouble(), lng = (m['lng'] as num?)?.toDouble();
      if (lat != null && lng != null) {
        spots[id] = LatLng(lat, lng);
        continue;
      }
      final a = (m['address'] ?? '').toString(), d = (m['district'] ?? '').toString();
      if (a.isEmpty && d.isEmpty) continue;
      final sw = Stopwatch()..start();
      try {
        final s = await findSpot(a, d);
        if (s != null) spots[id] = s.$1;
      } catch (_) {}
      if (run != looking || !mounted) return;
      if (sw.elapsedMilliseconds > 40) await Future.delayed(const Duration(milliseconds: 1000));
      if (run != looking || !mounted) return;
    }
    if (!mounted) return;
    setState(() {});
    fitted = false;
    _fit();
  }

  List<LatLng> get pts => [for (final m in widget.items) ?spots[idOf(m)]];

  /// every pin in view, between the header and the cards
  void _fit() {
    if (!ready || fitted) return;
    final p = pts;
    fitted = true;
    if (p.isEmpty) return;
    if (p.length == 1) {
      _fly(p.first, 15, animate: false);
      return;
    }
    map.fitCamera(CameraFit.coordinates(coordinates: p, padding: EdgeInsets.fromLTRB(48, widget.headH + 40, 48, cardsTop + 30), maxZoom: 15.5));
  }

  /// move so the point sits in the middle of the open part of the map
  void _fly(LatLng p, double z, {bool animate = true}) {
    final cam = map.camera;
    final h = cam.nonRotatedSize.height;
    final dy = widget.headH + (h - widget.headH - cardsTop) / 2 - h / 2;
    final target = cam.unprojectAtZoom(cam.projectAtZoom(p, z) - Offset(0, dy), z);
    if (!animate) {
      map.move(target, z);
      return;
    }
    final c0 = cam.center, z0 = cam.zoom;
    fly.stop();
    void tick() {
      final t = Z.ease.transform(fly.value);
      map.move(LatLng(c0.latitude + (target.latitude - c0.latitude) * t, c0.longitude + (target.longitude - c0.longitude) * t), z0 + (z - z0) * t);
    }

    fly
      ..removeListener(_tick)
      ..value = 0;
    _tick = tick;
    fly.addListener(_tick);
    fly.forward();
  }

  VoidCallback _tick = () {};

  void pick(int i, {bool fromPin = false}) {
    if (i < 0 || i >= widget.items.length) return;
    setState(() => sel = i);
    if (fromPin && pc.hasClients) pc.animateToPage(i, duration: const Duration(milliseconds: 450), curve: Z.ease);
    final p = spots[idOf(widget.items[i])];
    if (p != null && ready) _fly(p, map.camera.zoom < 14 ? 15 : map.camera.zoom);
  }

  Future<void> locate() async {
    setState(() => locating = true);
    try {
      final m = await myPlace();
      if (!mounted) return;
      setState(() {
        me = m;
        locating = false;
      });
      final p = widget.items.isEmpty ? null : spots[idOf(widget.items[sel])];
      map.fitCamera(CameraFit.coordinates(coordinates: [m, ?p], padding: EdgeInsets.fromLTRB(60, widget.headH + 50, 60, cardsTop + 40), maxZoom: 16));
    } catch (e) {
      if (!mounted) return;
      setState(() => locating = false);
      toast('$e');
    }
  }

  // greyed tiles so the pins stand out
  // dark mode: the same map turned to deep navy, roads light
  static const _night = <double>[
    -.22, -.43, -.08, 0, 200, //
    -.22, -.43, -.08, 0, 205, //
    -.22, -.44, -.08, 0, 230, //
    0, 0, 0, 1, 0,
  ];
  static const _grey = <double>[
    .55, .40, .05, 0, 14, //
    .14, .81, .05, 0, 14, //
    .14, .40, .46, 0, 18, //
    0, 0, 0, 1, 0,
  ];

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    if (sel >= items.length) sel = 0;
    return Stack(children: [
      Positioned.fill(
        child: _FadeIn(child: FlutterMap(
          mapController: map,
          options: MapOptions(
            // near the pins from the start, so that no pictures of the whole city are fetched for nothing
            initialCenter: pts.firstOrNull ?? ub,
            initialZoom: pts.isEmpty ? 12 : 15,
            backgroundColor: Z.dark ? const Color(0xFF151A33) : const Color(0xFFEDEEF2),
            interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
            // not before the map has told its own size: that news still carries the old zoom, and coming after the move
            // it would cancel the pictures of the new one and leave the map blurred
            onMapReady: () => scheduleMicrotask(() {
              if (!mounted) return;
              ready = true;
              _fit();
            }),
          ),
          children: [
            ColorFiltered(colorFilter: ColorFilter.matrix(Z.dark ? _night : _grey), child: osmTiles()),
            MarkerLayer(markers: [
              for (final (i, m) in items.indexed)
                if (i != sel && spots[idOf(m)] != null) Marker(point: spots[idOf(m)]!, width: 72, height: 72, child: _Pin(on: false, onTap: () => pick(i, fromPin: true))),
              if (items.isNotEmpty && spots[idOf(items[sel])] != null) Marker(point: spots[idOf(items[sel])]!, width: 72, height: 72, child: _Pin(on: true, onTap: () => widget.onOpen(items[sel]))),
              if (me != null)
                Marker(
                  point: me!, width: 22, height: 22,
                  child: Container(decoration: BoxDecoration(color: Z.blue, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3), boxShadow: Z.soft(.25))),
                ),
            ]),
            Align(
              alignment: Alignment.bottomLeft,
              child: Padding(padding: EdgeInsets.only(bottom: cardsTop - 8), child: osmCredit()),
            ),
          ],
        )),
      ),
      // the header fades into the map
      IgnorePointer(
        child: Container(
          height: widget.headH + 46,
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Z.mint, Z.mint.withValues(alpha: .92), Z.mint.withValues(alpha: 0)], stops: const [0, .62, 1]),
          ),
        ),
      ),
      Positioned(left: 0, right: 0, top: 0, child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: widget.head))),
      // my place
      Positioned(
        right: 16, bottom: cardsTop,
        child: CircleBtn(
          icon: 'nav',
          size: 48,
          label: 'Миний байршил',
          onTap: locating ? () {} : locate,
          child: locating ? Spinner(color: Z.pine) : Ico('nav', size: 20, color: me != null ? Z.blue : Z.pine),
        ),
      ),
      Positioned(
        left: 0, right: 0, bottom: bottomInset,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: SizedBox(
              height: cardH,
              child: items.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(28), boxShadow: Z.soft(.14)),
                        child: Row(children: [
                          Container(width: 64, height: 64, decoration: BoxDecoration(color: Z.limeSoft, shape: BoxShape.circle), alignment: Alignment.center, child: Ico(widget.icon, size: 28, color: Z.pine)),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(widget.emptyTitle, style: Z.ui(size: 16, weight: FontWeight.w800, color: Z.pine)),
                              const SizedBox(height: 4),
                              Text(widget.emptyText, style: Z.ui(size: 13, color: Z.muted, height: 1.4)),
                            ]),
                          ),
                        ]),
                      ),
                    )
                  : _FadeIn(up: true, child: PageView.builder(
                      controller: pc,
                      itemCount: items.length,
                      onPageChanged: pick,
                      itemBuilder: (_, i) {
                        final m = items[i], v = widget.view(m), p = spots[idOf(m)];
                        final far = me != null && p != null ? fmtDist(crowM(me!.latitude, me!.longitude, p.latitude, p.longitude)) : '';
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          child: _Card(name: (m['name'] ?? '').toString(), v: v, icon: widget.icon, far: far, onOpen: () => widget.onOpen(m), onGo: () => widget.onGo(m)),
                        );
                      },
                    ))
            ),
          ),
        ),
      ),
    ]);
  }
}

/// a paw on the map; the chosen one grows into a big sky blue button
class _Pin extends StatelessWidget {
  const _Pin({required this.on, required this.onTap});
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Center(
          child: Stack(alignment: Alignment.center, children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 450),
              curve: Z.spring,
              width: on ? 72 : 0, height: on ? 72 : 0,
              decoration: BoxDecoration(color: Z.lime.withValues(alpha: .28), shape: BoxShape.circle),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 450),
              curve: Z.spring,
              width: on ? 52 : 34, height: on ? 52 : 34,
              decoration: BoxDecoration(
                color: on ? Z.lime : Z.card,
                shape: BoxShape.circle,
                border: Border.all(color: on ? Z.lime : Z.line, width: on ? 0 : 1),
                boxShadow: [BoxShadow(color: Z.pine.withValues(alpha: on ? .25 : .16), blurRadius: on ? 16 : 8, offset: const Offset(0, 4))],
              ),
              alignment: Alignment.center,
              child: Ico('pawF', size: on ? 24 : 17, color: on ? Z.navy : Z.pine),
            ),
          ]),
        ),
      );
}

class _Card extends StatelessWidget {
  const _Card({required this.name, required this.v, required this.icon, required this.far, required this.onOpen, required this.onGo});
  final String name, icon, far;
  final PlaceView v;
  final VoidCallback onOpen, onGo;
  @override
  Widget build(BuildContext context) => Press(
        scale: .98,
        onTap: onOpen,
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(28), boxShadow: [BoxShadow(color: Z.pine.withValues(alpha: .14), blurRadius: 24, offset: const Offset(0, 10))]),
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Container(
                width: 116,
                color: Z.blueSoft,
                alignment: Alignment.center,
                child: v.photo.isNotEmpty ? SizedBox.expand(child: netOrData(v.photo, fallback: Ico(icon, size: 40, color: Z.pine))) : Ico(icon, size: 40, color: Z.pine),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const SizedBox(height: 2),
                Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: Z.ui(size: 15.5, weight: FontWeight.w800, color: Z.pine, spacing: -.3, height: 1.2)),
                const SizedBox(height: 4),
                Row(children: [
                  if (v.sub.isNotEmpty) Flexible(child: Text(v.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 12, weight: FontWeight.w600, color: Z.muted))),
                  if (far.isNotEmpty) ...[
                    if (v.sub.isNotEmpty) Text('  ·  ', style: Z.ui(size: 12, color: Z.muted)),
                    Text(far, style: Z.ui(size: 12, weight: FontWeight.w800, color: Z.pine)),
                  ],
                  if (v.score != null) Padding(padding: const EdgeInsets.only(left: 8), child: v.score),
                ]),
                if (v.status != null) ...[const SizedBox(height: 6), v.status!],
                const Spacer(),
                if (v.phone.isEmpty && !v.canGo)
                  Text('Байршил тэмдэглээгүй', style: Z.ui(size: 12, weight: FontWeight.w600, color: Z.muted))
                else
                  Row(children: [
                    if (v.phone.isNotEmpty) Expanded(child: _Btn('phone', 'Залгах', onTap: () => openUrl(telHref(v.phone)))),
                    if (v.phone.isNotEmpty && v.canGo) const SizedBox(width: 8),
                    if (v.canGo) Expanded(child: _Btn('nav', 'Чиглэл', lime: true, onTap: onGo)),
                  ]),
              ]),
            ),
          ]),
        ),
      );
}

/// a small round-ended button on a card: call (white) or directions (sky blue)
class _Btn extends StatelessWidget {
  const _Btn(this.icon, this.label, {required this.onTap, this.lime = false});
  final String icon, label;
  final bool lime;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: Press(
          scale: .94,
          onTap: onTap,
          child: Container(
            height: 44,
            decoration: BoxDecoration(color: lime ? Z.lime : Z.card, borderRadius: BorderRadius.circular(22), border: lime ? null : Border.all(color: Z.line, width: 1.5)),
            alignment: Alignment.center,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Ico(icon, size: 16, color: lime ? Z.navy : Z.pine),
              const SizedBox(width: 6),
              Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 13.5, weight: FontWeight.w800, color: lime ? Z.navy : Z.pine))),
            ]),
          ),
        ),
      );
}

/// fades in (and, for the cards, rises a little) when the map view opens
class _FadeIn extends StatelessWidget {
  const _FadeIn({required this.child, this.up = false});
  final Widget child;
  final bool up;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: up ? 520 : 380),
        curve: Z.ease,
        builder: (_, v, ch) => Opacity(opacity: v, child: up ? Transform.translate(offset: Offset(0, 30 * (1 - v)), child: ch) : ch),
        child: child,
      );
}
