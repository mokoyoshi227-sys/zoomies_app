import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../icons.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'chat.dart';
import 'chats.dart' show openChats;
import 'share.dart';
import 'shell.dart';
import 'shop.dart';

/* ---------- the Home tab: the pet card, today's log, food, notes, friends, then the shop picks ---------- */
class HomeTab extends StatelessWidget {
  const HomeTab({super.key});
  @override
  Widget build(BuildContext context) {
    final p = st.curPet;
    final recs = p == null ? <Product>[] : st.featFirst(st.products.where((x) => x.pets.contains(p.k)).toList());
    return TabScroll(
      tab: 'home',
      onRefresh: () async {
        if (st.cloudOn) await st.cloudLoad().catchError((_) => false);
      },
      children: [
        _HomeHead(),
        if (p != null) ...[
          Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 0), child: Rise(key: ValueKey('card${p.id}'), child: PetHero(p))),
          HealthSection(key: ValueKey('h${p.id}'), pet: p),
          FoodSection(pet: p),
          MemoSection(key: ValueKey('m${p.id}'), pet: p),
          FriendsSection(pet: p),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 16, 6),
            child: Row(children: [
              Expanded(child: Text('${p.name}-д зориулсан', style: Z.h(), maxLines: 1, overflow: TextOverflow.ellipsis)),
              TextLink('', bold: 'Бүгдийг үзэх', onTap: () {
                st.filter = p.k;
                st.go('shop');
              }),
            ]),
          ),
          SizedBox(
            height: 228,
            child: recs.isEmpty
                ? Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 0), child: Text('Одоогоор бараа алга.', style: Z.ui(size: 13, color: Z.muted)))
                : ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    itemCount: recs.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (_, i) => SizedBox(width: 150, child: ProductCard(recs[i], i: i)),
                  ),
          ),
        ],
      ],
    );
  }
}

/// the open greeting: the user's photo, hello and name, the bell; under it the pets as pills
class _HomeHead extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final p = st.curPet, slim = MediaQuery.sizeOf(context).width < 360; // the smallest phones: the name keeps its place next to three buttons
    return Padding(
      padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top + 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(children: [
            MeBtn(size: slim ? 42 : 48),
            SizedBox(width: slim ? 8 : 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(slim ? 'Сайн уу,' : 'Сайн байна уу', maxLines: 1, style: Z.ui(size: 13, weight: FontWeight.w600, color: Z.muted)),
                Text(st.user?.name ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: slim ? 18 : 20, weight: FontWeight.w800, spacing: -.5, height: 1.2)),
              ]),
            ),
            if (st.hasChat && st.cloudOn) ...[CircleBtn(icon: 'chat', size: slim ? 42 : 46, label: 'Чат', badge: st.chatNew, onTap: openChats), SizedBox(width: slim ? 5 : 8)],
            DarkBtn(size: slim ? 42 : 46),
            SizedBox(width: slim ? 5 : 8),
            BellBtn(size: slim ? 42 : 46),
          ]),
        ),
        const SizedBox(height: 18),
        SizedBox(
          height: 46,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              for (final x in st.profiles) ...[
                _PetTab(
                  label: x.name,
                  on: x.id == p?.id,
                  onTap: () {
                    st.cur = x.id;
                    st.save();
                    st.changed();
                  },
                  child: PetPic(photo: x.photo, k: x.k, size: 36),
                ),
                const SizedBox(width: 8),
              ],
              _PetTab(label: 'Нэмэх', on: false, add: true, onTap: () => openPetEdit(null), child: Ico('plus', size: 18, color: Z.pine)),
            ],
          ),
        ),
      ]),
    );
  }
}

/// a pet as a pill: its round photo and name; the chosen one is dark
class _PetTab extends StatelessWidget {
  const _PetTab({required this.label, required this.on, required this.onTap, required this.child, this.add = false});
  final String label;
  final bool on, add;
  final VoidCallback onTap;
  final Widget child;
  @override
  Widget build(BuildContext context) => Semantics(
        selected: on,
        button: true,
        label: add ? 'Тэжээвэр нэмэх' : label,
        child: Press(
          onTap: onTap,
          scale: .94,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            height: 46,
            padding: const EdgeInsets.fromLTRB(5, 0, 16, 0),
            decoration: BoxDecoration(color: on ? Z.pine : Z.card, borderRadius: BorderRadius.circular(23), border: Border.all(color: on ? Z.pine : Z.line)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 36, height: 36,
                decoration: BoxDecoration(color: add ? Z.limeSoft : Z.mint, shape: BoxShape.circle),
                clipBehavior: Clip.antiAlias,
                alignment: Alignment.center,
                child: child,
              ),
              const SizedBox(width: 8),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 13.5, weight: FontWeight.w700, color: on ? Z.onPine : Z.pine)),
            ]),
          ),
        ),
      );
}

/// The Home hero: the pet's photo fills the card, its name sits on the photo, the facts are glass pills,
/// and the edit / photo / share buttons float on the right.
class PetHero extends StatefulWidget {
  const PetHero(this.p, {super.key});
  final Pet p;
  @override
  State<PetHero> createState() => _PetHeroState();
}

class _PetHeroState extends State<PetHero> {
  bool busy = false;
  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final d = PetCard.ofPet(p, st.user?.name ?? '');
    final tags = [
      st.petBy(d.k).n,
      if (d.s.isNotEmpty) d.s,
      if (ageText(d.b).isNotEmpty) ageText(d.b),
      if (d.br.isNotEmpty) d.br,
      if (d.w.isNotEmpty) '${d.w} кг',
    ];
    final missing = p.breed.isEmpty || p.birth.isEmpty || p.sex.isEmpty || p.weight.isEmpty;
    final any = p.breed.isNotEmpty || p.birth.isNotEmpty || p.sex.isNotEmpty || p.weight.isNotEmpty;
    final photo = d.ph, lit = photo.isEmpty; // no photo: the drawing on sky blue, so dark text and solid buttons
    final fg = lit ? Z.navy : Colors.white;
    Widget glass(String icon, String label, VoidCallback onTap, {bool hot = false}) => Semantics(
          button: true,
          label: label,
          child: Press(
            onTap: onTap,
            scale: .88,
            child: Container(
              width: 44, height: 44,
              decoration: BoxDecoration(
                color: hot ? Z.navy : (lit ? Colors.white : Colors.white.withValues(alpha: .26)),
                shape: BoxShape.circle,
                border: Border.all(color: lit ? Colors.transparent : Colors.white.withValues(alpha: .5)),
              ),
              alignment: Alignment.center,
              child: Ico(icon, size: 19, color: hot ? Z.lime : fg),
            ),
          ),
        );
    Widget pill(String text, {bool add = false}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          decoration: BoxDecoration(
            color: lit ? Colors.white.withValues(alpha: add ? .4 : .75) : Colors.white.withValues(alpha: add ? .12 : .2),
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: lit ? (add ? Z.navy.withValues(alpha: .35) : Colors.transparent) : Colors.white.withValues(alpha: .5)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (add) ...[Ico('plus', size: 13, color: fg), const SizedBox(width: 4)],
            Text(text, style: Z.ui(size: 12.5, weight: FontWeight.w700, color: fg)),
          ]),
        );
    final drawing = ColoredBox(
      color: Z.lime,
      child: Stack(children: [
        const Positioned.fill(child: PawDrift()),
        Center(child: FractionallySizedBox(widthFactor: .56, heightFactor: .5, child: PetTypePic(d.k))),
      ]),
    );
    return Container(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(32), boxShadow: const [BoxShadow(color: Color(0x29070F36), blurRadius: 30, offset: Offset(0, 14))]),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(32),
        child: AspectRatio(
          aspectRatio: .96,
          child: Stack(fit: StackFit.expand, children: [
            if (lit) drawing else GestureDetector(onTap: () => openViewer(photo, d.n), child: Hero(tag: 'pet-$photo', child: netOrData(photo, fallback: drawing))),
            // shade the top and bottom so white text reads on any photo
            if (!lit)
              const IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter, end: Alignment.bottomCenter,
                      colors: [Color(0x73070F36), Color(0x00070F36), Color(0x00070F36), Color(0xA6070F36)],
                      stops: [0, .32, .55, 1],
                    ),
                  ),
                ),
              ),
            Positioned(
              left: 22, top: 20, right: 80,
              child: Text(d.n, maxLines: 2, overflow: TextOverflow.ellipsis, style: Z.ui(size: 34, weight: FontWeight.w800, color: fg, spacing: -1.2, height: 1.05)),
            ),
            Positioned(
              right: 16, top: 16,
              child: Column(children: [
                glass('edit', '${p.name}-ийн мэдээлэл засах', () => openPetEdit(p.id)),
                const SizedBox(height: 8),
                Opacity(
                  opacity: busy ? .6 : 1,
                  child: glass('camera', lit ? 'Зураг оруулах' : 'Зураг солих', busy ? () {} : () async {
                    setState(() => busy = true);
                    await pickPetPhoto(p);
                    if (mounted) setState(() => busy = false);
                  }, hot: lit),
                ),
                const SizedBox(height: 8),
                glass('share', '${p.name}-г хуваалцах', () => openShare(p)),
              ]),
            ),
            Positioned(
              left: 16, right: 16, bottom: 16,
              child: Wrap(spacing: 6, runSpacing: 6, children: [
                for (final t in tags) pill(t),
                if (missing) Press(onTap: () => openPetEdit(p.id), child: pill(any ? 'Мэдээлэл нэмэх' : 'Нас, үүлдэр, жин нэмэх', add: true)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/* ---------- the pet card (share sheet, friends): the photo with the name and facts on it, the logo under it ---------- */
class PCard extends StatelessWidget {
  const PCard(this.d, {super.key, this.foot});
  final PetCard d;
  final Widget? foot;

  @override
  Widget build(BuildContext context) {
    final tags = [st.petBy(d.k).n, if (d.s.isNotEmpty) d.s, if (ageText(d.b).isNotEmpty) ageText(d.b), if (d.br.isNotEmpty) d.br, if (d.w.isNotEmpty) '${d.w} кг'];
    final photo = d.ph, has = photo.isNotEmpty;
    final fg = has ? Colors.white : Z.pine;
    // on a photo the pills are glass; on the pastel panel they are white (dark in dark mode)
    Widget glass({required Widget child, EdgeInsets? padding, BoxShape shape = BoxShape.rectangle}) => Container(
          padding: padding,
          decoration: BoxDecoration(
            color: has ? const Color(0x33FFFFFF) : Z.card,
            shape: shape,
            borderRadius: shape == BoxShape.circle ? null : BorderRadius.circular(99),
            border: Border.all(color: has ? const Color(0x59FFFFFF) : Z.line),
          ),
          child: child,
        );
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(32), boxShadow: const [BoxShadow(color: Color(0x1F070F36), blurRadius: 30, offset: Offset(0, 12))]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: AspectRatio(
            aspectRatio: 1,
            child: Stack(fit: StackFit.expand, children: [
              if (has)
                GestureDetector(onTap: () => openViewer(photo, d.n), child: netOrData(photo, fallback: PetTypePic(d.k)))
              else
                ColoredBox(
                  color: Z.limeSoft,
                  child: Stack(children: [
                    const Positioned.fill(child: PawDrift()),
                    Align(alignment: const Alignment(0, -.35), child: FractionallySizedBox(widthFactor: .5, heightFactor: .5, child: PetTypePic(d.k))),
                  ]),
                ),
              if (has)
                const IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00070F36), Color(0x00070F36), Color(0xB3070F36)], stops: [0, .42, 1])),
                  ),
                ),
              Positioned(
                top: 12, right: 12,
                child: glass(shape: BoxShape.circle, child: SizedBox(width: 38, height: 38, child: Center(child: Ico('pawF', size: 19, color: has ? Colors.white : Z.blue)))),
              ),
              Positioned(
                left: 16, right: 16, bottom: 16,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(d.n, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 34, weight: FontWeight.w800, color: fg, spacing: -1, height: 1.1)),
                  const SizedBox(height: 10),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final t in tags) glass(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), child: Text(t, style: Z.ui(size: 12, weight: FontWeight.w700, color: fg))),
                  ]),
                ]),
              ),
            ]),
          ),
        ),
        ?foot,
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
          child: Row(children: [
            Wordmark(size: 18),
            const SizedBox(width: 10),
            Expanded(child: Text('Тэжээвэр амьтдад зориулсан апп', textAlign: TextAlign.right, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 11.5, weight: FontWeight.w600, color: Z.muted))),
          ]),
        ),
      ]),
    );
  }
}

/// faint paw prints drifting slowly down the card (one 150px tile per 18 s, so the loop never jumps)
class PawDrift extends StatefulWidget {
  const PawDrift({super.key});
  @override
  State<PawDrift> createState() => _PawDriftState();
}

class _PawDriftState extends State<PawDrift> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(seconds: 18))..repeat();
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(child: RepaintBoundary(child: CustomPaint(painter: _PawTiles(c))));
}

class _PawTiles extends CustomPainter {
  _PawTiles(this.a) : super(repaint: a);
  final Animation<double> a;
  static void paw(Canvas c, Paint p) {
    c.drawOval(Rect.fromCenter(center: const Offset(60, 58), width: 14, height: 12), p);
    for (final o in const [Offset(51.5, 50.5), Offset(57, 46), Offset(63, 46), Offset(68.5, 50.5)]) {
      c.drawCircle(o, 3, p);
    }
  }

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..color = const Color(0x14070F36);
    final off = a.value * 150;
    canvas.clipRect(Offset.zero & s);
    for (var y = -150.0 + off; y < s.height; y += 150) {
      for (var x = 0.0; x < s.width; x += 150) {
        for (final (tx, ty, r) in const [(-38.0, -26.0, -22.0), (42.0, 52.0, 28.0)]) {
          canvas.save();
          canvas.translate(x + tx, y + ty);
          canvas.translate(60, 52);
          canvas.rotate(r * pi / 180);
          canvas.translate(-60, -52);
          paw(canvas, p);
          canvas.restore();
        }
      }
    }
  }

  @override
  bool shouldRepaint(_PawTiles o) => false;
}

/* ---------- photos ---------- */
final _picker = ImagePicker();

/// a picture from the phone, shrunk to [max] px on the long side, as a JPEG data: URL
Future<String?> pickPhoto({double max = 720}) async {
  try {
    final f = await _picker.pickImage(source: ImageSource.gallery, maxWidth: max, maxHeight: max, imageQuality: 82);
    if (f == null) return null;
    final bytes = await f.readAsBytes();
    return 'data:image/jpeg;base64,${base64Encode(bytes)}';
  } catch (_) {
    toast('Энэ зургийг уншиж чадсангүй. Өөр зураг сонгоно уу.');
    return null;
  }
}

Future<void> pickPetPhoto(Pet p) async {
  final src = await pickPhoto();
  if (src == null) return;
  final old = p.photo;
  p.photo = src;
  if (!st.save()) {
    p.photo = old;
    st.save();
    toast('Утасны санах ой дүүрсэн тул зургийг хадгалж чадсангүй.');
  } else {
    toast('${p.name}-ийн зураг шинэчлэгдлээ.');
    unawaited(st.pushPet(p));
  }
  st.changed();
}

/// full-screen photo: pinch or double-tap to zoom, drag to pan, swipe down to close
void openViewer(String src, String alt) {
  navKey.currentState?.push(PageRouteBuilder(
    opaque: false,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 380),
    reverseTransitionDuration: const Duration(milliseconds: 280),
    pageBuilder: (_, _, _) => _Viewer(src: src, alt: alt),
    transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
  ));
}

class _Viewer extends StatefulWidget {
  const _Viewer({required this.src, required this.alt});
  final String src, alt;
  @override
  State<_Viewer> createState() => _ViewerState();
}

class _ViewerState extends State<_Viewer> with SingleTickerProviderStateMixin {
  final tc = TransformationController();
  late final anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 320));
  Animation<Matrix4>? zoomA;
  double drag = 0;
  Offset tapAt = Offset.zero;
  bool get zoomed => tc.value.getMaxScaleOnAxis() > 1.01;

  @override
  void initState() {
    super.initState();
    anim.addListener(() {
      if (zoomA != null) tc.value = zoomA!.value;
    });
  }

  @override
  void dispose() {
    anim.dispose();
    tc.dispose();
    super.dispose();
  }

  void toggleZoom() {
    final end = zoomed
        ? Matrix4.identity()
        : (Matrix4.identity()
          ..translateByDouble(-tapAt.dx * 1.5, -tapAt.dy * 1.5, 0, 1)
          ..scaleByDouble(2.5, 2.5, 1, 1));
    zoomA = Matrix4Tween(begin: tc.value, end: end).animate(CurvedAnimation(parent: anim, curve: Z.ease));
    anim.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final o = (1 - drag.abs() / 400).clamp(0.0, 1.0);
    return Material(
      color: Colors.black.withValues(alpha: .92 * o),
      child: Stack(children: [
        Positioned.fill(
          child: GestureDetector(
            onDoubleTapDown: (d) => tapAt = d.localPosition,
            onDoubleTap: toggleZoom,
            onVerticalDragUpdate: zoomed ? null : (d) => setState(() => drag += d.delta.dy),
            onVerticalDragEnd: zoomed
                ? null
                : (d) {
                    if (drag.abs() > 120 || d.primaryVelocity!.abs() > 900) {
                      Navigator.of(context).pop();
                    } else {
                      setState(() => drag = 0);
                    }
                  },
            onTap: () {
              if (!zoomed) Navigator.of(context).pop();
            },
            child: Transform.translate(
              offset: Offset(0, drag),
              child: InteractiveViewer(
                transformationController: tc,
                minScale: 1,
                maxScale: 5,
                onInteractionEnd: (_) => setState(() {}),
                child: Center(child: Hero(tag: 'pet-${widget.src}', child: Semantics(label: '${widget.alt}-ийн зураг', image: true, child: netOrData(widget.src, fit: BoxFit.contain)))),
              ),
            ),
          ),
        ),
        Positioned(
          top: MediaQuery.of(context).padding.top + 12, right: 16,
          child: Opacity(
            opacity: o,
            child: Press(
              onTap: () => Navigator.of(context).pop(),
              child: Container(
                width: 44, height: 44,
                decoration: BoxDecoration(color: Z.card.withValues(alpha: .16), shape: BoxShape.circle),
                alignment: Alignment.center,
                child: const Ico('close', size: 20, color: Colors.white),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/* ---------- health log ---------- */
class HealthState {
  String mode = 'day', metric = 'food';
  String? anchor;
  bool all = false, open = false;
  int step = 0;
}

final hp = HealthState();

class Period {
  Period(this.from, this.to, this.label);
  final String from, to, label;
}

Period periodOf(String mode, String a) {
  final p = parts(a);
  if (mode == 'day') return Period(a, a, prettyDate(a));
  if (mode == 'month') return Period('${p[0]}-${pad2(p[1])}-01', '${p[0]}-${pad2(p[1])}-${pad2(daysIn(p[0], p[1]))}', '${p[0]} оны ${mon(p[1])}');
  return Period('${p[0]}-01-01', '${p[0]}-12-31', '${p[0]} он');
}

String shiftAnchor(String mode, String a, int step) {
  final p = parts(a);
  if (mode == 'day') return ymd(DateTime(p[0], p[1], p[2] + step));
  if (mode == 'month') return ymd(DateTime(p[0], p[1] + step, 1));
  return '${p[0] + step}-01-01';
}

class HealthStats {
  HealthStats(List<HealthLog> logs, String from, String to, String today) {
    inP = logs.where((l) => l.date.compareTo(from) >= 0 && l.date.compareTo(to) <= 0).toList();
    final end = to.compareTo(today) < 0 ? to : today;
    elapsed = from.compareTo(today) > 0 ? 0 : dayNo(end) - dayNo(from) + 1;
    days = inP.map((l) => l.date).toSet().length;
    List<HealthLog> of(String k) => inP.where((l) => l.type == k).toList();
    final f = of('food'), w = of('walk'), md = of('med'), v = of('vaccine');
    foodN = f.length;
    foodG = f.fold(0, (a, l) => a + (l.amount ?? 0));
    walkN = w.length;
    walkMin = w.fold(0, (a, l) => a + (l.minutes ?? 0));
    walkKm = (w.fold(0.0, (a, l) => a + l.km) * 100).round() / 100;
    medN = md.length;
    medNames = md.map((l) => l.name).toSet().toList();
    vacN = v.length;
    vacNames = v.map((l) => l.name).toSet().toList();
    foodAvg = elapsed > 0 ? foodG / elapsed : 0;
    walkAvg = elapsed > 0 ? walkMin / elapsed : 0;
  }
  late List<HealthLog> inP;
  late int elapsed, days, foodN, foodG, walkN, walkMin, medN, vacN;
  late double walkKm, foodAvg, walkAvg;
  late List<String> medNames, vacNames;
}

num metricVal(HealthLog l, String k) => k == 'food' ? (l.amount ?? 0) : k == 'walk' ? (l.minutes ?? 0) : 1;

({HealthLog? late, HealthLog? next}) vaccineDue(List<HealthLog> logs, String today) {
  final v = logs.where((l) => l.type == 'vaccine' && l.due.isNotEmpty);
  final open = v.where((l) => !logs.any((x) => x.type == 'vaccine' && x.id != l.id && x.name.toLowerCase() == l.name.toLowerCase() && x.date.compareTo(l.date) > 0)).toList();
  final late = open.where((l) => l.due.compareTo(today) < 0).toList()..sort((a, b) => a.due.compareTo(b.due));
  final next = open.where((l) => l.due.compareTo(today) >= 0).toList()..sort((a, b) => a.due.compareTo(b.due));
  return (late: late.firstOrNull, next: next.firstOrNull);
}

String logTitle(HealthLog l) {
  if (l.type == 'food') return '${num0(l.amount ?? 0, 0)} гр${l.name.isNotEmpty ? ' · ${l.name}' : ''}';
  if (l.type == 'walk') return '${num0(l.minutes ?? 0, 0)} мин${l.km > 0 ? ' · ${num0(l.km, 2)} км' : ''}';
  if (l.type == 'med') return '${l.name}${l.dose.isNotEmpty ? ' · ${l.dose}' : ''}';
  return '${l.name}${l.due.isNotEmpty ? ' · дараагийнх ${prettyDate(l.due)}' : ''}';
}

class SecHead extends StatelessWidget {
  const SecHead(this.title, {super.key, this.right});
  final String title;
  final Widget? right;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(child: Text(title, style: Z.h())),
          ?right,
        ]),
      );
}

class HealthSection extends StatefulWidget {
  const HealthSection({super.key, required this.pet});
  final Pet pet;
  @override
  State<HealthSection> createState() => _HealthSectionState();
}

class _HealthSectionState extends State<HealthSection> {
  int? bar;
  void set(VoidCallback f) => setState(() {
        f();
        bar = null;
      });

  Widget logRow(HealthLog l, {Color? bg}) {
    bg ??= Z.mint;
    final t = ht[l.type]!;
    return Press(
      onTap: () => openLog(null, l.id),
      scale: .98,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(18)),
        child: Row(children: [
          IconTile(icon: t.i, fg: Color(t.c), bg: Color(t.bg), size: 34, radius: 11),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${t.n} · ${logTitle(l)}', style: Z.ui(size: 13, weight: FontWeight.w700)),
              Text('${prettyDate(l.date)} ${l.time}${l.note.isNotEmpty ? ' · ${l.note}' : ''}', style: Z.ui(size: 11.5, color: Z.muted)),
            ]),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.pet, today = todayStr();
    hp.anchor ??= today;
    final per = periodOf(hp.mode, hp.anchor!);
    final s = HealthStats(p.logs, per.from, per.to, today);
    final atNow = per.to.compareTo(today) >= 0;
    final due = vaccineDue(p.logs, today);
    final many = hp.mode != 'day';
    final t = HealthStats(p.logs, today, today, today);
    final todayVal = {'food': '${num0(t.foodG, 0)} гр', 'walk': '${num0(t.walkMin, 0)} мин', 'med': '${t.medN} удаа', 'vaccine': '${t.vacN} удаа'};
    final todays = p.logs.where((l) => l.date == today).toList()..sort((a, b) => b.time.compareTo(a.time));
    final list = [...s.inP]..sort((a, b) => (b.date + b.time).compareTo(a.date + a.time));
    final shown = hp.all ? list : list.take(6).toList();
    final nums = {'food': s.foodG, 'walk': s.walkMin, 'med': s.medN, 'vaccine': s.vacN};
    final subs = {
      'food': '${s.foodN} удаа${many && s.elapsed > 0 ? ' · өдөрт дунджаар ${num0(s.foodAvg, s.foodAvg < 10 ? 1 : 0)} гр' : ''}',
      'walk': '${s.walkN} удаа${s.walkKm > 0 ? ' · ${num0(s.walkKm, 2)} км' : ''}${many && s.elapsed > 0 ? ' · өдөрт ${num0(s.walkAvg, 1)} мин' : ''}',
      'med': s.medNames.isNotEmpty ? s.medNames.join(', ') : 'Бүртгэл алга',
      'vaccine': s.vacNames.isNotEmpty ? s.vacNames.join(', ') : 'Бүртгэл алга',
    };
    final units = {'food': 'гр', 'walk': 'мин', 'med': 'удаа', 'vaccine': 'удаа'};

    Widget? dueNote;
    if (due.late != null) {
      dueNote = _VacNote(late: true, child: Text.rich(TextSpan(children: [
        TextSpan(text: due.late!.name, style: const TextStyle(fontWeight: FontWeight.w800)),
        TextSpan(text: ' вакцины хугацаа ${dayNo(today) - dayNo(due.late!.due)} хоног хэтэрсэн (${prettyDate(due.late!.due)})'),
      ])));
    } else if (due.next != null) {
      dueNote = _VacNote(child: Text.rich(TextSpan(children: [
        const TextSpan(text: 'Дараагийн вакцин: '),
        TextSpan(text: due.next!.name, style: const TextStyle(fontWeight: FontWeight.w800)),
        TextSpan(text: ' · ${prettyDate(due.next!.due)} (${due.next!.due == today ? 'өнөөдөр' : '${dayNo(due.next!.due) - dayNo(today)} хоногийн дараа'})'),
      ])));
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SecHead('Өнөөдөр',
            right: Press(
              onTap: () => set(() {
                hp.open = !hp.open;
                if (hp.open) {
                  hp.mode = 'day';
                  hp.anchor = todayStr();
                  hp.all = false;
                }
              }),
              child: Row(children: [
                Text(hp.open ? 'Хураах' : 'Дэлгэрэнгүй', style: Z.ui(size: 13, weight: FontWeight.w700, color: Z.pine)),
                const SizedBox(width: 4),
                AnimatedRotation(turns: hp.open ? .5 : 0, duration: const Duration(milliseconds: 380), curve: Z.spring, child: Ico('chev', size: 16, color: Z.pine)),
              ]),
            )),
        // a 2×2 bento of pastel tiles, sky blue and periwinkle in a checker
        for (var r = 0; r < 2; r++) ...[
          if (r > 0) const SizedBox(height: 10),
          Row(children: [
            for (var c = 0; c < 2; c++) ...[
              if (c > 0) const SizedBox(width: 10),
              Expanded(child: _QuickBtn(k: hkeys[r * 2 + c], value: todayVal[hkeys[r * 2 + c]]!, bg: (r + c).isEven ? Z.limeSoft : Z.blueSoft)),
            ],
          ]),
        ],
        ?dueNote,
        AnimatedSize(
          duration: const Duration(milliseconds: 460),
          curve: const Cubic(.22, .9, .28, 1),
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 380),
            child: !hp.open
                ? KeyedSubtree(
                    key: const ValueKey('closed'),
                    child: todays.isNotEmpty
                        ? Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                              for (final l in todays.take(3)) Padding(padding: const EdgeInsets.only(bottom: 6), child: logRow(l, bg: Z.card)),
                              if (todays.length > 3) Center(child: TextLink('', bold: 'Өнөөдрийн бүгдийг харах (${todays.length})', onTap: () => set(() => hp.open = true))),
                            ]),
                          )
                        : Padding(padding: const EdgeInsets.fromLTRB(4, 12, 4, 0), child: Text('Хооллосон, салхилуулсан бүрдээ дээрх товчийг дарж тэмдэглээрэй.', style: Z.ui(size: 13, color: Z.muted, height: 1.45))),
                  )
                : Container(
                    key: const ValueKey('open'),
                    margin: const EdgeInsets.only(top: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(24)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Seg(items: const [('day', 'Өдөр'), ('month', 'Сар'), ('year', 'Жил')], value: hp.mode, bg: Z.mint, onChanged: (m) => set(() {
                            hp.mode = m;
                            hp.all = false;
                          })),
                      Padding(
                        padding: const EdgeInsets.only(top: 10, bottom: 8),
                        child: Row(children: [
                          _RoundBtn('‹', label: 'Өмнөх', onTap: () => set(() {
                                hp.anchor = shiftAnchor(hp.mode, hp.anchor!, -1);
                                hp.all = false;
                                hp.step = -1;
                              })),
                          Expanded(
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 450),
                              transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: Offset(hp.step * .25, 0), end: Offset.zero).animate(a), child: c)),
                              child: Text(per.label, key: ValueKey(per.label), textAlign: TextAlign.center, style: Z.ui(size: 15, weight: FontWeight.w700)),
                            ),
                          ),
                          if (!atNow) ...[
                            Press(
                              onTap: () => set(() {
                                hp.anchor = todayStr();
                                hp.all = false;
                                hp.step = 1;
                              }),
                              child: Container(height: 36, padding: const EdgeInsets.symmetric(horizontal: 12), decoration: BoxDecoration(color: Z.mint, borderRadius: BorderRadius.circular(18)), alignment: Alignment.center, child: Text('Өнөөдөр', style: Z.ui(size: 12, weight: FontWeight.w800, color: Z.pine))),
                            ),
                            const SizedBox(width: 6),
                          ],
                          _RoundBtn('›', label: 'Дараах', onTap: atNow
                              ? null
                              : () => set(() {
                                    hp.anchor = shiftAnchor(hp.mode, hp.anchor!, 1);
                                    if (hp.anchor!.compareTo(todayStr()) > 0) hp.anchor = todayStr();
                                    hp.all = false;
                                    hp.step = 1;
                                  })),
                        ]),
                      ),
                      GridView.count(
                        crossAxisCount: 2,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: 1.55,
                        padding: EdgeInsets.zero,
                        children: [
                          for (final k in hkeys) _StatTile(k: k, value: nums[k]!, unit: units[k]!, sub: subs[k]!),
                        ],
                      ),
                      if (many) Padding(padding: const EdgeInsets.fromLTRB(2, 8, 2, 0), child: Text(s.elapsed > 0 ? '${s.elapsed} өдрөөс ${s.days} өдөр бүртгэлтэй' : 'Энэ хугацаа хараахан эхлээгүй', style: Z.ui(size: 11.5, weight: FontWeight.w600, color: Z.muted))),
                      if (many) _Chart(logs: p.logs, per: per, bar: bar, onBar: (i) => setState(() => bar = i), onMetric: (m) => set(() => hp.metric = m)),
                      if (!many)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            if (shown.isEmpty) Padding(padding: const EdgeInsets.only(top: 10, bottom: 4), child: Text('Энэ өдөр бүртгэл алга.', textAlign: TextAlign.center, style: Z.ui(size: 13, color: Z.muted))),
                            for (final l in shown) Padding(padding: const EdgeInsets.only(bottom: 6), child: logRow(l)),
                            if (list.length > shown.length) Center(child: TextLink('', bold: 'Бүгдийг харах (${list.length})', onTap: () => set(() => hp.all = true))),
                          ]),
                        ),
                    ]),
                  ),
          ),
        ),
      ]),
    );
  }
}

class _VacNote extends StatelessWidget {
  const _VacNote({required this.child, this.late = false});
  final Widget child;
  final bool late;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: late ? const Color(0xFFFFF1EC) : Z.card, borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          IconTile(icon: 'syringe', fg: late ? Z.danger : Color(ht['vaccine']!.c), bg: late ? const Color(0xFFFFE0D6) : Color(ht['vaccine']!.bg)),
          const SizedBox(width: 10),
          Expanded(child: DefaultTextStyle(style: Z.ui(size: 13, weight: FontWeight.w600, color: late ? Z.danger : Z.ink, height: 1.4), child: child)),
        ]),
      );
}

/// a pastel bento tile: the type on top with its icon in a white circle, today's amount big,
/// and a dark + to log another one
class _QuickBtn extends StatelessWidget {
  const _QuickBtn({required this.k, required this.value, required this.bg});
  final String k, value;
  final Color bg;
  @override
  Widget build(BuildContext context) {
    final t = ht[k]!;
    return Semantics(
      button: true,
      label: '${t.n} бүртгэх, өнөөдөр $value',
      child: Press(
        onTap: () => openLog(k, null),
        scale: .95,
        child: Container(
          height: 132,
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(26)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Padding(padding: const EdgeInsets.only(top: 4), child: Text(t.n.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 10.5, weight: FontWeight.w800, color: Z.muted, spacing: .6)))),
              Container(width: 38, height: 38, decoration: BoxDecoration(color: Z.card, shape: BoxShape.circle), alignment: Alignment.center, child: Ico(t.i, size: 19, color: Z.pine)),
            ]),
            const Spacer(),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              transitionBuilder: (c, a) => ScaleTransition(scale: a, alignment: Alignment.centerLeft, child: c),
              child: Text(value, key: ValueKey(value), maxLines: 1, style: Z.ui(size: 25, weight: FontWeight.w800, color: Z.ink, spacing: -1, height: 1.1)),
            ),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(child: Text('Өнөөдөр', style: Z.ui(size: 11.5, weight: FontWeight.w600, color: Z.muted))),
              Container(width: 28, height: 28, decoration: BoxDecoration(color: Z.pine, shape: BoxShape.circle), alignment: Alignment.center, child: Ico('plus', size: 15, color: Z.onPine)),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _RoundBtn extends StatelessWidget {
  const _RoundBtn(this.text, {required this.onTap, required this.label});
  final String text, label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: Press(
          onTap: onTap,
          child: Opacity(
            opacity: onTap == null ? .3 : 1,
            child: Container(width: 36, height: 36, decoration: BoxDecoration(color: Z.mint, shape: BoxShape.circle), alignment: Alignment.center, child: Text(text, style: Z.ui(size: 18, weight: FontWeight.w800, color: Z.pine, height: 1))),
          ),
        ),
      );
}

/// the colour of a log type's marks (chart bars, the dot on its tile): navy disappears on a dark page, so sky blue there
Color _mark(String k) => Z.dark ? Z.lime : Color(ht[k]!.c);

class _StatTile extends StatelessWidget {
  const _StatTile({required this.k, required this.value, required this.unit, required this.sub});
  final String k, unit, sub;
  final int value;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: Z.mint, borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(color: _mark(k), shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Flexible(child: Text(ht[k]!.n.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 10.5, weight: FontWeight.w800, color: Z.muted, spacing: .4))),
          ]),
          const SizedBox(height: 2),
          TweenAnimationBuilder<double>(
            tween: Tween(end: value.toDouble()),
            duration: const Duration(milliseconds: 520),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => Text('${num0(v.round(), 0)} $unit', style: Z.ui(size: 20, weight: FontWeight.w800, spacing: -.4)),
          ),
          Expanded(child: Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: Z.ui(size: 11.5, color: Z.muted, height: 1.35))),
        ]),
      );
}

/// one series at a time (single hue), so no legend: the metric chips name it
class _Chart extends StatelessWidget {
  const _Chart({required this.logs, required this.per, required this.bar, required this.onBar, required this.onMetric});
  final List<HealthLog> logs;
  final Period per;
  final int? bar;
  final ValueChanged<int?> onBar;
  final ValueChanged<String> onMetric;
  @override
  Widget build(BuildContext context) {
    final k = hp.metric;
    final pp = parts(per.from);
    final n = hp.mode == 'month' ? daysIn(pp[0], pp[1]) : 12;
    final vals = List<double>.filled(n, 0);
    for (final l in logs) {
      if (l.type != k || l.date.compareTo(per.from) < 0 || l.date.compareTo(per.to) > 0) continue;
      final q = parts(l.date);
      vals[hp.mode == 'month' ? q[2] - 1 : q[1] - 1] += metricVal(l, k);
    }
    final mx = vals.reduce(max);
    final top = mx > 0 ? niceMax(mx) : (k == 'food' ? 100.0 : k == 'walk' ? 30.0 : 2.0);
    final total = vals.fold(0.0, (a, b) => a + b);
    final u = ht[k]!.unit;
    final when = bar == null ? '' : hp.mode == 'month' ? '${mon(pp[1])}ын ${bar! + 1}' : '${pp[0]} оны ${mon(bar! + 1)}';
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 30,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final x in hkeys) ...[
              Press(
                onTap: () => onMetric(x),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 350),
                  height: 30,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(color: x == k ? Z.lime : Colors.transparent, borderRadius: BorderRadius.circular(15), border: Border.all(color: x == k ? Z.lime : Z.line, width: 1.5)),
                  alignment: Alignment.center,
                  child: Text(ht[x]!.m, style: Z.ui(size: 12, weight: FontWeight.w700, color: x == k ? Z.navy : Z.pine)),
                ),
              ),
              const SizedBox(width: 6),
            ],
          ]),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 20,
          child: Text.rich(
            bar == null
                ? TextSpan(children: [const TextSpan(text: 'Нийт: '), TextSpan(text: '${num0(total, 2)} $u', style: TextStyle(color: Z.ink, fontWeight: FontWeight.w800)), const TextSpan(text: ' · баганыг дарж харна')])
                : TextSpan(children: [TextSpan(text: '$when: '), TextSpan(text: '${num0(vals[bar!], 2)} $u', style: TextStyle(color: Z.ink, fontWeight: FontWeight.w800))]),
            style: Z.ui(size: 13, weight: FontWeight.w600, color: Z.muted),
          ),
        ),
        LayoutBuilder(builder: (context, c) {
          final w = c.maxWidth, h = w * 132 / 320;
          return GestureDetector(
            onTapDown: (d) {
              final sc = w / 320, cw = (320 - 30 - 8) / n;
              final i = ((d.localPosition.dx / sc - 30) / cw).floor();
              onBar(i >= 0 && i < n ? (i == bar ? null : i) : null);
            },
            child: TweenAnimationBuilder<double>(
              key: ValueKey('${hp.mode}${per.from}$k'),
              tween: Tween(begin: 0, end: 1),
              duration: Duration(milliseconds: 700 + n * (hp.mode == 'month' ? 12 : 30)),
              builder: (_, g, _) => CustomPaint(size: Size(w, h), painter: _Bars(vals, top, _mark(k), bar, g, hp.mode == 'month' ? [1, 5, 10, 15, 20, 25, n] : List.generate(12, (i) => i + 1))),
            ),
          );
        }),
      ]),
    );
  }
}

class _Bars extends CustomPainter {
  _Bars(this.vals, this.top, this.color, this.on, this.grow, this.ticks);
  final List<double> vals;
  final double top, grow;
  final Color color;
  final int? on;
  final List<int> ticks;
  @override
  void paint(Canvas canvas, Size size) {
    final sc = size.width / 320;
    canvas.scale(sc);
    const l = 30.0, r = 8.0, t = 10.0, b = 18.0, h = 132.0, w = 320.0;
    const ch = h - t - b;
    final n = vals.length, cw = (w - l - r) / n, bw = max(2.0, cw - 2);
    final grid = Paint()..color = Z.pine.withValues(alpha: .1);
    canvas.drawLine(const Offset(l, t), const Offset(w, t), grid);
    canvas.drawLine(const Offset(l, t + ch / 2), const Offset(w, t + ch / 2), grid);
    canvas.drawLine(const Offset(l, t + ch), const Offset(w, t + ch), grid..color = Z.pine.withValues(alpha: .2));
    void label(String s, double x, double y, TextAlign a) {
      final tp = TextPainter(text: TextSpan(text: s, style: Z.ui(size: 9, color: Z.pine.withValues(alpha: .6))), textDirection: TextDirection.ltr)..layout();
      final dx = a == TextAlign.right ? x - tp.width : x - tp.width / 2;
      tp.paint(canvas, Offset(dx, y - tp.height + 2));
    }

    label(num0(top, 0), l - 4, t + 4, TextAlign.right);
    label(num0(top / 2, 1), l - 4, t + ch / 2 + 4, TextAlign.right);
    label('0', l - 4, t + ch + 4, TextAlign.right);
    for (var i = 0; i < n; i++) {
      final v = vals[i];
      if (v <= 0) continue;
      // bars spring up from the baseline one after another
      final local = ((grow * (n * .04 + 1) - i * .04)).clamp(0.0, 1.0);
      final e = Z.spring.transform(local);
      final full = max(2.0, v / top * ch);
      final hh = full * e;
      if (hh <= 0) continue;
      final x = l + i * cw + (cw - bw) / 2, yb = t + ch;
      final rad = min(4.0, min(bw / 2, hh));
      final rr = RRect.fromRectAndCorners(Rect.fromLTWH(x, yb - hh, bw, hh), topLeft: Radius.circular(rad), topRight: Radius.circular(rad));
      canvas.drawRRect(rr, Paint()..color = color.withValues(alpha: on == null || on == i ? 1 : .35));
    }
    if (on != null) {
      final x = l + on! * cw + cw / 2;
      canvas.drawLine(Offset(x, t), Offset(x, t + ch), Paint()..color = Z.ink.withValues(alpha: .12));
    }
    for (final tk in ticks) {
      label('$tk', l + (tk - 1) * cw + cw / 2, h - 4, TextAlign.center);
    }
  }

  @override
  bool shouldRepaint(_Bars o) => true;
}

/* ---------- add / edit one log entry ---------- */
void openLog(String? type, String? id) {
  final p = st.curPet;
  if (p == null) return;
  openSheet('log', (_) => _LogSheet(pet: p, type: type, id: id));
}

class _LogSheet extends StatefulWidget {
  const _LogSheet({required this.pet, this.type, this.id});
  final Pet pet;
  final String? type, id;
  @override
  State<_LogSheet> createState() => _LogSheetState();
}

class _LogSheetState extends State<_LogSheet> {
  late final HealthLog? old = widget.id == null ? null : widget.pet.logs.where((l) => l.id == widget.id).firstOrNull;
  late String k = old?.type ?? widget.type ?? 'food';
  late String date, time, due;
  final amount = TextEditingController(), name = TextEditingController(), minutes = TextEditingController(), km = TextEditingController(), dose = TextEditingController(), note = TextEditingController();
  String openP = '', badF = '';
  int tries = 0;

  @override
  void initState() {
    super.initState();
    final o = old;
    final d0 = o?.date ?? (hp.mode == 'day' ? (hp.anchor ?? todayStr()) : todayStr());
    date = isDate(d0) && d0.compareTo(todayStr()) <= 0 ? d0 : todayStr();
    time = RegExp(r'^\d{2}:\d{2}$').hasMatch(o?.time ?? '') ? o!.time : nowHM();
    due = o != null && o.type == 'vaccine' && isDate(o.due) ? o.due : '';
    if (o != null) {
      note.text = o.note;
      if (o.type == 'food') amount.text = '${o.amount ?? ''}';
      if (o.type == 'walk') {
        minutes.text = '${o.minutes ?? ''}';
        if (o.km > 0) km.text = num0(o.km, 2).replaceAll(',', '');
      }
      name.text = o.name;
      dose.text = o.dose;
    }
  }

  void bad(String f) => setState(() {
        badF = f;
        tries++;
      });

  void submit() {
    final p = widget.pet;
    if (!isDate(date) || date.compareTo(todayStr()) > 0) return bad('date');
    final rec = HealthLog(id: old?.id ?? uuid(), type: k, date: date, time: time, note: note.text.trim(), synced: old?.synced ?? false, dirty: true);
    if (k == 'food') {
      final a = int.tryParse(amount.text) ?? 0;
      if (a <= 0) return bad('amount');
      rec.amount = a;
      rec.name = name.text.trim();
    }
    if (k == 'walk') {
      final m = int.tryParse(minutes.text) ?? 0;
      if (m <= 0) return bad('minutes');
      final kv = km.text.trim();
      if (kv.isNotEmpty && (double.tryParse(kv) ?? -1) < 0) return bad('km');
      rec.minutes = m;
      rec.km = kv.isEmpty ? 0 : (double.parse(kv) * 100).round() / 100;
    }
    if (k == 'med') {
      if (name.text.trim().isEmpty) return bad('name');
      rec.name = name.text.trim();
      rec.dose = dose.text.trim();
    }
    if (k == 'vaccine') {
      if (name.text.trim().isEmpty) return bad('name');
      if (due.isNotEmpty && due.compareTo(date) <= 0) return bad('due');
      rec.name = name.text.trim();
      rec.due = due;
    }
    final before = p.logs.toList();
    if (old != null) {
      p.logs[p.logs.indexOf(old!)] = rec;
    } else {
      p.logs.add(rec);
    }
    if (!st.save()) {
      p.logs = before;
      toast('Утасны санах ой дүүрсэн тул хадгалж чадсангүй.');
      return;
    }
    st.pushItems();
    closeSheet();
    st.changed();
    toast(old != null ? 'Бүртгэл шинэчлэгдлээ.' : '${ht[k]!.n} бүртгэгдлээ.');
  }

  String plusYear(String s) {
    final q = parts(s);
    return '${q[0] + 1}-${pad2(q[1])}-${pad2(min(q[2], daysIn(q[0] + 1, q[1])))}';
  }

  @override
  Widget build(BuildContext context) {
    final digits = [FilteringTextInputFormatter.digitsOnly];
    final dec = [FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')), TextInputFormatter.withFunction((o, n) => n.copyWith(text: n.text.replaceAll(',', '.')))];
    ZField f(String key, String label, TextEditingController c, {String hint = '', String err = '', int? max, TextInputType? kb, List<TextInputFormatter>? fm}) => ZField(
          key: ValueKey('$key$tries${badF == key}'), label: label, controller: c, hint: hint, error: err, bad: badF == key, maxLength: max, keyboard: kb, formatters: fm,
          onChanged: (_) {
            if (badF == key) setState(() => badF = '');
          },
        );
    final hhmm = time.split(':').map(int.parse).toList();
    return SheetBody(
      title: old != null ? 'Бүртгэл засах' : '${widget.pet.name} · бүртгэл нэмэх',
      children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final x in hkeys)
            Opt(label: ht[x]!.n, on: x == k, leading: IconTile(icon: ht[x]!.i, fg: Color(ht[x]!.c), bg: Color(ht[x]!.bg), size: 28, radius: 9), onTap: () => setState(() {
                  k = x;
                  badF = '';
                  if (openP == 'due') openP = '';
                })),
        ]),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: FieldBox(
              key: ValueKey('d$tries${badF == 'date'}'),
              label: 'Огноо',
              bad: badF == 'date',
              error: 'Өнөөдөр эсвэл өмнөх өдөр сонгоно уу.',
              child: PillButton(text: prettyDate(date), open: openP == 'date', onTap: () => setState(() => openP = openP == 'date' ? '' : 'date')),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: FieldBox(label: 'Цаг', child: PillButton(text: time, open: openP == 'time', onTap: () => setState(() => openP = openP == 'time' ? '' : 'time')))),
        ]),
        // the date wheels (only the panel; the pill is above)
        if (openP == 'date')
          _DateWheels(value: date, onChanged: (v) => setState(() {
                date = v;
                badF = '';
              }), onDone: () => setState(() => openP = ''), left: [TextLink('Өнөөдөр', onTap: () => setState(() => date = todayStr()))]),
        WheelPanel(
          open: openP == 'time',
          sep: ':',
          wheels: [
            WheelSpec(count: 24, index: hhmm[0], label: pad2, onPick: (i) => setState(() => time = '${pad2(i)}:${pad2(hhmm[1])}')),
            WheelSpec(count: 60, index: hhmm[1], label: pad2, onPick: (i) => setState(() => time = '${pad2(hhmm[0])}:${pad2(i)}')),
          ],
          left: [TextLink('Одоо', onTap: () => setState(() => time = nowHM()))],
          onDone: () => setState(() => openP = ''),
        ),
        const SizedBox(height: 8),
        ...switch (k) {
          'food' => [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: f('amount', 'Хэмжээ (гр)', amount, hint: '150', err: '1-ээс их тоо оруулна уу.', max: 5, kb: TextInputType.number, fm: digits)),
                const SizedBox(width: 10),
                Expanded(child: f('name', 'Хоол (заавал биш)', name, hint: 'Хуурай хоол', max: 30)),
              ]),
            ],
          'walk' => [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: f('minutes', 'Хугацаа (мин)', minutes, hint: '30', err: '1-ээс их тоо оруулна уу.', max: 4, kb: TextInputType.number, fm: digits)),
                const SizedBox(width: 10),
                Expanded(child: f('km', 'Зай (км, заавал биш)', km, hint: '2.5', err: 'Тоо оруулна уу.', max: 5, kb: const TextInputType.numberWithOptions(decimal: true), fm: dec)),
              ]),
            ],
          'med' => [
              f('name', 'Эм, тарианы нэр', name, hint: 'Жишээ: Шимэгчийн эм', err: 'Нэрийг оруулна уу.', max: 40),
              f('dose', 'Тун (заавал биш)', dose, hint: '1 шахмал', max: 30),
            ],
          _ => [
              f('name', 'Вакцины нэр', name, hint: 'Жишээ: Галзуу өвчний вакцин', err: 'Нэрийг оруулна уу.', max: 40),
              DateField(
                key: ValueKey('due$tries${badF == 'due'}'),
                label: 'Дараагийн тариа (заавал биш)',
                value: due,
                empty: 'Сонгох',
                ahead: 6,
                suggest: plusYear(date),
                clearable: true,
                todayBtn: false,
                bad: badF == 'due',
                error: 'Тарьсан өдрөөс хойш байх ёстой.',
                open: openP == 'due',
                onOpen: (v) => setState(() => openP = v ? 'due' : ''),
                onChanged: (v) => setState(() {
                  due = v;
                  if (badF == 'due') badF = '';
                }),
              ),
            ],
        },
        f('note', 'Тайлбар (заавал биш)', note, hint: 'Жишээ: сайн идсэн', max: 80),
        const SizedBox(height: 4),
        ZButton(old != null ? 'Хадгалах' : 'Бүртгэх', kind: BtnKind.book, onTap: submit),
        if (old != null) ...[
          const SizedBox(height: 10),
          SureButton(
            text: 'Энэ бүртгэлийг устгах',
            sureText: 'Дахин дарж устгана',
            onSure: () {
              final p = widget.pet;
              p.logs.removeWhere((l) => l.id == old!.id);
              st.dropItem('health_logs', id: old!.id, synced: old!.synced);
              st.save();
              st.pushItems();
              closeSheet();
              st.changed();
              toast('Бүртгэл устгагдлаа.');
            },
          ),
        ],
      ],
    );
  }
}

/// the Он / Сар / Өдөр wheels alone (for a pill that sits in a row with another field)
class _DateWheels extends StatelessWidget {
  const _DateWheels({required this.value, required this.onChanged, required this.onDone, this.left = const []});
  final String value;
  final ValueChanged<String> onChanged;
  final VoidCallback onDone;
  final List<Widget> left;
  @override
  Widget build(BuildContext context) {
    final t = parts(todayStr()), cur = parts(value);
    final y0 = t[0] - 30;
    String clamp(int y, int m, int d) {
      if (y == t[0] && m > t[1]) m = t[1];
      var maxD = daysIn(y, m);
      if (y == t[0] && m == t[1]) maxD = t[2];
      return '$y-${pad2(m)}-${pad2(d.clamp(1, maxD))}';
    }

    return WheelPanel(
      open: true,
      wheels: [
        WheelSpec(count: t[0] - y0 + 1, index: cur[0] - y0, label: (i) => '${y0 + i}', loop: false, flex: 3, onPick: (i) => onChanged(clamp(y0 + i, cur[1], cur[2]))),
        WheelSpec(count: 12, index: cur[1] - 1, label: (i) => '${i + 1}-р сар', flex: 4, disabled: (i) => cur[0] == t[0] && i + 1 > t[1], onPick: (i) => onChanged(clamp(cur[0], i + 1, cur[2]))),
        WheelSpec(count: 31, index: cur[2] - 1, label: (i) => '${i + 1}', flex: 2, disabled: (i) {
          var maxD = daysIn(cur[0], cur[1]);
          if (cur[0] == t[0] && cur[1] == t[1]) maxD = t[2];
          return i + 1 > maxD;
        }, onPick: (i) => onChanged(clamp(cur[0], cur[1], i + 1))),
      ],
      left: left,
      onDone: onDone,
    );
  }
}

/* ---------- food stock ---------- */
class FoodSection extends StatelessWidget {
  const FoodSection({super.key, required this.pet});
  final Pet pet;
  @override
  Widget build(BuildContext context) {
    final p = pet, o = st.foodOutlook(p);
    if (o != null) scheduleMicrotask(() => st.foodReminder(p)); // once a day a low bag goes in the bell
    final Widget body;
    if (o == null) {
      body = Press(
        onTap: () => openFoodSet(p),
        scale: .97,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(24)),
          child: Row(children: [
            IconTile(icon: 'bowl', fg: Z.orangeDeep, bg: Color(0x33899DFE), size: 46, radius: 15),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Хоолоо бүртгээрэй', style: Z.ui(size: 14, weight: FontWeight.w700, color: Z.pine)),
                const SizedBox(height: 2),
                Text('Уутны хэмжээг оруулбал хоол дуусахаас $foodLead хоногийн өмнө сануулж, нэг товчоор дахин захиална.', style: Z.ui(size: 12, color: Z.muted, height: 1.4)),
              ]),
            ),
          ]),
        ),
      );
    } else {
      final dl = o['daysLeft'] as int?;
      final low = dl != null && dl <= foodLead;
      final prod = o['product_id'] != null ? st.prodBy(o['product_id'].toString()) : null;
      final perDay = (o['perDay'] as num).toDouble();
      body = AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: low ? const Color(0x33899DFE) : Z.card, borderRadius: BorderRadius.circular(22), border: Border.all(color: low ? Z.orange.withValues(alpha: .45) : Colors.transparent, width: 1.5)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            IconTile(icon: 'bowl', fg: Z.orangeDeep, bg: Color(0x33899DFE), size: 46, radius: 15),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${o['product_name']}', style: Z.ui(size: 14, weight: FontWeight.w700, color: Z.pine)),
                const SizedBox(height: 2),
                Text('${fmtG(o['left'] as num)} үлдсэн · ${fmtG(o['pack_g'] as num)}-ийн уут · ${prettyDate('${o['opened']}')}-нд нээсэн', style: Z.ui(size: 12, color: Z.muted, height: 1.4)),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: SizedBox(
              height: 10,
              child: Stack(children: [
                Positioned.fill(child: ColoredBox(color: Z.mint)),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: (o['pct'] as num).toDouble().clamp(0, 1)),
                  duration: const Duration(milliseconds: 900),
                  curve: Z.ease,
                  builder: (_, v, _) => FractionallySizedBox(widthFactor: v, child: Container(decoration: BoxDecoration(color: low ? Z.orange : Z.pine, borderRadius: BorderRadius.circular(5)))),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 10),
          Text.rich(
            TextSpan(children: [
              if (dl == null) const TextSpan(text: 'Хооллолтоо эрүүл мэндийн хөтлөлд бичвэл хэдэн хоног хүрэхийг тооцоолно.')
              else if (dl <= 0) const TextSpan(text: 'Хоол дууссан байна', style: TextStyle(fontWeight: FontWeight.w800))
              else ...[const TextSpan(text: '≈ '), TextSpan(text: '$dl', style: TextStyle(fontWeight: FontWeight.w800, color: Z.ink)), const TextSpan(text: ' хоногт хүрнэ')],
              if (perDay > 0) TextSpan(text: ' · өдөрт ~${perDay.round()} гр'),
            ]),
            style: Z.ui(size: 13, weight: FontWeight.w600, color: low ? Z.orangeDeep : Z.muted),
          ),
          const SizedBox(height: 12),
          if (prod != null) ...[ZButton('Дахин захиалах · ${fmt(prod.price)}', icon: 'cart', kind: BtnKind.reorder, height: 50, onTap: () => reorderFood(p.id)), const SizedBox(height: 8)],
          ZButton('Шинэ уут нээсэн', kind: BtnKind.ghost, height: 46, onTap: () {
            final f = st.food[p.id]!;
            st.saveFood(p, {...f, 'opened': todayStr()});
            toast('Шинэ уут бүртгэгдлээ.');
          }),
        ]),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SecHead('Хоолны нөөц', right: o == null ? null : TextLink('', bold: 'Засах', onTap: () => openFoodSet(p))),
        body,
      ]),
    );
  }
}

void reorderFood(String petId) {
  final f = st.food[petId];
  final prod = f != null && f['product_id'] != null ? st.prodBy(f['product_id'].toString()) : null;
  if (prod == null) {
    toast('Энэ хоол одоо дэлгүүрт алга. Дэлгүүрээс өөр хоол сонгоно уу.');
    return;
  }
  closeSheet();
  st.addToCart(prod.id, 1);
  Future.delayed(const Duration(milliseconds: 350), openCart);
}

void openFoodSet(Pet p) => openSheet('food', (_) => _FoodSheet(pet: p));

class _FoodSheet extends StatefulWidget {
  const _FoodSheet({required this.pet});
  final Pet pet;
  @override
  State<_FoodSheet> createState() => _FoodSheetState();
}

class _FoodSheetState extends State<_FoodSheet> {
  late final cur = st.food[widget.pet.id];
  late final foods = st.products.where((x) => x.pack > 0 && x.pets.contains(widget.pet.k)).toList();
  late String pick = cur != null ? (cur!['product_id'] != null && foods.any((x) => x.id == cur!['product_id']) ? cur!['product_id'].toString() : 'own') : (foods.isNotEmpty ? foods.first.id : 'own');
  late String opened = cur != null && isDate('${cur!['opened']}') && '${cur!['opened']}'.compareTo(todayStr()) <= 0 ? '${cur!['opened']}' : todayStr();
  late final n = TextEditingController(text: cur != null && pick == 'own' ? '${cur!['product_name']}' : '');
  late final g = TextEditingController(text: cur != null && pick == 'own' ? '${cur!['pack_g']}' : '');
  String badF = '';
  int tries = 0;

  @override
  Widget build(BuildContext context) {
    final p = widget.pet;
    Widget row(String id, Widget th, String title, String sub) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Press(
            onTap: () => setState(() => pick = id),
            scale: .97,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(18), border: Border.all(color: pick == id ? Z.pine : Colors.transparent, width: 2)),
              child: Row(children: [
                SizedBox(width: 46, height: 46, child: th),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: Z.ui(size: 14, weight: FontWeight.w700, color: Z.pine)),
                    Text(sub, style: Z.ui(size: 12, color: Z.muted)),
                  ]),
                ),
                AnimatedScale(scale: pick == id ? 1 : 0, duration: const Duration(milliseconds: 350), curve: Z.spring, child: Container(width: 24, height: 24, decoration: BoxDecoration(color: Z.pine, shape: BoxShape.circle), alignment: Alignment.center, child: Ico('check', size: 13, color: Z.onPine))),
              ]),
            ),
          ),
        );
    return SheetBody(title: 'Хоолны нөөц', children: [
      Padding(padding: const EdgeInsets.only(bottom: 12), child: Text('${p.name} ямар хоол иддэг вэ? Уут дуусахаас $foodLead хоногийн өмнө сануулна.', textAlign: TextAlign.center, style: Z.ui(size: 13.5, color: Z.muted, height: 1.5))),
      for (final x in foods) row(x.id, ProductPic(x), x.n, '${fmtG(x.pack)} · ${fmt(x.price)}'),
      row('own', IconTile(icon: 'bowl', fg: Z.orangeDeep, bg: Color(0x33899DFE), size: 46, radius: 14), 'Өөр хоол', 'Нэр, хэмжээг өөрөө оруулна'),
      AnimatedSize(
        duration: const Duration(milliseconds: 300),
        child: pick != 'own'
            ? const SizedBox(width: double.infinity)
            : Column(children: [
                const SizedBox(height: 6),
                ZField(key: ValueKey('n$tries'), label: 'Хоолны нэр', controller: n, hint: 'Жишээ: Royal Canin Adult', maxLength: 60, bad: badF == 'n', error: 'Нэрээ оруулна уу.'),
                ZField(key: ValueKey('g$tries'), label: 'Уутны хэмжээ (гр)', controller: g, hint: '3000', maxLength: 6, keyboard: TextInputType.number, formatters: [FilteringTextInputFormatter.digitsOnly], bad: badF == 'g', error: '50-аас 100,000 грамм.'),
              ]),
      ),
      const SizedBox(height: 6),
      DateField(label: 'Уутыг нээсэн өдөр', value: opened, back: 2, onChanged: (v) => setState(() => opened = v)),
      const SizedBox(height: 6),
      ZButton('Хадгалах', onTap: () {
        void bad(String f) => setState(() {
              badF = f;
              tries++;
            });
        if (!isDate(opened) || opened.compareTo(todayStr()) > 0) return;
        Map<String, dynamic> f;
        if (pick == 'own') {
          final name = n.text.trim(), grams = int.tryParse(g.text) ?? 0;
          if (name.isEmpty) return bad('n');
          if (grams < 50 || grams > 100000) return bad('g');
          f = {'product_id': null, 'product_name': name, 'pack_g': grams, 'opened': opened};
        } else {
          final x = st.prodBy(pick)!;
          f = {'product_id': x.id, 'product_name': x.n, 'pack_g': x.pack, 'opened': opened};
        }
        st.saveFood(p, f);
        closeSheet();
        toast('Хоолны нөөц хадгалагдлаа.');
      }),
      if (cur != null) ...[
        const SizedBox(height: 10),
        ZButton('Хоолны нөөцийг устгах', kind: BtnKind.ghost, onTap: () {
          st.saveFood(p, null);
          closeSheet();
          toast('Хоолны нөөцийг устгалаа.');
        }),
      ],
    ]);
  }
}

/* ---------- memo: notes per pet that can be ticked off ---------- */
class MemoSection extends StatefulWidget {
  const MemoSection({super.key, required this.pet});
  final Pet pet;
  @override
  State<MemoSection> createState() => _MemoSectionState();
}

class _MemoSectionState extends State<MemoSection> with SingleTickerProviderStateMixin {
  final input = TextEditingController();
  late final shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 320));
  String f = 'all';
  final sure = <String>{};
  final fresh = <String>{};

  @override
  void dispose() {
    shake.dispose();
    input.dispose();
    super.dispose();
  }

  void add() {
    final text = input.text.trim();
    if (text.isEmpty) {
      shake.forward(from: 0);
      return;
    }
    final m = Memo(id: uuid(), text: text, at: DateTime.now().millisecondsSinceEpoch, date: todayStr());
    widget.pet.memos.add(m);
    if (!st.save()) {
      widget.pet.memos.remove(m);
      toast('Утасны санах ой дүүрсэн тул хадгалж чадсангүй.');
      return;
    }
    st.pushItems();
    fresh.add(m.id);
    setState(() {
      if (f == 'done') f = 'all';
      input.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.pet;
    final open = p.memos.where((x) => !x.done).length, done = p.memos.length - open;
    final list = p.memos.where((x) => f == 'all' || (f == 'open' ? !x.done : x.done)).toList()
      ..sort((a, b) => a.done != b.done ? (a.done ? 1 : -1) : b.at.compareTo(a.at));
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SecHead('Тэмдэглэл',
            right: Text.rich(
              TextSpan(children: [
                TextSpan(text: '$open', style: TextStyle(color: Z.pine, fontWeight: FontWeight.w800)),
                const TextSpan(text: ' хийх · '),
                TextSpan(text: '$done', style: TextStyle(color: Z.pine, fontWeight: FontWeight.w800)),
                const TextSpan(text: ' чагталсан'),
              ]),
              style: Z.ui(size: 12, weight: FontWeight.w700, color: Z.muted),
            )),
        AnimatedBuilder(
          animation: shake,
          builder: (_, child) => Transform.translate(offset: Offset(sin(shake.value * pi * 4) * 6 * (1 - shake.value), 0), child: child),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
            decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(18)),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: input,
                  maxLength: 200,
                  onSubmitted: (_) => add(),
                  textInputAction: TextInputAction.done,
                  style: Z.ui(size: 14),
                  decoration: InputDecoration(isDense: true, counterText: '', border: InputBorder.none, hintText: 'Жишээ: Баасан гарагт малын эмчид үзүүлэх', hintStyle: Z.ui(size: 14, color: Z.pine.withValues(alpha: .45))),
                ),
              ),
              Semantics(
                button: true,
                label: 'Тэмдэглэл нэмэх',
                child: Press(
                  onTap: add,
                  scale: .88,
                  child: Container(width: 40, height: 40, decoration: BoxDecoration(color: Z.pine, borderRadius: BorderRadius.circular(12)), alignment: Alignment.center, child: Ico('plus', size: 20, color: Z.onPine)),
                ),
              ),
            ]),
          ),
        ),
        if (p.memos.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 8),
            child: Seg(
              items: [('all', 'Бүгд · ${p.memos.length}'), ('open', 'Хийх · $open'), ('done', 'Чагталсан · $done')],
              value: f,
              onChanged: (k) => setState(() => f = k),
            ),
          ),
        AnimatedSize(
          duration: const Duration(milliseconds: 420),
          curve: Z.ease,
          alignment: Alignment.topCenter,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (p.memos.isNotEmpty && list.isEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Энэ шүүлтүүрт тэмдэглэл алга.', textAlign: TextAlign.center, style: Z.ui(size: 13, color: Z.muted))),
            for (final x in list)
              Padding(
                key: ValueKey(x.id),
                padding: const EdgeInsets.only(bottom: 6),
                child: fresh.remove(x.id) ? Rise(dy: -10, child: _memoItem(x)) : _memoItem(x),
              ),
          ]),
        ),
      ]),
    );
  }

  Widget _memoItem(Memo x) {
    final p = widget.pet;
    final armed = sure.contains(x.id);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 400),
      padding: const EdgeInsets.fromLTRB(10, 10, 6, 10),
      decoration: BoxDecoration(color: x.done ? Z.card.withValues(alpha: .6) : Z.card, borderRadius: BorderRadius.circular(16)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Semantics(
          button: true,
          checked: x.done,
          label: x.done ? 'Чагтыг болиулах' : 'Чагтлах',
          child: Press(
            onTap: () {
              setState(() {
                x.done = !x.done;
                x.doneDate = x.done ? todayStr() : '';
                x.dirty = true;
              });
              st.save();
              st.pushItems();
            },
            scale: .85,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              width: 28, height: 28,
              decoration: BoxDecoration(color: x.done ? Z.pine : Colors.transparent, borderRadius: BorderRadius.circular(9), border: Border.all(color: x.done ? Z.pine : Z.blue, width: 2)),
              alignment: Alignment.center,
              child: AnimatedScale(scale: x.done ? 1 : 0, duration: const Duration(milliseconds: 400), curve: Z.spring, child: Ico('check', size: 16, color: Z.onPine)),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 300),
              style: Z.ui(size: 14, weight: FontWeight.w600, color: x.done ? Z.muted : Z.ink, height: 1.4).copyWith(decoration: x.done ? TextDecoration.lineThrough : null, decorationColor: Z.muted),
              child: Text(x.text),
            ),
            const SizedBox(height: 2),
            Text('${prettyDate(x.date)} нэмсэн${x.done && x.doneDate.isNotEmpty ? ' · ${prettyDate(x.doneDate)} чагталсан' : ''}', style: Z.ui(size: 11, color: Z.muted)),
          ]),
        ),
        Semantics(
          button: true,
          label: armed ? 'Дахин дарж устгана' : 'Устгах',
          child: Press(
            onTap: () {
              if (!armed) {
                setState(() => sure.add(x.id));
                Future.delayed(const Duration(milliseconds: 2500), () {
                  if (mounted) setState(() => sure.remove(x.id));
                });
                return;
              }
              st.dropItem('memos', id: x.id, synced: x.synced);
              setState(() => p.memos.removeWhere((m) => m.id == x.id));
              st.save();
              st.pushItems();
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              width: 34, height: 34,
              decoration: BoxDecoration(color: armed ? Z.danger : Colors.transparent, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: Ico('close', size: 16, color: armed ? Colors.white : Z.muted),
            ),
          ),
        ),
      ]),
    );
  }
}

/* ---------- friends row ---------- */
class FriendsSection extends StatelessWidget {
  const FriendsSection({super.key, required this.pet});
  final Pet pet;
  @override
  Widget build(BuildContext context) {
    final p = pet;
    final fr = st.cloudOn ? st.friendsOf(p.id) : (friends: <(Map<String, dynamic>, PetCard)>[], incoming: <(Map<String, dynamic>, PetCard)>[], outgoing: <(Map<String, dynamic>, PetCard)>[]);
    final empty = fr.friends.isEmpty && fr.incoming.isEmpty && fr.outgoing.isEmpty;
    Widget av(Widget child, {double size = 62, bool add = false, bool pending = false}) => Opacity(
          opacity: pending ? .55 : 1,
          child: Container(
            width: size, height: size,
            decoration: BoxDecoration(
              color: add ? Colors.transparent : Z.card,
              shape: BoxShape.circle,
              border: Border.all(color: add ? Z.blue : Z.card, width: add ? 2 : 3),
              boxShadow: add ? null : const [BoxShadow(color: Color(0x24070F36), blurRadius: 16, offset: Offset(0, 8))],
            ),
            clipBehavior: Clip.antiAlias,
            alignment: Alignment.center,
            child: child,
          ),
        );
    Widget fcard(String name, String sub, Widget pic, VoidCallback onTap, {bool add = false, bool pending = false, int i = 0, int unread = 0}) => Rise(
          delay: 50 * i,
          child: Press(
            onTap: onTap,
            scale: .92,
            child: SizedBox(
              width: 74,
              child: Column(children: [
                Stack(clipBehavior: Clip.none, children: [
                  av(pic, add: add, pending: pending),
                  if (unread > 0) Positioned(right: -2, top: -2, child: CountDot(unread)),
                ]),
                const SizedBox(height: 4),
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 12, weight: FontWeight.w700)),
                if (sub.isNotEmpty) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 10.5, color: pending ? Z.orangeDeep : Z.muted)),
              ]),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SecHead('Найзууд', right: fr.friends.isNotEmpty ? Text('${fr.friends.length} найз', style: Z.ui(size: 12, weight: FontWeight.w700, color: Z.muted)) : null),
        if (empty)
          Press(
            onTap: () => openShare(p),
            scale: .97,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(24)),
              child: Row(children: [
                IconTile(icon: 'heart', fg: Z.pine, bg: Color(0x59899DFE), size: 46, radius: 15),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Найз нэмэх', style: Z.ui(size: 14, weight: FontWeight.w700, color: Z.pine)),
                    Text('${p.name}-ийн холбоосыг илгээгээд бусад амьтадтай найзлаарай', style: Z.ui(size: 12, color: Z.muted, height: 1.4)),
                  ]),
                ),
                Ico('plus', size: 20, color: Z.pine),
              ]),
            ),
          )
        else ...[
          for (final (i, (req, f)) in fr.incoming.indexed)
            Rise(
              delay: 50 * i,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: GestureDetector(
                  onTap: () => openRequest(req['id'].toString()),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
                    decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0x80899DFE), width: 2)),
                    child: Row(children: [
                      PetPic(photo: f.ph, k: f.k, size: 44),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(f.n, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 14, weight: FontWeight.w700)),
                          Text('${f.o} · найз болохыг хүсэж байна', maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 11.5, color: Z.muted)),
                        ]),
                      ),
                      Semantics(button: true, label: '${f.n}-ийн хүсэлтээс татгалзах', child: Press(onTap: () => st.respondReq(req['id'].toString(), false), child: Container(width: 40, height: 40, decoration: BoxDecoration(color: Z.mint, shape: BoxShape.circle), alignment: Alignment.center, child: Ico('close', size: 18, color: Z.muted)))),
                      const SizedBox(width: 6),
                      Semantics(button: true, label: '${f.n}-ийн хүсэлтийг зөвшөөрөх', child: Press(onTap: () => st.respondReq(req['id'].toString(), true), child: Container(width: 40, height: 40, decoration: BoxDecoration(color: Z.pine, shape: BoxShape.circle), alignment: Alignment.center, child: Ico('check', size: 18, color: Z.onPine)))),
                    ]),
                  ),
                ),
              ),
            ),
          SizedBox(
            height: 104,
            child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.only(top: 4), children: [
              fcard('Нэмэх', '', Ico('plus', size: 22, color: Z.pine), () => openShare(p), add: true),
              for (final (i, (req, f)) in fr.friends.indexed) ...[const SizedBox(width: 10), fcard(f.n, f.o.isNotEmpty ? f.o : st.petBy(f.k).n, PetPic(photo: f.ph, k: f.k, size: 56), () => st.chatUnread.containsKey(req['id']) ? openChat(req['id'].toString()) : openFriendCloud(req['id'].toString()), i: i + 1, unread: st.chatUnread[req['id']] ?? 0)],
              for (final (i, (req, f)) in fr.outgoing.indexed) ...[const SizedBox(width: 10), fcard(f.n, 'Хүлээгдэж буй', PetPic(photo: f.ph, k: f.k, size: 56), () => openFriendCloud(req['id'].toString()), pending: true, i: fr.friends.length + i + 1)],
            ]),
          ),
        ],
      ]),
    );
  }
}

/* ---------- add / edit a pet ---------- */
void openPetEdit(String? id) => openSheet('pet', (_) => _PetEdit(id: id));

class _PetEdit extends StatefulWidget {
  const _PetEdit({this.id});
  final String? id;
  @override
  State<_PetEdit> createState() => _PetEditState();
}

class _PetEditState extends State<_PetEdit> {
  late final Pet? p = widget.id == null ? null : st.profiles.where((x) => x.id == widget.id).firstOrNull;
  late String k = p?.k ?? (st.pets.isNotEmpty ? st.pets.first : 'dog');
  late String sex = p?.sex ?? '';
  late String birth = isDate(p?.birth) ? p!.birth : '';
  late final name = TextEditingController(text: p?.name ?? '');
  late final weight = TextEditingController(text: p?.weight ?? '');
  late final breed = TextEditingController(text: p?.breed ?? '');
  bool bad = false;
  int tries = 0;

  void save() {
    final n = name.text.trim();
    if (n.isEmpty) {
      setState(() {
        bad = true;
        tries++;
      });
      return;
    }
    final t = p ?? st.newProfile(k);
    t
      ..k = k
      ..name = n
      ..sex = sex
      ..birth = birth
      ..breed = breed.text.trim()
      ..weight = weight.text.trim()
      ..dirty = true;
    if (p == null) st.profiles.add(t);
    st.cur = t.id;
    st.pets = st.profiles.map((x) => x.k).toSet();
    st.save();
    unawaited(st.pushPet(t));
    closeSheet();
    st.changed();
    toast(p != null ? 'Мэдээлэл хадгалагдлаа.' : '$n нэмэгдлээ. Зургийг нь оруулаарай!');
  }

  @override
  Widget build(BuildContext context) {
    final p = this.p;
    return SheetBody(title: p != null ? 'Мэдээлэл засах' : 'Тэжээвэр амьтан нэмэх', children: [
      ZField(key: ValueKey('n$tries'), label: 'Нэр', controller: name, hint: 'Жишээ: Хоггий', maxLength: 24, bad: bad, error: 'Нэрийг нь оруулна уу.', onChanged: (_) {
        if (bad) setState(() => bad = false);
      }),
      const Lbl('Төрөл', top: 0),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final x in st.petTypes) Opt(label: x.n, on: x.k == k, leading: SizedBox(width: 30, height: 30, child: PetTypePic(x.k)), onTap: () => setState(() => k = x.k)),
      ]),
      const Lbl('Хүйс'),
      Row(children: [
        for (final s in ['Эр', 'Эм']) ...[
          if (s == 'Эм') const SizedBox(width: 8),
          Expanded(
            child: Press(
              onTap: () => setState(() => sex = sex == s ? '' : s),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                height: 48,
                decoration: BoxDecoration(color: sex == s ? Z.pine : Z.card, borderRadius: BorderRadius.circular(16)),
                alignment: Alignment.center,
                child: Text(s, style: Z.ui(size: 14, weight: FontWeight.w700, color: sex == s ? Z.onPine : Z.pine)),
              ),
            ),
          ),
        ],
      ]),
      const SizedBox(height: 14),
      DateField(label: 'Төрсөн өдөр', value: birth, back: 40, empty: 'Сонгох', clearable: true, onChanged: (v) => setState(() => birth = v)),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: ZField(label: 'Жин (кг)', controller: weight, hint: '4.5', maxLength: 5, keyboard: const TextInputType.numberWithOptions(decimal: true), formatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
            TextInputFormatter.withFunction((o, n) => n.copyWith(text: n.text.replaceAll(',', '.'))),
          ]),
        ),
        const SizedBox(width: 10),
        Expanded(child: ZField(label: 'Үүлдэр', controller: breed, hint: 'Жишээ: Хаски', maxLength: 30)),
      ]),
      const SizedBox(height: 4),
      ZButton(p != null ? 'Хадгалах' : 'Нэмэх', kind: BtnKind.book, onTap: save),
      if (p != null && p.photo.isNotEmpty) ...[
        const SizedBox(height: 10),
        ZButton('Зургийг устгах', kind: BtnKind.ghost, onTap: () {
          final oldPath = p.photoPath;
          p.photo = '';
          p.photoPath = '';
          st.save();
          st.pushPet(p).then((ok) {
            if (ok && oldPath.isNotEmpty) sb.storage.from('pet-photos').remove([oldPath]).then((_) {}, onError: (_) {});
          });
          closeSheet();
          st.changed();
          toast('Зураг устгагдлаа.');
        }),
      ],
      if (p != null && st.profiles.length > 1) ...[
        const SizedBox(height: 10),
        SureButton(
          text: 'Энэ тэжээврийг устгах',
          sureText: 'Дахин дарж ${p.name}-г устгана',
          note: '${p.name}-ийн зураг, эрүүл мэндийн хөтлөл, тэмдэглэл, найзууд бүгд бүрмөсөн устна. Дахин нэмсэн ч сэргэхгүй.',
          onSure: () {
            st.profiles.removeWhere((x) => x.id == p.id);
            st.cur = st.profiles.first.id;
            st.pets = st.profiles.map((x) => x.k).toSet();
            if (!st.pets.contains(st.filter)) st.filter = 'all';
            st.save();
            st.removePetCloud(p);
            closeSheet();
            st.changed();
            toast('${p.name} устгагдлаа.');
          },
        ),
      ],
    ]);
  }
}
