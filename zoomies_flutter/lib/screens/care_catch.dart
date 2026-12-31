import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../care.dart';
import '../icons.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/pup.dart';
import 'care_screen.dart';

/// Treats fall and the puppy catches them: it runs to where the finger is. A sock or a stone costs a heart; three
/// of them, or [length] seconds, end the round. Every three points are a coin.
class CatchGame extends StatefulWidget {
  const CatchGame({super.key, required this.care, required this.onEnd});
  final Care care;
  final VoidCallback onEnd;
  @override
  State<CatchGame> createState() => CatchGameState();
}

class _Fall {
  _Fall(this.id, this.points, this.at, this.v, this.spin);
  final String id;
  final int points; // 0: must not be caught
  Offset at;
  final double v, spin;
  double turn = 0;
}

class CatchGameState extends State<CatchGame> with SingleTickerProviderStateMixin {
  static const length = 45.0;
  static const treats = [('bone', 1), ('bone', 1), ('carrot', 1), ('fish', 2), ('meat', 3), ('cake', 5)];
  late final Ticker ticker = createTicker(_tick);
  final beat = Beat(), rnd = Random(), pose = PupPose();
  final falls = <_Fall>[];
  final bits = <Bit>[];
  Duration last = Duration.zero;
  double t = 0, x = 0, goal = 0, nextFall = .8, ateAt = -9, hurtAt = -9;
  int score = 0, lives = 3, shownLeft = length.toInt(), won = 0;
  bool over = false, record = false;
  Size stage = Size.zero;
  double k = .4, ground = 0;

  @override
  void initState() {
    super.initState();
    ticker.start();
  }

  @override
  void dispose() {
    ticker.dispose();
    beat.dispose();
    super.dispose();
  }

  void again() => setState(() {
        falls.clear();
        t = 0;
        nextFall = .8;
        ateAt = hurtAt = -9;
        score = won = 0;
        lives = 3;
        shownLeft = length.toInt();
        over = record = false;
      });

  void finish() {
    record = score > widget.care.best;
    won = widget.care.played(score);
    over = true;
    falls.clear();
  }

  void _tick(Duration now) {
    final dt = ((now - last).inMicroseconds / 1e6).clamp(0.0, .05);
    last = now;
    if (stage.isEmpty) return;
    t += dt;
    bits.removeWhere((b) => !b.step(dt));
    final was = x, side = stage.width / 2 - 60 * k;
    goal = goal.clamp(-side, side);
    x += (goal - x) * (1 - exp(-dt * 16));
    final run = (x - was).abs() > 60 * dt;

    if (!over) {
      final hard = (t / length).clamp(0.0, 1.0);
      if (t > nextFall) {
        nextFall = t + (.85 - .45 * hard) * (.8 + rnd.nextDouble() * .4);
        final bad = rnd.nextDouble() < .2 + .12 * hard;
        final (id, p) = bad ? (rnd.nextBool() ? 'sock' : 'stone', 0) : treats[rnd.nextInt(treats.length)];
        falls.add(_Fall(id, p, Offset(34 + rnd.nextDouble() * (stage.width - 68), -40), stage.height * (.3 + .3 * hard) * (.85 + rnd.nextDouble() * .3), rnd.nextDouble() * 3 - 1.5));
      }
      final mouth = Offset(stage.width / 2 + x, ground - (pupFeet - pupMouth.dy) * k);
      falls.removeWhere((f) {
        f
          ..at += Offset(0, f.v * dt)
          ..turn += f.spin * dt;
        final d = f.at - mouth;
        if (d.dx.abs() < 104 * k + 8 && d.dy > -96 * k && d.dy < 40 * k + 14) {
          if (f.points > 0) {
            score += f.points;
            ateAt = t;
            HapticFeedback.selectionClick();
            bits.add(Bit('text', mouth - Offset(0, 150 * k), const Offset(0, -80), .9, text: '+${f.points}', size: 18));
          } else {
            lives--;
            hurtAt = t;
            HapticFeedback.mediumImpact();
          }
          if (mounted) setState(() {});
          return true;
        }
        return f.at.dy > ground + 30;
      });
      final left = max(0, (length - t).ceil());
      if (left != shownLeft) setState(() => shownLeft = left);
      if (lives <= 0 || t >= length) setState(finish);
    }

    final near = falls.any((f) => f.points > 0 && (f.at.dx - stage.width / 2 - x).abs() < 130 * k && f.at.dy > ground - 640 * k);
    final eat = t - ateAt < .3, hurt = t - hurtAt < .5;
    pose
      ..look = falls.isEmpty ? Offset.zero : Offset(((falls.first.at.dx - stage.width / 2 - x) / 120).clamp(-1.0, 1.0), -.7)
      ..open += ((near && !eat ? 1 : 0) - pose.open) * (1 - exp(-dt * 18))
      ..happy += ((eat || (over && lives > 0) ? 1 : 0) - pose.happy) * (1 - exp(-dt * 18))
      ..sad = hurt ? 1 : 0
      ..shake = hurt ? sin(t * 40) * 9 : 0
      ..jump = run ? sin(t * 17).abs() * 16 : 0
      ..tilt = ((goal - x) / 300).clamp(-.18, .18)
      ..armL = .55
      ..armR = .55
      ..wag = sin(t * 15)
      ..breathe = sin(t * 3);
    beat.beat();
  }

  void _to(Offset p) => goal = p.dx - stage.width / 2;

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return Stack(children: [
      Positioned.fill(
        child: LayoutBuilder(builder: (context, b) {
          stage = b.biggest;
          ground = stage.height - pad.bottom - 44;
          k = min(stage.width * .36 / 320, stage.height * .28 / 440).clamp(.2, .5);
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) => _to(e.localPosition),
            onPointerMove: (e) => _to(e.localPosition),
            onPointerHover: (e) => _to(e.localPosition), // a mouse needs no button
            child: RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: _CatchPainter(this))),
          );
        }),
      ),
      GameTop(
        onClose: () {
          if (!over && score > 0) finish(); // what was won so far is kept
          widget.onEnd();
        },
        middle: [for (var i = 0; i < 3; i++) Padding(padding: const EdgeInsets.only(right: 3), child: Ico('heartF', size: 22, color: i < lives ? const Color(0xFFFF5C93) : Z.pine.withValues(alpha: .18)))],
        pills: [('$shownLeft сек', Z.pine), ('$score оноо', Z.chatInk)],
      ),
      if (t < 3 && !over && score == 0)
        Positioned(
          left: 24, right: 24, top: pad.top + 84,
          child: IgnorePointer(
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                decoration: BoxDecoration(color: Z.card.withValues(alpha: .94), borderRadius: BorderRadius.circular(18)),
                child: Text('Хуруугаа зүүн, баруун тийш гүйлгэж амттан барина. Оймс, чулуунаас зугтаарай!', textAlign: TextAlign.center, style: Z.ui(size: 14, weight: FontWeight.w700, height: 1.4)),
              ),
            ),
          ),
        ),
      if (over) RoundEnd(care: widget.care, score: score, best: widget.care.best, won: won, record: record, again: again, onEnd: widget.onEnd),
    ]);
  }
}

/// a game's top row: the way out, then what is counted
class GameTop extends StatelessWidget {
  const GameTop({super.key, required this.onClose, this.middle = const [], required this.pills});
  final VoidCallback onClose;
  final List<Widget> middle;
  final List<(String, Color)> pills;
  @override
  Widget build(BuildContext context) => Positioned(
        left: 14, right: 14, top: MediaQuery.paddingOf(context).top + 10,
        child: Row(children: [
          CircleBtn(icon: 'close', size: 44, label: 'Тоглоомоос гарах', onTap: onClose),
          const SizedBox(width: 10),
          ...middle,
          const SizedBox(width: 8),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                for (final (text, color) in pills)
                  Container(
                    height: 36,
                    margin: const EdgeInsets.only(left: 7),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(color: Z.card.withValues(alpha: .92), borderRadius: BorderRadius.circular(18)),
                    alignment: Alignment.center,
                    child: Text(text, style: Z.ui(size: 14, weight: FontWeight.w800, color: color)),
                  ),
              ]),
            ),
          ),
        ]),
      );
}

/// the card at the end of a round
class RoundEnd extends StatelessWidget {
  const RoundEnd({super.key, required this.care, required this.score, required this.best, required this.won, required this.record, required this.again, required this.onEnd});
  final Care care;
  final int score, best, won;
  final bool record;
  final VoidCallback again, onEnd;
  @override
  Widget build(BuildContext context) => Positioned.fill(
        child: ColoredBox(
          color: const Color(0x66070F36),
          child: Center(
            child: SingleChildScrollView(
              child: Rise(
                child: Container(
                  width: 300,
                  padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
                  decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(28)),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Center(child: PupPic(wear: care.wear, head: true, size: 96)),
                    const SizedBox(height: 6),
                    Text(record ? 'Шинэ дээд амжилт!' : 'Сайн тоглолоо!', textAlign: TextAlign.center, style: Z.h(size: 21)),
                    const SizedBox(height: 4),
                    Text('$score оноо', textAlign: TextAlign.center, style: Z.ui(size: 32, weight: FontWeight.w800, color: Z.chatInk, height: 1.2)),
                    Text('Дээд оноо: $best', textAlign: TextAlign.center, style: Z.ui(size: 13, color: Z.muted)),
                    const SizedBox(height: 10),
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [const CoinDot(size: 24), const SizedBox(width: 7), Text('+$won зоос', style: Z.ui(size: 17, weight: FontWeight.w800))]),
                    const SizedBox(height: 16),
                    ZButton('Дахин тоглох', onTap: again, height: 50),
                    const SizedBox(height: 8),
                    ZButton('Болсон', kind: BtnKind.ghost, onTap: onEnd, height: 48),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
}

class _CatchPainter extends CustomPainter {
  _CatchPainter(this.s) : super(repaint: s.beat);
  final CatchGameState s;

  @override
  void paint(Canvas g, Size z) {
    g.clipRect(Offset.zero & z);
    final dark = Z.dark, sky = Offset.zero & z;
    g.drawRect(sky, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: dark ? const [Color(0xFF0D1440), Color(0xFF37408F)] : const [Color(0xFF9CCBFF), Color(0xFFE6F3FF)]).createShader(sky));
    // two slow clouds, the hills and the grass
    for (final (x, y, r, v) in const [(.2, .2, 26.0, 7.0), (.7, .34, 20.0, 11.0)]) {
      final cx = (z.width * x + s.t * v) % (z.width + 160) - 80, p = Paint()..color = Colors.white.withValues(alpha: dark ? .1 : .75);
      for (final (dx, dy, q) in const [(-1.1, .2, .75), (0.0, 0.0, 1.0), (1.1, .25, .7)]) {
        g.drawCircle(Offset(cx + dx * r, z.height * y + dy * r), r * q, p);
      }
    }
    final grass = s.ground - 18;
    g.drawOval(Rect.fromCenter(center: Offset(z.width * .15, grass + 30), width: z.width * 1.1, height: 170), Paint()..color = dark ? const Color(0xFF25465A) : const Color(0xFFB5E3AE));
    g.drawOval(Rect.fromCenter(center: Offset(z.width * .95, grass + 34), width: z.width, height: 130), Paint()..color = dark ? const Color(0xFF2B5064) : const Color(0xFFA3DA9C));
    g.drawRect(Rect.fromLTRB(0, grass, z.width, z.height), Paint()..color = dark ? const Color(0xFF1E3B4C) : const Color(0xFF84C97F));

    g.save();
    g.translate(z.width / 2 + s.x - 160 * s.k, s.ground - pupFeet * s.k);
    g.scale(s.k);
    paintPup(g, s.pose, wear: s.widget.care.wear);
    g.restore();
    for (final f in s.falls) {
      paintThing(g, f.id, f.at, 26, f.turn);
    }
    for (final b in s.bits) {
      b.paint(g);
    }
  }

  @override
  bool shouldRepaint(_CatchPainter o) => true;
}
