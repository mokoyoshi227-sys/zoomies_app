import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../care.dart';
import '../care_levels.dart';
import '../care_match.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/match_hud.dart';
import '../widgets/match_tile.dart';
import '../widgets/pup.dart';
import 'care_screen.dart';

/// One level of the matching game: a swipe (or two taps) swaps neighbours, three or more alike go. The goals have to
/// be collected before the moves run out; each move left over then gives points for the stars.
class MatchGame extends StatefulWidget {
  const MatchGame({super.key, required this.care, required this.level, required this.onMap, required this.onNext});
  final Care care;
  final MatchLevel level;
  final VoidCallback onMap, onNext;
  @override
  State<MatchGame> createState() => MatchGameState();
}

enum _Step { idle, swap, back, pop, fall, spare }

/// a piece on its way from the board to its goal above
class _Fly {
  _Fly(this.kind, this.from, this.goal, this.at);
  final int kind, goal;
  final Offset from;
  final double at;
}

class MatchGameState extends State<MatchGame> with SingleTickerProviderStateMixin {
  MatchLevel get level => widget.level;
  static const cols = MatchBoard.cols, rows = MatchBoard.rows;
  late final Ticker ticker = createTicker(_tick);
  final beat = Beat(), rnd = Random(), pose = PupPose();
  late MatchBoard board = _fresh();
  late Tally tally = Tally(level);
  MatchBoard _fresh() => MatchBoard(rnd, use: level.use, ice: level.ice);
  final bits = <Bit>[];
  final going = <(Piece, double)>[]; // pieces shrinking away, and since when
  final flashes = <(int, double)>[]; // where a power piece went off, and when
  final melts = <(int, double)>[]; // where ice broke, and when
  final flies = <_Fly>[];
  Duration last = Duration.zero;
  double t = 0, stepAt = 0, joyUntil = 0, touchedAt = 0, shuffledAt = -9;
  _Step _step = _Step.idle;
  (int, int)? moved;
  int chain = 0, score = 0, won = 0, stars = 0;
  late int left = level.moves;
  int? picked, downAt;
  Offset downPos = Offset.zero;

  /// '', 'pause', 'won' or 'lost': the card over the board
  String card = '';
  bool get over => card == 'won' || card == 'lost';
  (int, int)? tip;

  bool get resting => _step == _Step.idle;

  Size stage = Size.zero;
  Rect box = Rect.zero, hud = Rect.zero;
  double cell = 40;
  /// The blocks and the empty board as ready pictures, made once for each size: drawing more than fifty blocks anew
  /// on every frame is too slow for a phone.
  List<ui.Image>? pics, ice;
  ui.Image? back;
  double _made = 0;
  static const roomy = 1.0, edge = 26.0;
  void _pictures(double sharp) {
    final key = cell * sharp + (Z.dark ? .001 : 0);
    if (key == _made) return;
    _made = key;
    _drop();
    ui.Image make(double w, double h, void Function(Canvas) draw) {
      final r = ui.PictureRecorder(), g = Canvas(r)..scale(sharp);
      draw(g);
      final p = r.endRecording(), im = p.toImageSync(max(1, (w * sharp).ceil()), max(1, (h * sharp).ceil()));
      p.dispose();
      return im;
    }

    final w = cell * roomy;
    pics = [for (final id in tiles.take(6)) make(w, w, (g) => paintTile(g, id, Offset(w / 2, w / 2), cell * .92))];
    ice = [for (final n in const [1, 2]) make(w, w, (g) => paintIce(g, Offset(w / 2, w / 2), cell * .97, n))];
    back = make(box.width + edge * 2, box.height + edge * 2, (g) => _MatchPainter.board(g, const Offset(edge, edge) & box.size, cell));
  }

  void _drop() {
    for (final p in [...?pics, ...?ice]) {
      p.dispose();
    }
    back?.dispose();
    pics = ice = null;
    back = null;
  }

  Offset centre(num x, num y) => box.topLeft + Offset((x + .5) * cell, (y + .5) * cell);

  @override
  void initState() {
    super.initState();
    ticker.start();
  }

  @override
  void dispose() {
    ticker.dispose();
    beat.dispose();
    _drop();
    super.dispose();
  }

  void _buzz(Future<void> Function() how) {
    if (widget.care.buzz) how();
  }

  void again() => setState(() {
        board = _fresh();
        tally = Tally(level);
        for (final l in [going, flashes, melts, flies]) {
          l.clear();
        }
        _step = _Step.idle;
        score = won = chain = stars = 0;
        left = level.moves;
        picked = downAt = tip = moved = null;
        touchedAt = t;
        card = '';
      });

  void finish() {
    if (tally.done) {
      stars = level.starsFor(score);
      won = widget.care.passed(level.n, stars, score);
      card = 'won';
    } else {
      won = widget.care.failed();
      card = 'lost';
    }
    _buzz(HapticFeedback.mediumImpact);
  }

  /* ---------- fingers ---------- */
  int? _cellAt(Offset p) {
    final q = (p - box.topLeft) / cell;
    if (q.dx < 0 || q.dy < 0 || q.dx >= cols || q.dy >= rows) return null;
    return MatchBoard.cell(q.dx.floor(), q.dy.floor());
  }

  void down(Offset p) {
    touchedAt = t;
    tip = null;
    if (card != '' || _step != _Step.idle) return;
    final i = _cellAt(p), was = picked;
    downAt = i;
    downPos = p;
    if (i == null) {
      picked = null;
    } else if (was != null && MatchBoard.near(was, i)) {
      downAt = null;
      _swap(was, i);
    } else {
      picked = i;
      _buzz(HapticFeedback.selectionClick);
    }
  }

  void drag(Offset p) {
    final i = downAt, d = p - downPos;
    if (i == null || card != '' || _step != _Step.idle || max(d.dx.abs(), d.dy.abs()) < cell * .4) return;
    downAt = null;
    final wide = d.dx.abs() > d.dy.abs(), x = i % cols + (wide ? d.dx.sign.toInt() : 0), y = i ~/ cols + (wide ? 0 : d.dy.sign.toInt());
    if (x < 0 || y < 0 || x >= cols || y >= rows) return;
    _swap(i, MatchBoard.cell(x, y));
  }

  void _swap(int a, int b) {
    picked = null;
    final ok = board.canSwap(a, b);
    board.swap(a, b);
    moved = (a, b);
    stepAt = t;
    _step = ok ? _Step.swap : _Step.back;
    if (ok) {
      chain = 0;
      setState(() => left--);
    }
  }

  /* ---------- every frame ---------- */
  void _tick(Duration now) {
    final dt = ((now - last).inMicroseconds / 1e6).clamp(0.0, .05);
    last = now;
    if (stage.isEmpty || card == 'pause') return;
    t += dt;
    bits.removeWhere((b) => !b.step(dt));
    going.removeWhere((g) => t - g.$2 > .24);
    flashes.removeWhere((f) => t - f.$2 > .4);
    melts.removeWhere((f) => t - f.$2 > .35);
    flies.removeWhere((f) => t - f.at > flyFor);

    // every piece on its way to its own place
    var still = true;
    for (var i = 0; i < board.at.length; i++) {
      final p = board.at[i];
      if (p == null) continue;
      final x = (i % cols).toDouble(), y = (i ~/ cols).toDouble();
      p.x = (p.x - x).abs() < 7 * dt ? x : p.x + (x - p.x).sign * 7 * dt;
      if (_step == _Step.fall && p.y < y) {
        p.v += 42 * dt;
        p.y = min(y, p.y + p.v * dt);
      } else {
        p.y = (p.y - y).abs() < 7 * dt ? y : p.y + (y - p.y).sign * 7 * dt;
      }
      if (p.y == y) p.v = 0;
      if (p.x != x || p.y != y) still = false;
    }

    switch (_step) {
      case _Step.idle:
        break;
      case _Step.back:
        if (still) {
          if (moved != null) {
            board.swap(moved!.$1, moved!.$2); // it made no line: back again
            moved = null;
            _buzz(HapticFeedback.lightImpact);
          } else {
            _step = _Step.idle;
          }
        }
      case _Step.swap:
        if (still) _clear();
      case _Step.pop:
        if (t - stepAt > .2) {
          board.fall();
          _step = _Step.fall;
        }
      case _Step.fall:
        if (still) _clear();
      case _Step.spare:
        if (t - stepAt > .12) _spare();
    }
    if (_step != _Step.idle) touchedAt = t;
    if (_step == _Step.idle && !over && tip == null && t - touchedAt > 6) tip = board.hint();
    _pup(dt);
    beat.beat();
  }

  void _clear() {
    final b = board.clear(moved: moved, chain: ++chain);
    moved = null;
    if (b == null) {
      _step = _Step.idle;
      if (tally.done && left > 0) {
        _step = _Step.spare; // the moves left over turn into points
        stepAt = t + .35;
      } else if (tally.done || left <= 0) {
        setState(finish);
      } else if (board.shuffle()) {
        shuffledAt = t;
      }
      return;
    }
    _step = _Step.pop;
    stepAt = t;
    joyUntil = t + 1.1;
    _buzz(b.blasts.isNotEmpty || b.made.isNotEmpty ? HapticFeedback.mediumImpact : HapticFeedback.selectionClick);
    for (final (i, p) in b.gone) {
      final goal = tally.goal(p.kind);
      if (goal >= 0) flies.add(_Fly(p.kind, centre(i % cols, i ~/ cols), goal, t));
    }
    for (final i in b.cracked) {
      melts.add((i, t));
    }
    tally.take(b);
    var mid = Offset.zero;
    for (final (i, p) in b.gone) {
      going.add((p, t));
      final o = centre(i % cols, i ~/ cols);
      mid += o / b.gone.length.toDouble();
      for (var n = 0; n < 2; n++) {
        final a = rnd.nextDouble() * 2 * pi;
        bits.add(Bit('star', o, Offset(cos(a), sin(a)) * (50 + rnd.nextDouble() * 70), .45 + rnd.nextDouble() * .25, size: cell * .12));
      }
    }
    flashes.addAll([for (final i in b.blasts) (i, t)]);
    bits.add(Bit('text', mid, const Offset(0, -46), 1, text: chain > 1 ? '+${b.points}  x$chain' : '+${b.points}', size: chain > 1 ? 22 : 18));
    setState(() => score += b.points);
  }

  void _spare() {
    stepAt = t;
    if (left == 0) {
      _step = _Step.idle;
      return setState(finish);
    }
    joyUntil = t + 1;
    final at = box.topLeft + Offset(rnd.nextDouble() * box.width, rnd.nextDouble() * box.height * .8);
    for (var n = 0; n < 6; n++) {
      final a = n * pi / 3;
      bits.add(Bit('star', at, Offset(cos(a), sin(a)) * 90, .6, size: cell * .16));
    }
    bits.add(Bit('text', at, const Offset(0, -40), .8, text: '+${MatchLevel.spare}', size: 20));
    _buzz(HapticFeedback.selectionClick);
    setState(() {
      left--;
      score += MatchLevel.spare;
    });
  }

  void _pup(double dt) {
    double ease(double a, double b, double v) => a + (b - a) * (1 - exp(-dt * v));
    final calm = MediaQuery.maybeDisableAnimationsOf(context) ?? false, glad = t < joyUntil || card == 'won';
    final see = picked ?? tip?.$1;
    pose
      ..look = Offset.lerp(pose.look, see == null ? Offset(sin(t * .7) * .5, .9) : Offset(((see % cols) / (cols - 1) * 2 - 1), .9), 1 - exp(-dt * 8))!
      ..happy = ease(pose.happy, glad ? 1 : 0, 14)
      ..armL = ease(pose.armL, glad ? .8 + (calm ? 0 : .2 * sin(t * 13)) : 0, 10)
      ..armR = ease(pose.armR, glad ? .8 - (calm ? 0 : .2 * sin(t * 13)) : 0, 10)
      ..jump = calm || !glad ? 0 : sin(t * 11).abs() * min(34, 10 + chain * 8)
      ..wag = calm ? 0 : sin(t * (glad ? 17 : 6))
      ..breathe = calm ? 0 : sin(t * 2.1)
      ..blink = t % 3.7 < .16 ? sin(t % 3.7 / .16 * pi) : 0;
  }

  static const flyFor = .55;

  /// where a goal is on the screen
  Offset goalAt(int i) => hud.topLeft + MatchHud.goalAt(i, level.goals.length) * (hud.width / MatchHud.sheet.width);

  /// the board of goals above and the pieces below it; on a low, wide screen they stand side by side
  void _lay(Size z, EdgeInsets pad) {
    stage = z;
    final w = z.width - pad.horizontal, low = max(pad.bottom, 8.0) + 12, shape = MatchHud.sheet.aspectRatio;
    if (z.height < 560 && z.width > z.height * 1.15) {
      final top = pad.top + 14;
      cell = max(8, min((z.height - top - low) / rows, (w * .5) / cols));
      final bw = cell * cols, hw = min(480.0, w - bw - 60), from = pad.left + (w - bw - hw - 28) / 2;
      hud = Rect.fromLTWH(from, max(top + 8, (z.height - hw / shape) / 2), hw, hw / shape);
      box = Rect.fromLTWH(from + hw + 28, top + (z.height - top - low - cell * rows) / 2, bw, cell * rows);
      return;
    }
    final hw = min(480.0, w - 20), hh = hw / shape, top = pad.top + 18;
    cell = max(8, min((min(w, 520) - 28) / cols, (z.height - top - hh - 20 - low) / rows));
    final room = max(0.0, z.height - top - hh - 20 - low - cell * rows);
    hud = Rect.fromLTWH(pad.left + (w - hw) / 2, top + min(44, room * .25), hw, hh);
    box = Rect.fromLTWH(pad.left + (w - cell * cols) / 2, hud.bottom + 20 + min(40, room * .25), cell * cols, cell * rows);
  }

  void _pause() => setState(() {
        if (card == '') card = 'pause';
      });

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (done, _) {
        if (done) return;
        card == '' ? _pause() : widget.onMap();
      },
      child: LayoutBuilder(builder: (context, b) {
        _lay(b.biggest, pad);
        _pictures(MediaQuery.devicePixelRatioOf(context).clamp(1.0, 3.0));
        return Stack(children: [
          Positioned.fill(
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) => down(e.localPosition),
              onPointerMove: (e) => drag(e.localPosition),
              onPointerUp: (_) => downAt = null,
              child: RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: _MatchPainter(this))),
            ),
          ),
          Positioned.fromRect(
            rect: hud,
            child: MatchHud(
              beat: beat, pose: pose, wear: widget.care.wear,
              level: level.n, score: score, moves: left, marks: level.marks,
              goals: [for (final (i, g) in level.goals.indexed) (g.$1, tally.left[i])],
              onGear: _pause,
            ),
          ),
          Positioned.fill(child: IgnorePointer(child: RepaintBoundary(child: CustomPaint(painter: _FlyPainter(this))))),
          if (card != '') _card(),
        ]);
      }),
    );
  }

  Widget _card() {
    final care = widget.care;
    Widget coins() => Row(mainAxisAlignment: MainAxisAlignment.center, children: [const CoinDot(size: 24), const SizedBox(width: 7), Text('+$won зоос', style: Z.ui(size: 17, weight: FontWeight.w800))]);
    return switch (card) {
      'won' => MatchCard(title: '${level.n}-р үе давлаа!', children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var i = 0; i < 3; i++) TweenPop(ms: 420 + i * 260, child: StarPic(i < stars, size: i == 1 ? 84 : 66)),
          ]),
          const SizedBox(height: 6),
          Text('$score оноо', textAlign: TextAlign.center, style: Z.ui(size: 28, weight: FontWeight.w800, color: Z.chatInk, height: 1.2)),
          const SizedBox(height: 8),
          coins(),
          const SizedBox(height: 16),
          if (level.n < MatchLevel.count) ...[ZButton('Дараагийн үе', onTap: widget.onNext, height: 50), const SizedBox(height: 8)],
          ZButton('Дахин тоглох', kind: BtnKind.ghost, onTap: again, height: 48),
          const SizedBox(height: 8),
          ZButton('Үеүд', kind: BtnKind.ghost, onTap: widget.onMap, height: 48),
        ]),
      'lost' => MatchCard(title: 'Нүүдэл дууслаа', children: [
          Text('Дутуу үлдсэн нь', textAlign: TextAlign.center, style: Z.ui(size: 13, color: Z.muted)),
          const SizedBox(height: 8),
          GoalRow([for (final (i, g) in level.goals.indexed) (g.$1, tally.left[i])]),
          const SizedBox(height: 12),
          coins(),
          const SizedBox(height: 16),
          ZButton('Дахин оролдох', onTap: again, height: 50),
          const SizedBox(height: 8),
          ZButton('Үеүд', kind: BtnKind.ghost, onTap: widget.onMap, height: 48),
        ]),
      _ => MatchCard(title: 'Түр зогссон', children: [
          Semantics(
            toggled: care.buzz,
            child: Press(
              scale: .98,
              onTap: () => setState(() => care.setBuzz(!care.buzz)),
              child: Row(children: [
                Expanded(child: Text('Чичиргээ', style: Z.ui(size: 15, weight: FontWeight.w700))),
                IgnorePointer(child: Switch(value: care.buzz, onChanged: (_) {}, activeTrackColor: Z.chatFill, activeThumbColor: Colors.white)),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          ZButton('Үргэлжлүүлэх', onTap: () => setState(() => card = ''), height: 50),
          const SizedBox(height: 8),
          ZButton('Дахин эхлэх', kind: BtnKind.ghost, onTap: again, height: 48),
          const SizedBox(height: 8),
          ZButton('Үеүд рүү буцах', kind: BtnKind.ghost, onTap: widget.onMap, height: 48),
        ]),
    };
  }
}

/// a card in the middle of the matching game
class MatchCard extends StatelessWidget {
  const MatchCard({super.key, required this.title, required this.children});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Positioned.fill(
        child: ColoredBox(
          color: const Color(0x80070F36),
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Rise(
                child: Container(
                  width: 296,
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
                  decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(28), border: Border.all(color: const Color(0xFF16B4F2), width: 3)),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(title, textAlign: TextAlign.center, style: Z.h(size: 21)),
                    const SizedBox(height: 12),
                    ...children,
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
}

/// goals beside one another, on the cream of the board above
class GoalRow extends StatelessWidget {
  const GoalRow(this.goals, {super.key});
  final List<(int, int)> goals;
  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(color: const Color(0xFFFDEDCB), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFD9A06B), width: 1.5)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (final (kind, n) in goals) Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: SizedBox(width: 64, height: 60, child: GoalPic(kind, n))),
          ]),
        ),
      );
}

/// the collected pieces fly over everything to their goals
class _FlyPainter extends CustomPainter {
  _FlyPainter(this.s) : super(repaint: s.beat);
  final MatchGameState s;
  @override
  void paint(Canvas g, Size z) {
    final pics = s.pics;
    if (pics == null) return;
    for (final f in s.flies) {
      final v = Curves.easeInOut.transform(((s.t - f.at) / MatchGameState.flyFor).clamp(0.0, 1.0)), to = s.goalAt(f.goal), im = pics[f.kind];
      final mid = Offset.lerp(f.from, to, .5)! + Offset((f.from.dx - s.box.center.dx) * .5, 0);
      final at = Offset.lerp(Offset.lerp(f.from, mid, v), Offset.lerp(mid, to, v), v)!, w = s.cell * (1 - .45 * v);
      g.drawImageRect(im, Offset.zero & Size(im.width.toDouble(), im.height.toDouble()), Rect.fromCenter(center: at, width: w, height: w), Paint()..filterQuality = FilterQuality.medium);
    }
  }

  @override
  bool shouldRepaint(_FlyPainter o) => true;
}

class _MatchPainter extends CustomPainter {
  _MatchPainter(this.s) : super(repaint: s.beat);
  final MatchGameState s;

  void _piece(Canvas g, Piece p, double size, {double turn = 0}) {
    final c = s.centre(p.x, p.y);
    g.save();
    g.translate(c.dx, c.dy);
    if (p.power) {
      // a golden frame, with sparks going round it
      final half = s.cell * .49 * (1 + .03 * sin(s.t * 5)) * size;
      final r = RRect.fromRectAndRadius(Rect.fromCircle(center: Offset.zero, radius: half), Radius.circular(half * .46));
      g.drawRRect(r, Paint()..color = const Color(0xFFFFE27A));
      g.drawRRect(r, Paint()..color = const Color(0xFFFF8A00)..style = PaintingStyle.stroke..strokeWidth = 1.5);
    }
    g.rotate(turn);
    final w = s.cell * MatchGameState.roomy * (p.power ? size * .84 : size), im = s.pics![p.kind];
    g.drawImageRect(im, Offset.zero & Size(im.width.toDouble(), im.height.toDouble()), Rect.fromCenter(center: Offset.zero, width: w, height: w), Paint()..filterQuality = FilterQuality.medium);
    if (p.power) {
      for (var i = 0; i < 4; i++) {
        final a = s.t * 1.2 + i * pi / 2;
        g.drawCircle(Offset(cos(a), sin(a)) * s.cell * .45 * size, s.cell * .055 * size, Paint()..color = Colors.white);
      }
    }
    g.restore();
  }

  /// the empty board
  static void board(Canvas g, Rect b, double cell) {
    final dark = Z.dark;
    final frame = RRect.fromRectAndRadius(b.inflate(8), Radius.circular(cell * .25 + 8));
    g.drawRRect(frame.shift(const Offset(0, 5)), Paint()..color = const Color(0x2E070F36)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9));
    g.drawRRect(frame, Paint()..color = dark ? const Color(0xFF4A4FA3) : Colors.white);
    final inner = RRect.fromRectAndRadius(b, Radius.circular(cell * .25));
    g.clipRRect(inner);
    g.drawRect(b, Paint()..color = dark ? const Color(0xFF1A1F50) : const Color(0xFFD3DBFF));
    final other = Paint()..color = dark ? const Color(0xFF232A62) : const Color(0xFFE1E7FF);
    for (var i = 0; i < MatchBoard.cols * MatchBoard.rows; i++) {
      final x = i % MatchBoard.cols, y = i ~/ MatchBoard.cols;
      if ((x + y).isEven) g.drawRect(Rect.fromLTWH(b.left + x * cell, b.top + y * cell, cell, cell), other);
    }
  }

  @override
  void paint(Canvas g, Size z) {
    g.clipRect(Offset.zero & z);
    final b = s.box, cell = s.cell;
    matchSky(g, z);

    final back = s.back!, wide = b.inflate(MatchGameState.edge);
    g.drawImageRect(back, Offset.zero & Size(back.width.toDouble(), back.height.toDouble()), wide, Paint()..filterQuality = FilterQuality.low);
    g.save();
    g.clipRRect(RRect.fromRectAndRadius(b, Radius.circular(cell * .25)));
    for (final (i, at) in s.flashes) {
      final a = 1 - (s.t - at) / .4, c = s.centre(i % MatchBoard.cols, i ~/ MatchBoard.cols), p = Paint()..color = const Color(0xFFFFE27A).withValues(alpha: a.clamp(0.0, 1.0));
      g.drawRect(Rect.fromCenter(center: Offset(b.center.dx, c.dy), width: b.width, height: cell * .8 * a), p);
      g.drawRect(Rect.fromCenter(center: Offset(c.dx, b.center.dy), width: cell * .8 * a, height: b.height), p);
    }
    final pick = s.picked;
    final born = ((s.t - s.shuffledAt) / .35).clamp(0.0, 1.0);
    for (var i = 0; i < s.board.at.length; i++) {
      final p = s.board.at[i];
      if (p == null || i == pick) continue;
      final hinted = s.tip != null && (i == s.tip!.$1 || i == s.tip!.$2);
      _piece(g, p, born, turn: hinted ? sin(s.t * 9) * .22 : 0);
    }
    void frost(int i, int layers, double size, double alpha) {
      final im = s.ice![layers - 1], c = s.centre(i % MatchBoard.cols, i ~/ MatchBoard.cols);
      g.drawImageRect(im, Offset.zero & Size(im.width.toDouble(), im.height.toDouble()), Rect.fromCenter(center: c, width: cell * size, height: cell * size), Paint()..filterQuality = FilterQuality.medium..color = Color.fromRGBO(0, 0, 0, alpha));
    }

    s.board.ice.forEach((i, layers) => frost(i, layers, 1, 1));
    for (final (i, at) in s.melts) {
      final v = (s.t - at) / .35;
      frost(i, 1, 1 + v * .5, (1 - v).clamp(0.0, 1.0));
    }
    // the chosen block lies on top of the others, with a ring around it
    if (pick != null && s.board.at[pick] != null) {
      _piece(g, s.board.at[pick]!, 1.08);
      final r = RRect.fromRectAndRadius(Rect.fromCircle(center: s.centre(pick % MatchBoard.cols, pick ~/ MatchBoard.cols), radius: cell * .51), Radius.circular(cell * .24));
      g.drawRRect(r, Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 5);
      g.drawRRect(r, Paint()..color = Z.chatInk..style = PaintingStyle.stroke..strokeWidth = 2.5);
    }
    for (final (p, at) in s.going) {
      final v = ((s.t - at) / .24).clamp(0.0, 1.0);
      _piece(g, p, v < .3 ? 1 + v * .7 : (1 - v) / .7 * 1.2);
    }
    g.restore();
    for (final b in s.bits) {
      b.paint(g);
    }
  }

  @override
  bool shouldRepaint(_MatchPainter o) => true;
}

/// the sky and the hills behind the matching game
void matchSky(Canvas g, Size z) {
  final dark = Z.dark, all = Offset.zero & z;
  g.drawRect(all, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: dark ? const [Color(0xFF0D1440), Color(0xFF37408F)] : const [Color(0xFF8FC6FF), Color(0xFFE3F3FF)]).createShader(all));
  for (final (x, y, r) in const [(.16, .2, 26.0), (.86, .26, 22.0), (.5, .84, 20.0)]) {
    final p = Paint()..color = Colors.white.withValues(alpha: dark ? .08 : .7);
    for (final (dx, dy, q) in const [(-1.1, .2, .75), (0.0, 0.0, 1.0), (1.1, .25, .7)]) {
      g.drawCircle(Offset(z.width * x + dx * r, z.height * y + dy * r), r * q, p);
    }
  }
  final low = z.height;
  g.drawOval(Rect.fromCenter(center: Offset(z.width * .12, low + 10), width: z.width * 1.1, height: 170), Paint()..color = dark ? const Color(0xFF25465A) : const Color(0xFFB5E3AE));
  g.drawOval(Rect.fromCenter(center: Offset(z.width * .95, low + 20), width: z.width, height: 130), Paint()..color = dark ? const Color(0xFF2B5064) : const Color(0xFFA3DA9C));
}
