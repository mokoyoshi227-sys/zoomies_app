import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../care_score.dart';
import '../icons.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import '../widgets/glass_icon.dart';
import '../widgets/simple_graph.dart';
import 'chats.dart' show chatRoute;
import 'home.dart';

/* ---------- the care score: a gauge on Home, and a page with what it is made of ---------- */
String levelWord(CareLevel l) => switch (l) { CareLevel.good => 'Сайн', CareLevel.fair => 'Дунд', CareLevel.low => 'Анхаарах' };
(Color, Color) levelFill(CareLevel l) => switch (l) { CareLevel.good => glassGreen, CareLevel.fair => glassOrange, CareLevel.low => glassRed };

/// the level as an ink, readable on light and dark boxes
Color levelInk(CareLevel l) => switch (l) {
      CareLevel.good => Z.dark ? const Color(0xFF3EDB80) : const Color(0xFF0B7A57),
      CareLevel.fair => Z.dark ? const Color(0xFFFFB53D) : const Color(0xFFB0500B),
      CareLevel.low => Z.dangerInk,
    };

const _look = {
  'food': ('Хооллолт', 'food', glassOrange),
  'walk': ('Салхилуулалт', 'dogwalk', glassGreen),
  'vaccine': ('Вакцин', 'syringe', glassIndigo),
  'parasite': (parasiteName, 'pill', glassRed),
};

void logPart(CarePart p) => p.k == 'parasite' ? openLog('med', null, name: parasiteName) : openLog(p.k, null);

void openCare(Pet p) => navKey.currentState?.push(chatRoute(CarePage(p)));

/// three quarters of a ring filled up to the score, with the number in the middle
class CareGauge extends StatelessWidget {
  const CareGauge(this.score, {super.key, this.size = 190});
  final int? score;
  final double size;
  @override
  Widget build(BuildContext context) {
    final s = score, l = s == null ? null : careLevel(s);
    return Semantics(
      label: s == null ? 'Арчилгааны оноо хараахан алга' : 'Арчилгааны оноо $s, ${levelWord(l!)}',
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: (s ?? 0).toDouble()),
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 1100),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => SizedBox(
          width: size, height: size * .79,
          child: CustomPaint(
            painter: _Ring(v / 100, l == null ? null : levelFill(l), Z.pine.withValues(alpha: Z.dark ? .14 : .07), Z.card),
            child: Align(
              alignment: const Alignment(0, .3),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(s == null ? '–' : '${v.round()}', style: Z.ui(size: size * .24, weight: FontWeight.w800, color: Z.pine, spacing: -1.5, height: 1.1)),
                  Text(l == null ? 'Оноо алга' : levelWord(l), style: Z.ui(size: 13.5, weight: FontWeight.w700, color: l == null ? Z.muted : levelInk(l))),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Ring extends CustomPainter {
  const _Ring(this.part, this.fill, this.track, this.hole);
  final double part;
  final (Color, Color)? fill;
  final Color track, hole;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width * .068, r = size.width / 2 - w, c = Offset(size.width / 2, r + w), box = Rect.fromCircle(center: c, radius: r);
    const from = pi * 5 / 6, all = pi * 4 / 3;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w
      ..color = track;
    canvas.drawArc(box, from, all, false, p);
    if (fill == null || part <= 0) return;
    final to = all * part.clamp(0, 1);
    canvas.drawArc(box, from, to, false, p
      ..color = fill!.$2 // solid: the paint's own see-through would fade the shader too
      ..shader = LinearGradient(colors: [fill!.$1, fill!.$2]).createShader(box));
    final end = c + Offset.fromDirection(from + to, r);
    canvas
      ..drawCircle(end, w * .95, Paint()..color = fill!.$2)
      ..drawCircle(end, w * .42, Paint()..color = hole);
  }

  @override
  bool shouldRepaint(_Ring o) => o.part != part || o.fill != fill || o.track != track || o.hole != hole;
}

/// the box on Home
class CareSection extends StatelessWidget {
  const CareSection({super.key, required this.pet});
  final Pet pet;
  @override
  Widget build(BuildContext context) {
    final s = careOf(pet, todayStr()), first = s.todos.firstOrNull;
    final say = s.score == null ? 'Хооллолт${pet.k == 'dog' ? ', салхилуулалтаа' : 'оо'} $careStart хоног бүртгэвэл оноо гарна.' : first != null ? '${first.todo}.' : 'Бүх зүйл цагтаа хийгдэж байна.';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SecHead('Арчилгааны оноо'),
        Press(
          onTap: () => openCare(pet),
          scale: .98,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
            decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(24)),
            child: Column(children: [
              CareGauge(s.score, key: ValueKey('g${pet.id}')),
              const SizedBox(height: 8),
              Text(say, textAlign: TextAlign.center, style: Z.ui(size: 13, weight: FontWeight.w600, color: Z.muted, height: 1.45)),
              const SizedBox(height: 12),
              Divider(height: 1, thickness: 1, color: Z.line),
              SizedBox(
                height: 48,
                child: Row(children: [
                  Expanded(child: Text('Дэлгэрэнгүй', style: Z.ui(size: 14, weight: FontWeight.w700, color: Z.pine))),
                  RotatedBox(quarterTurns: 3, child: Ico('chev', size: 17, color: Z.pine)),
                ]),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// the pet's photo on top; over it what the score is made of, what to do and the last month
class CarePage extends StatelessWidget {
  const CarePage(this.pet, {super.key});
  final Pet pet;
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Z.mint,
        body: ListenableBuilder(listenable: st, builder: (context, _) => LayoutBuilder(builder: _page)),
      );

  Widget _page(BuildContext context, BoxConstraints box) {
    final p = st.profiles.where((x) => x.id == pet.id).firstOrNull ?? pet, pad = MediaQuery.paddingOf(context), today = todayStr();
    final top = min(box.maxHeight * .34, min(box.maxWidth, 640.0) * .74), s = careOf(p, today), past = careHistory(p, today);
    final facts = [st.petBy(p.k).n, if (p.breed.isNotEmpty) p.breed, if (ageText(p.birth).isNotEmpty) ageText(p.birth), if (p.weight.isNotEmpty) '${p.weight} кг'].join(' · ');
    return Stack(children: [
      Positioned(
        left: 0, right: 0, top: 0, height: top + 34,
        child: ColoredBox(
          color: Z.blueSoft,
          child: p.photo.isNotEmpty ? netOrData(p.photo, fallback: Center(child: PetTypePic(p.k, size: top * .6))) : Padding(padding: EdgeInsets.only(top: pad.top), child: Center(child: PetTypePic(p.k, size: top * .62))),
        ),
      ),
      SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        child: Padding(
          padding: EdgeInsets.only(top: top),
          child: Container(
            width: double.infinity,
            constraints: BoxConstraints(minHeight: box.maxHeight - top),
            decoration: BoxDecoration(color: Z.mint, borderRadius: const BorderRadius.vertical(top: Radius.circular(34))),
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(16, 24, 16, 28 + pad.bottom),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: Z.ui(size: 28, weight: FontWeight.w800, color: Z.pine, spacing: -1, height: 1.15))),
                    Padding(padding: const EdgeInsets.fromLTRB(4, 3, 4, 16), child: Text(facts, style: Z.ui(size: 13.5, color: Z.muted))),
                    _box(Center(child: CareGauge(s.score, size: 200))),
                    const SizedBox(height: 10),
                    for (var i = 0; i < s.parts.length; i += 2) ...[
                      if (i > 0) const SizedBox(height: 10),
                      IntrinsicHeight(
                        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Expanded(child: _PartCard(s.parts[i])),
                          if (i + 1 < s.parts.length) ...[const SizedBox(width: 10), Expanded(child: _PartCard(s.parts[i + 1]))],
                        ]),
                      ),
                    ],
                    if (s.todos.isNotEmpty) ...[
                      const SizedBox(height: 24),
                      const SecHead('Юу хийх вэ'),
                      for (final t in s.todos) Padding(padding: const EdgeInsets.only(bottom: 8), child: _Todo(t)),
                    ],
                    if (past.length >= careStart) ...[
                      const SizedBox(height: 18),
                      SecHead('Сүүлийн ${past.length} хоног'),
                      _box(_graph(past)),
                    ],
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 18, 4, 0),
                      child: Text('Оноо зөвхөн таны бүртгэлээс бодогдоно. Энэ нь онош биш. Амьтны тань биеийн байдал өөрчлөгдвөл оноо өндөр байсан ч эмчид хандаарай.', style: Z.ui(size: 12.5, color: Z.muted, height: 1.5)),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
      Positioned(left: 16, top: pad.top + 12, child: CircleBtn(icon: 'left', label: 'Буцах', onTap: () => Navigator.of(context).maybePop())),
    ]);
  }

  Widget _box(Widget child) => Container(padding: const EdgeInsets.fromLTRB(12, 18, 12, 14), decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(24)), child: child);

  Widget _graph(List<(String, int)> past) {
    String day(int i) => '${parts(past[i].$1)[1]}/${parts(past[i].$1)[2]}';
    final n = past.length, step = max(1, ((n - 1) / 4).ceil());
    return SimpleGraph(
      values: [for (final (_, v) in past) v.toDouble()],
      count: n,
      top: 100,
      ticks: [for (var t = n; t > 0; t -= step) t],
      tick: (t) => day(t - 1),
      color: Z.chatInk,
      tip: (i) => (day(i), '${past[i].$2}'),
      label: 'Арчилгааны оноо, сүүлийн $n хоног',
    );
  }
}

/// one thing the score is made of; a tap logs another one
class _PartCard extends StatelessWidget {
  const _PartCard(this.p);
  final CarePart p;
  @override
  Widget build(BuildContext context) {
    final (name, icon, glass) = _look[p.k]!;
    final s = p.score, l = s == null ? null : careLevel(s);
    return Semantics(
      button: true,
      label: '$name бүртгэх',
      child: Press(
        onTap: () => logPart(p),
        scale: .97,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
          decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(24)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              SizedBox(width: 40, height: 40, child: Align(alignment: Alignment.bottomLeft, child: GlassIcon(icon, glass, size: 30, on: Z.card, calm: true))),
              const SizedBox(width: 6),
              Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(name, style: Z.ui(size: 13.5, weight: FontWeight.w700, color: Z.pine)))),
            ]),
            const SizedBox(height: 12),
            FittedBox(fit: BoxFit.scaleDown, child: Text(p.value.isEmpty ? '–' : p.value, style: Z.ui(size: 22, weight: FontWeight.w800, color: Z.pine, spacing: -.6, height: 1.2))),
            const SizedBox(height: 2),
            Text(l == null ? 'Бүртгэх' : levelWord(l), style: Z.ui(size: 13, weight: FontWeight.w800, color: l == null ? Z.chatInk : levelInk(l))),
            const SizedBox(height: 4),
            Text(p.note, maxLines: 3, overflow: TextOverflow.ellipsis, style: Z.ui(size: 12, color: Z.muted, height: 1.4)),
          ]),
        ),
      ),
    );
  }
}

class _Todo extends StatelessWidget {
  const _Todo(this.p);
  final CarePart p;
  @override
  Widget build(BuildContext context) {
    final (_, icon, glass) = _look[p.k]!;
    return Press(
      scale: .98,
      onTap: () {
        if (!p.vet) return logPart(p);
        Navigator.of(context).pop();
        st.go('vets');
      },
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
        decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(20)),
        child: Row(children: [
          SizedBox(width: 40, height: 40, child: Align(alignment: Alignment.bottomLeft, child: GlassIcon(icon, glass, size: 30, on: Z.card, calm: true))),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.todo, style: Z.ui(size: 13.5, weight: FontWeight.w600, height: 1.4)),
              Text(p.vet ? 'Эмчид цаг авах' : 'Бүртгэх', style: Z.ui(size: 12.5, weight: FontWeight.w800, color: Z.chatInk)),
            ]),
          ),
          const SizedBox(width: 8),
          RotatedBox(quarterTurns: 3, child: Ico('chev', size: 16, color: Z.muted)),
        ]),
      ),
    );
  }
}
