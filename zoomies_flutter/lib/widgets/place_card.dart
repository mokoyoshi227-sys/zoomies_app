import 'package:material_ui/material_ui.dart';

import '../icons.dart';
import '../store.dart';
import '../theme.dart';
import 'common.dart';

/* ---------- the profile of a vet, a clinic or a shelter: a big picture, the name, a few words and the stars ---------- */

const starGold = Color(0xFFFFB000);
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

class PlaceCard extends StatefulWidget {
  const PlaceCard({super.key, required this.kind, required this.row, required this.photo, required this.icon, this.about = '', this.extra});

  /// 'vet', 'clinic' or 'shelter'
  final String kind;
  final Map<String, dynamic> row;
  final String photo, icon, about;

  /// one more number beside the stars: how many vets or animals (icon, number, what it is)
  final (String, int, String)? extra;
  @override
  State<PlaceCard> createState() => _PlaceCardState();
}

class _PlaceCardState extends State<PlaceCard> {
  bool open = false, busy = false;
  int? tapped; // shown at once, while the server is still saving it

  Future<void> rate(int? n) async {
    if (busy) return;
    setState(() {
      busy = true;
      tapped = n;
    });
    final err = await st.ratePlace(widget.kind, widget.row['id'], n);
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
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(40), border: Border.all(color: Z.line, width: 1.5), boxShadow: Z.soft()),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(34),
          child: AspectRatio(
            aspectRatio: widget.photo.isEmpty ? 1.5 : 1,
            child: Container(
              color: Z.blueSoft,
              alignment: Alignment.center,
              child: widget.photo.isEmpty ? Ico(widget.icon, size: 72, color: Z.pine) : SizedBox.expand(child: netOrData(widget.photo, fallback: Center(child: Ico(widget.icon, size: 72, color: Z.pine)))),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(17, 16, 15, 15),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (st.featOn(widget.row)) const FeatPill(),
            Text.rich(
              TextSpan(text: name, children: [
                const WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Padding(padding: EdgeInsets.only(left: 6), child: Ico('verified', size: 21, color: Z.blue)),
                ),
              ]),
              style: Z.ui(size: 21, weight: FontWeight.w800, color: Z.pine, spacing: -.4, height: 1.2),
            ),
            if (widget.about.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(widget.about, style: Z.ui(size: 14.5, color: Z.muted, height: 1.4))),
            if (st.hasRatings)
              Semantics(
                label: s.votes == 0 ? 'Үнэлгээ хараахан алга' : 'Үнэлгээ ${s.text}',
                excludeSemantics: true,
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Row(children: [
                    StarRow(s.score),
                    const SizedBox(width: 8),
                    s.votes == 0 ? Text('Үнэлгээгүй', style: Z.ui(size: 13.5, color: Z.muted)) : Text(s.text, style: Z.ui(size: 15, weight: FontWeight.w800, color: Z.pine)),
                  ]),
                ),
              ),
            if (st.hasRatings || widget.extra != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: SizedBox(
                  width: double.infinity,
                  // the button goes under the numbers where there is no room beside them
                  child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 10, runSpacing: 10, children: [
                    Wrap(spacing: 14, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      if (st.hasRatings) _stat('users', '${s.votes}', '${s.votes} хүн үнэлсэн'),
                      if (widget.extra case final e?) _stat(e.$1, '${e.$2}', '${e.$2} ${e.$3}'),
                    ]),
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
          ]),
        ),
      ]),
    );
  }

  Widget _stat(String icon, String n, String label) => Semantics(
        label: label,
        excludeSemantics: true,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Ico(icon, size: 18, color: Z.muted),
          const SizedBox(width: 5),
          Text(n, style: Z.ui(size: 14, weight: FontWeight.w800, color: Z.pine)),
        ]),
      );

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
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 1; i <= 5; i++)
              Semantics(
                button: true,
                selected: i == on,
                label: '$i од',
                child: Press(
                  scale: .8,
                  onTap: () => rate(i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
                    child: AnimatedScale(
                      scale: i <= on ? 1 : .9,
                      duration: Duration(milliseconds: 180 + i * 45),
                      curve: Z.spring,
                      child: Ico('starR', size: 44, color: i <= on ? starGold : _starOff),
                    ),
                  ),
                ),
              ),
          ]),
        ),
        if (mine > 0) Padding(padding: const EdgeInsets.only(top: 2), child: TextLink('Үнэлгээгээ буцаах', onTap: () => rate(null))),
      ]),
    );
  }
}
