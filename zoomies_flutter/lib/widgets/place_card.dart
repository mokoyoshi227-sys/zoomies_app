import 'package:material_ui/material_ui.dart';

import '../icons.dart';
import '../store.dart';
import '../theme.dart';
import 'common.dart';
import 'peek_rating.dart';
import 'photo_page.dart';

/* ---------- the profile of a vet, a clinic or a shelter: the name, the stars, the numbers and a few words; its photo is on top (photo_page.dart) ---------- */

const starGold = Color(0xFFFFB627);
Color get _starOff => Z.dark ? const Color(0xFF3A4370) : const Color(0xFFDFE2EC);

/// "★ 4.8 (12)" for lists; nothing until somebody has rated
class ScoreLine extends StatelessWidget {
  const ScoreLine(this.kind, this.id, {super.key, this.top = 3});
  final String kind;
  final Object? id;
  final double top;
  @override
  Widget build(BuildContext context) {
    final s = st.scoreOf(kind, id);
    if (s.votes == 0) return const SizedBox.shrink();
    return Semantics(
      label: 'Үнэлгээ ${s.text}, ${s.votes} хүн үнэлсэн',
      excludeSemantics: true,
      child: Padding(
        padding: EdgeInsets.only(top: top),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Ico('starR', size: 14, color: starGold),
          const SizedBox(width: 4),
          Text(s.text, style: Z.ui(size: 12.5, weight: FontWeight.w800, color: Z.pine)),
          const SizedBox(width: 4),
          Text('(${s.votes})', style: Z.ui(size: 12.5, color: Z.muted)),
        ]),
      ),
    );
  }
}

/// five stars in a row, filled up to the average: 4.6 leaves the last one a little empty
class StarRow extends StatelessWidget {
  const StarRow(this.score, {super.key, this.size = 20});
  final double score, size;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < 5; i++)
          Padding(
            padding: EdgeInsets.only(right: i == 4 ? 0 : 2),
            child: Stack(children: [
              Ico('starR', size: size, color: _starOff),
              if (score > i) ClipRect(child: Align(alignment: Alignment.centerLeft, widthFactor: (score - i).clamp(0, 1).toDouble(), child: Ico('starR', size: size, color: starGold))),
            ]),
          ),
      ]);
}

class PlaceHead extends StatefulWidget {
  const PlaceHead({super.key, required this.kind, required this.row, this.facts = '', this.about = '', this.extra, this.status});

  /// 'vet', 'clinic' or 'shelter'
  final String kind;
  final Map<String, dynamic> row;

  /// one short line under the name; the longer text comes after the numbers
  final String facts, about;

  /// one more number: how many vets or animals
  final (int, String)? extra;

  /// open now, or not
  final Widget? status;
  @override
  State<PlaceHead> createState() => _PlaceHeadState();

}

class _PlaceHeadState extends State<PlaceHead> {
  bool open = false, busy = false;
  int? tapped; // shown at once, while the server is still saving it

  Future<void> rate(int? n) async {
    if (busy) return;
    setState(() {
      busy = true;
      tapped = n ?? 0;
    });
    final seen = Future<void>.delayed(const Duration(milliseconds: 650)); // the chosen star is seen before the stars close
    final err = await st.ratePlace(widget.kind, widget.row['id'], n);
    if (err == null) await seen;
    if (!mounted) return;
    setState(() {
      busy = false;
      tapped = null;
      if (err == null) open = false;
    });
    st.toast(err ?? (n == null ? 'Үнэлгээгээ буцаалаа.' : 'Үнэлгээ өгсөнд баярлалаа!'));
  }

  void toggle() {
    if (!st.cloudOn) return st.toast('Үнэлгээ өгөхийн тулд нэвтэрч орно уу.');
    setState(() => open = !open);
  }

  @override
  Widget build(BuildContext context) {
    final s = st.scoreOf(widget.kind, widget.row['id']);
    final name = (widget.row['name'] ?? '').toString();
    final can = st.hasRatings && !s.own;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (st.featOn(widget.row)) const Align(alignment: Alignment.centerLeft, child: FeatPill()),
      Text.rich(
        TextSpan(text: '$name\u00A0', children: const [
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(padding: EdgeInsets.only(left: 1), child: Ico('verified', size: 25, color: Z.blue)),
          ),
        ]),
        style: Z.ui(size: name.length > 16 ? 26 : 30, weight: FontWeight.w800, color: Z.pine, spacing: -1, height: 1.15),
      ),
      if (widget.facts.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(widget.facts, style: Z.ui(size: 13.5, color: Z.muted, height: 1.4))),
      if (widget.status != null) Padding(padding: const EdgeInsets.only(top: 9), child: Align(alignment: Alignment.centerLeft, child: widget.status)),
      if (st.hasRatings)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          // the button goes under the stars where there is no room beside them
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 10, runSpacing: 10, children: [
              Semantics(
                label: s.votes == 0 ? 'Үнэлгээ хараахан алга' : 'Үнэлгээ ${s.text}',
                excludeSemantics: true,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  StarRow(s.score, size: 24),
                  if (s.votes == 0) ...[const SizedBox(width: 9), Flexible(child: Text('Үнэлгээгүй', maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 13.5, color: Z.muted)))],
                ]),
              ),
              if (can) _pill(s.mine),
            ]),
          ),
        ),
      AnimatedSize(
        duration: const Duration(milliseconds: 320),
        curve: Z.ease,
        alignment: Alignment.topCenter,
        child: can && open ? _stars(s.mine) : const SizedBox(width: double.infinity),
      ),
      if (st.hasRatings || widget.extra != null) ...[
        const SizedBox(height: 18),
        CountRow([
          if (st.hasRatings) ...[(s.votes == 0 ? '–' : s.text, 'Үнэлгээ'), ('${s.votes}', 'Үнэлсэн')],
          if (widget.extra case final e?) ('${e.$1}', e.$2),
        ]),
      ],
      if (widget.about.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 18), child: Text(widget.about, style: Z.ui(size: 14.5, height: 1.5))),
      const SizedBox(height: 12),
    ]);
  }

  Widget _pill(int mine) => Semantics(
        button: true,
        label: mine == 0 ? 'Үнэлэх' : 'Таны үнэлгээ $mine од, өөрчлөх',
        excludeSemantics: true,
        child: Press(
          scale: .94,
          onTap: toggle,
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(color: Z.mint, borderRadius: BorderRadius.circular(22), border: Border.all(color: Z.line, width: 1.5)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (mine > 0) ...[const Ico('starR', size: 16, color: starGold), const SizedBox(width: 5)],
              Text(mine > 0 ? '$mine · Өөрчлөх' : 'Үнэлэх', style: Z.ui(size: 14, weight: FontWeight.w700, color: Z.pine)),
              if (mine == 0) ...[const SizedBox(width: 6), Ico('plus', size: 15, color: Z.pine)],
            ]),
          ),
        ),
      );

  Widget _stars(int mine) {
    final on = tapped ?? mine;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(children: [
        Container(height: 1, color: Z.line),
        const SizedBox(height: 12),
        Text(mine == 0 ? 'Хэдэн од өгөх вэ?' : 'Таны үнэлгээ', style: Z.ui(size: 13.5, weight: FontWeight.w700, color: Z.muted)),
        const SizedBox(height: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: PeekRating(
            value: on,
            enabled: !busy,
            labels: const ['Муу', 'Дунд', 'Сайн', 'Маш сайн', 'Гайхалтай'],
            activeColor: starGold,
            idleColor: _starOff,
            onChanged: rate,
          ),
        ),
        if (mine > 0) Padding(padding: const EdgeInsets.only(top: 2), child: TextLink('Үнэлгээгээ буцаах', onTap: () => rate(null))),
      ]),
    );
  }
}
