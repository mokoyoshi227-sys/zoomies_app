import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../care.dart';
import '../care_levels.dart';
import '../icons.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/match_hud.dart';
import '../widgets/pup.dart';
import 'care_match.dart';

/// The matching game from outside: a path of levels, and the level that is being played.
class MatchHome extends StatefulWidget {
  const MatchHome({super.key, required this.care, required this.onEnd});
  final Care care;
  final VoidCallback onEnd;
  @override
  State<MatchHome> createState() => MatchHomeState();
}

class MatchHomeState extends State<MatchHome> {
  int? playing;

  /// the level whose card is open
  int? asked;
  static const step = 98.0;
  ScrollController? scroll;

  int get now => min(widget.care.stars.length + 1, MatchLevel.count);

  @override
  void dispose() {
    scroll?.dispose();
    super.dispose();
  }

  /// back on the path, with the card of [level] open
  void _map([int? level]) => setState(() {
        playing = null;
        asked = level;
        scroll?.dispose();
        scroll = null; // the path opens at the newest level again
      });

  @override
  Widget build(BuildContext context) {
    final n = playing;
    if (n != null) return MatchGame(key: ValueKey(n), care: widget.care, level: MatchLevel(n), onMap: _map, onNext: () => _map(n + 1));
    final pad = MediaQuery.paddingOf(context), stars = widget.care.stars;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (done, _) {
        if (!done) asked != null ? setState(() => asked = null) : widget.onEnd();
      },
      child: Stack(children: [
        const Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _Sky()))),
        Positioned.fill(
          child: LayoutBuilder(builder: (context, b) {
            scroll ??= ScrollController(initialScrollOffset: ((now - 1) * step - b.maxHeight * .3).clamp(0.0, double.infinity));
            return ListView.builder(
              controller: scroll,
              reverse: true,
              padding: EdgeInsets.only(top: pad.top + 110, bottom: pad.bottom + 50),
              itemExtent: step,
              itemCount: MatchLevel.count,
              itemBuilder: (_, i) => _node(i + 1, b.maxWidth),
            );
          }),
        ),
        Positioned(
          left: 14, right: 14, top: pad.top + 10,
          child: Row(children: [
            CircleBtn(icon: 'close', size: 44, label: 'Тоглоомоос гарах', onTap: widget.onEnd),
            const Spacer(),
            Container(
              height: 40,
              padding: const EdgeInsets.fromLTRB(8, 0, 14, 0),
              decoration: BoxDecoration(color: Z.card.withValues(alpha: .94), borderRadius: BorderRadius.circular(20)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const StarPic(true, size: 28),
                const SizedBox(width: 5),
                Text('${stars.fold(0, (a, b) => a + b)} / ${MatchLevel.count * 3}', style: Z.ui(size: 14, weight: FontWeight.w800)),
              ]),
            ),
          ]),
        ),
        if (asked != null) _ask(asked!),
      ]),
    );
  }

  /// how far to the side level [n] lies
  double _side(int n, double w) => sin(n * .9) * min(w * .28, 150);

  Widget _node(int n, double w) {
    final stars = widget.care.stars, open = n <= now, done = n <= stars.length, here = n == now && !done, x = _side(n, w);
    return Stack(clipBehavior: Clip.none, children: [
      if (n < MatchLevel.count) Positioned.fill(child: CustomPaint(painter: _Path(w / 2 + x, w / 2 + _side(n + 1, w), n < now))),
      Positioned(
        left: w / 2 + x - 44, width: 88, top: 0, bottom: 0,
        child: Semantics(
          button: open,
          label: open ? '$n-р үе${done ? ', ${stars[n - 1]} од' : ''}' : '$n-р үе түгжээтэй',
          excludeSemantics: true,
          child: Press(
            onTap: open ? () => setState(() => asked = n) : null,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Container(
                width: here ? 68 : 58, height: here ? 68 : 58,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: here ? const [Color(0xFFFFDB57), Color(0xFFF7A400)] : done ? const [Color(0xFF35B8F8), Color(0xFF0673CC)] : const [Color(0xFFB9C6DC), Color(0xFF94A3C0)]),
                  border: Border.all(color: here ? const Color(0xFFFFF6D6) : done ? const Color(0xFFBDEEFF) : const Color(0xFFDDE5F2), width: 4),
                  boxShadow: const [BoxShadow(color: Color(0x40021B45), blurRadius: 8, offset: Offset(0, 4))],
                ),
                child: open ? Text('$n', style: Z.logo(size: here ? 28 : 23, color: here ? const Color(0xFF6B3A00) : Colors.white, height: 1)) : const Ico('lock', size: 22, color: Colors.white),
              ),
              if (done)
                Transform.translate(
                  offset: const Offset(0, -9),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [for (var i = 0; i < 3; i++) StarPic(i < stars[n - 1], size: 24)]),
                ),
            ]),
          ),
        ),
      ),
      // the puppy waits beside the newest level
      if (here)
        Positioned(
          left: w / 2 + x + (x > 0 ? -118 : 44), width: 74, top: 10, height: 74,
          child: IgnorePointer(
            child: Container(
              decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFF0A3F8F), border: Border.all(color: const Color(0xFF16B4F2), width: 5)),
              child: Center(child: PupPic(wear: widget.care.wear, head: true, size: 58)),
            ),
          ),
        ),
    ]);
  }

  Widget _ask(int n) {
    final level = MatchLevel(n), had = n <= widget.care.stars.length ? widget.care.stars[n - 1] : 0;
    return MatchCard(title: '$n-р үе', children: [
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [for (var i = 0; i < 3; i++) StarPic(i < had, size: 42)]),
      const SizedBox(height: 10),
      Text('Цуглуулах нь', textAlign: TextAlign.center, style: Z.ui(size: 13, color: Z.muted)),
      const SizedBox(height: 7),
      GoalRow(level.goals),
      const SizedBox(height: 10),
      Text('${level.moves} нүүдэл', textAlign: TextAlign.center, style: Z.ui(size: 17, weight: FontWeight.w800)),
      const SizedBox(height: 6),
      Text(
        level.ice.isEmpty ? 'Зэргэлдээ хоёрын байрыг гүйлгэж сольж, 3 ба түүнээс олон ижлийг нийлүүлээрэй.' : 'Мөстэй нүдэн дээр ижлийг нийлүүлбэл мөс хайлна. Зузаан мөсийг хоёр удаа хайлуулна.',
        textAlign: TextAlign.center,
        style: Z.ui(size: 13, color: Z.muted, height: 1.4),
      ),
      const SizedBox(height: 16),
      ZButton('Эхлэх', onTap: () => setState(() => playing = n), height: 50),
      const SizedBox(height: 8),
      ZButton('Болих', kind: BtnKind.ghost, onTap: () => setState(() => asked = null), height: 48),
    ]);
  }
}

class _Sky extends CustomPainter {
  const _Sky();
  @override
  void paint(Canvas g, Size z) => matchSky(g, z);
  @override
  bool shouldRepaint(_Sky o) => false;
}

/// the dots from the middle of one level to the next one above it
class _Path extends CustomPainter {
  const _Path(this.from, this.to, this.gone);
  final double from, to;
  final bool gone;
  @override
  void paint(Canvas g, Size z) {
    final p = Paint()..color = gone ? const Color(0xFFFFFFFF) : const Color(0x8CFFFFFF);
    for (var i = 1; i < 8; i++) {
      g.drawCircle(Offset(from + (to - from) * i / 8, z.height * (.5 - i / 8)), 4.5, p);
    }
  }

  @override
  bool shouldRepaint(_Path o) => o.from != from || o.to != to || o.gone != gone;
}
