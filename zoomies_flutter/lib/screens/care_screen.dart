import 'dart:async';
import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../care.dart';
import '../config.dart';
import '../care_levels.dart';
import '../icons.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/match_tile.dart';
import '../widgets/pup.dart';
import 'care_catch.dart';
import 'care_match_map.dart';
import 'chats.dart' show chatRoute;

/* ---------- the care game: feed, wash, dress and play with the puppy ---------- */

void openCare() => gameOpen ? navKey.currentState?.push(chatRoute(const CareScreen())) : toast('Тоглоом тун удахгүй нээгдэнэ!');

/// a heart, a star, a crumb or a drop that flies off and fades
class Bit {
  Bit(this.kind, this.at, this.v, this.life, {this.size = 12, this.fall = 0, this.text = ''}) : left = life;
  final String kind, text;
  Offset at, v;
  final double life, size, fall;
  double left;

  /// false: gone
  bool step(double dt) {
    left -= dt;
    v += Offset(0, fall * dt);
    at += v * dt;
    return left > 0;
  }

  void paint(Canvas g) {
    final a = (left / life * 1.6).clamp(0.0, 1.0);
    switch (kind) {
      case 'heart':
        g.drawPath(heartPath(at, size), Paint()..color = const Color(0xFFFF5C93).withValues(alpha: a));
      case 'star':
        final p = Path()..moveTo(at.dx, at.dy - size);
        for (final (dx, dy) in const [(1.0, 0.0), (0.0, 1.0), (-1.0, 0.0), (0.0, -1.0)]) {
          p.quadraticBezierTo(at.dx, at.dy, at.dx + dx * size, at.dy + dy * size);
        }
        g.drawPath(p, Paint()..color = const Color(0xFFFFC93D).withValues(alpha: a));
      case 'drop':
        g.drawLine(at, at + const Offset(-1.5, 10), Paint()..color = const Color(0xFF6DB8FF).withValues(alpha: a)..strokeWidth = 4..strokeCap = StrokeCap.round);
      case 'crumb':
        g.drawCircle(at, size, Paint()..color = const Color(0xFFC98A4B).withValues(alpha: a));
      case 'bubble':
        g.drawCircle(at, size, Paint()..color = Colors.white.withValues(alpha: a * .5));
        g.drawCircle(at, size, Paint()..color = const Color(0xFF9CC8FF).withValues(alpha: a)..style = PaintingStyle.stroke..strokeWidth = 1.5);
      case 'text':
        final tp = TextPainter(text: TextSpan(text: text, style: Z.ui(size: size, weight: FontWeight.w800, color: Z.pine.withValues(alpha: a)).copyWith(shadows: [for (final o in const [Offset(1.5, 0), Offset(-1.5, 0), Offset(0, 1.5), Offset(0, -1.5)]) Shadow(color: Z.card.withValues(alpha: a), offset: o, blurRadius: 2)])), textDirection: TextDirection.ltr)..layout();
        tp.paint(g, at - Offset(tp.width / 2, tp.height / 2));
        tp.dispose();
    }
  }
}

/// repaints a picture on every frame without building the widgets around it again
class Beat extends ChangeNotifier {
  void beat() => notifyListeners();
}

class CareScreen extends StatefulWidget {
  const CareScreen({super.key});
  @override
  State<CareScreen> createState() => CareScreenState();
}

class CareScreenState extends State<CareScreen> with SingleTickerProviderStateMixin {
  late final Care c = Care(st.prefs, st.user?.id.isNotEmpty == true ? st.user!.id : (st.user?.email ?? 'local'));
  late final Ticker ticker = createTicker(_tick);
  late final AppLifecycleListener life;
  late final Timer minute;
  final beat = Beat(), rnd = Random(), pose = PupPose();
  final bits = <Bit>[];
  double t = 0;
  Duration last = Duration.zero;

  /// what is open under the picture: '', 'food', 'bath', 'wear' or 'play'
  String mode = '';
  String slot = 'hat';
  String game = ''; // '', 'catch' or 'match': the game over the whole screen

  // the picture's own size, and where the puppy stands in it
  Size stage = Size.zero;
  double top = 0, k = 1, x = 0, ground = 0;
  Offset get _corner => Offset(stage.width / 2 + x - 160 * k, ground - pupFeet * k);
  Offset toPup(Offset p) => (p - _corner) / k;
  Offset toStage(Offset p) => _corner + p * k;

  double nextBlink = 2, blinkAt = -9, nextGlance = 1, nextFlick = 3, flickAt = -9, joyUntil = 0, chewUntil = 0, noUntil = 0, hopAt = -9;
  int flickEar = 0;
  Offset glance = Offset.zero;
  Offset? finger;

  // food on its way to the mouth, or held above the picture
  ({CareFood food, Offset from, double at})? flying;
  bool foodNear = false;
  Offset? carried; // the food under the finger: the eyes follow it

  // the bath
  bool rinse = false, soaped = false;
  final foam = <(Offset, double)>[];
  static const foamFull = 24;
  double rubbed = 0;

  // the wardrobe: 0 away … 1 here with its doors open; [shelves]: what is inside can be seen
  double closet = 0;
  bool shelves = false;
  double get _slide => Curves.easeOutCubic.transform((closet / .5).clamp(0.0, 1.0));
  double get _doors => Curves.easeInOut.transform(((closet - .45) / .55).clamp(0.0, 1.0));
  double get _wide => min(stage.width, 560);
  Rect get closetBox => Rect.fromLTRB(stage.width / 2 - _wide * .07, top + 10, stage.width / 2 + _wide / 2 - 26, ground - 6);
  Rect get closetInside {
    final b = closetBox;
    return Rect.fromLTRB(b.left + 9, b.top + 15, b.right - 9, b.bottom - 16);
  }

  /// the size the puppy should have: it is smaller beside the wardrobe
  double get _fit {
    final tall = max(1.0, ground - top) / (pupFeet - (c.wear['hat'] == null || mode == 'bath' ? 58 : 24));
    return max(.1, min(mode == 'wear' ? _wide * .43 / 235 : stage.width * .84 / 320, tall));
  }

  // the ball
  String ball = 'rest'; // rest, held, fly, caught
  Offset ballAt = Offset.zero, ballV = Offset.zero;
  double ballTurn = 0, thrownAt = 0, caughtAt = 0;
  double stroked = 0, pettedAt = -9;
  static const ballR = 24.0;

  @override
  void initState() {
    super.initState();
    ticker.start();
    life = AppLifecycleListener(onResume: c.drain, onHide: c.save);
    minute = Timer.periodic(const Duration(minutes: 1), (_) => c.drain());
    if (c.gift > 0) Future.delayed(const Duration(milliseconds: 700), () => mounted ? toast('Өдрийн бэлэг: +${c.gift} зоос') : null);
  }

  @override
  void dispose() {
    minute.cancel();
    life.dispose();
    ticker.dispose();
    beat.dispose();
    c
      ..save()
      ..dispose();
    super.dispose();
  }

  void open(String m) {
    HapticFeedback.selectionClick();
    // both buttons say «Угаах»: with the soap on, this one turns the water on too, and does not put the bath away
    if (m == 'bath' && mode == 'bath' && soaped && !rinse) return setState(() => rinse = true);
    setState(() {
      mode = mode == m ? '' : m;
      foam.clear();
      rinse = soaped = false;
      ball = 'rest';
      ballAt = Offset(stage.width * .84, ground - ballR);
      finger = carried = null;
    });
  }

  void rise() {
    final n = c.takeRise();
    if (n == 0) return;
    burst('star', const Offset(160, 180), 14);
    toast('$n-р түвшинд хүрлээ! +20 зоос');
  }

  void burst(String kind, Offset at, int n, {double size = 11, double speed = 150, double fall = 0}) {
    final o = toStage(at);
    for (var i = 0; i < n; i++) {
      final a = rnd.nextDouble() * 2 * pi, v = speed * (.4 + rnd.nextDouble() * .7);
      bits.add(Bit(kind, o + Offset(cos(a), sin(a)) * 26 * k, Offset(cos(a) * v, sin(a) * v - speed * .5), .7 + rnd.nextDouble() * .5, size: size * (.7 + rnd.nextDouble() * .6), fall: fall));
    }
  }

  void say(String s) => bits.add(Bit('text', toStage(const Offset(160, 60)), const Offset(0, -46), 1.3, text: s, size: 17));

  /* ---------- doing things ---------- */
  void feed(CareFood f, [Offset? from]) {
    if (flying != null || t < chewUntil) return;
    if (c.full) {
      noUntil = t + .7;
      say('Цадчихлаа!');
      return;
    }
    if (c.coins < f.cost) {
      toast('Зоос хүрэхгүй байна. Тоглоод цуглуулаарай.');
      return;
    }
    flying = (food: f, from: from ?? Offset(stage.width / 2, stage.height + 30), at: t);
  }

  void _eaten(CareFood f) {
    if (!c.feed(f)) return;
    HapticFeedback.lightImpact();
    chewUntil = t + 1.3;
    joyUntil = t + 1.6;
    burst('crumb', pupMouth, 9, size: 3.2, speed: 90, fall: 420);
    say('+${f.food}');
    rise();
  }

  void _stroke(Offset p, double d) {
    final q = toPup(p);
    if ((q - pupHead).distance > 118) return;
    stroked += d;
    joyUntil = t + .8;
    if (stroked > 90 && t - pettedAt > .45) {
      stroked = 0;
      pettedAt = t;
      HapticFeedback.selectionClick();
      bits.add(Bit('heart', p + Offset(rnd.nextDouble() * 40 - 20, -14), Offset(rnd.nextDouble() * 40 - 20, -90), 1.1, size: 11 + rnd.nextDouble() * 5));
      c.pet();
    }
  }

  bool _onPup(Offset q) => (q - pupHead).distance < 118 || Rect.fromLTRB(84, 280, 240, 430).contains(q);

  /// Soap: foam grows only where it is rubbed. The water never comes by itself: the player turns it on.
  void _wash(Offset p, double d) {
    if (rinse) return;
    rubbed += d;
    if (rubbed < 9) return;
    rubbed = 0;
    final q = toPup(p);
    if (!_onPup(q) || foam.length >= 70) return;
    // not behind the tub, not over the eyes, and not all in one place: the lather spreads out from the finger
    bool free(Offset o) =>
        _onPup(o) && o.dy < 332 && (o - const Offset(124, 164)).distance > 36 && (o - const Offset(196, 164)).distance > 36 && foam.every((f) => (f.$1 - o).distance > 18);
    Offset? o;
    for (var i = 0; i < 6 && o == null; i++) {
      final a = rnd.nextDouble() * 2 * pi, r = rnd.nextDouble() * (18 + i * 6), at = q + Offset(cos(a) * r, sin(a) * r);
      if (free(at)) o = at;
    }
    if (o == null) return;
    foam.add((o, 11 + rnd.nextDouble() * 12));
    if (rnd.nextDouble() < .3) bits.add(Bit('bubble', toStage(o), Offset(rnd.nextDouble() * 50 - 25, -60 - rnd.nextDouble() * 40), 1.5, size: 4 + rnd.nextDouble() * 6));
    if (!soaped && foam.length >= foamFull) {
      HapticFeedback.lightImpact();
      setState(() => soaped = true);
    }
  }

  void _pour(double dt) {
    final p = finger;
    if (!rinse || p == null || mode != 'bath') return;
    for (var i = 0; i < 2; i++) {
      bits.add(Bit('drop', p + Offset(-34 + rnd.nextDouble() * 48, 14), const Offset(-14, 330), .5, fall: 500));
    }
    final q = toPup(p) + const Offset(-10, 46);
    foam.removeWhere((f) => (f.$1 - q).distance < 58 && rnd.nextDouble() < dt * 9);
    if (soaped && foam.length < 4) foam.clear(); // no hunting for the last bubble
    if (foam.isEmpty && soaped) {
      soaped = false;
      c.bathe();
      HapticFeedback.mediumImpact();
      burst('star', const Offset(160, 220), 16);
      say('Цэвэрхэн боллоо!');
      joyUntil = t + 2.4;
      hopAt = t;
      setState(() {});
      rise();
    }
  }

  void _throwBall(Offset v) {
    if (v.distance < 160) v = Offset(-260 - rnd.nextDouble() * 260, -620 - rnd.nextDouble() * 260);
    ball = 'fly';
    ballV = v.distance > 1500 ? v / v.distance * 1500 : v;
    thrownAt = t;
  }

  /* ---------- fingers ---------- */
  void panDown(Offset p) {
    finger = p;
    if (mode == 'play' && ball != 'caught' && (p - ballAt).distance < 54) ball = 'held';
    if (mode == 'bath') _wash(p, 0);
  }

  void panMove(Offset p, Offset d) {
    finger = p;
    if (ball == 'held' && mode == 'play') {
      ballAt = Offset(p.dx.clamp(ballR, stage.width - ballR), p.dy.clamp(top, ground - ballR));
    } else if (mode == 'bath') {
      _wash(p, d.distance);
    } else {
      _stroke(p, d.distance);
    }
  }

  void panEnd(Offset v) {
    finger = null;
    if (ball == 'held') _throwBall(v);
  }

  void tap(Offset p) {
    finger = null;
    if (ball == 'held') return _throwBall(Offset.zero);
    if (mode == 'bath' || !_onPup(toPup(p))) return;
    hopAt = t;
    joyUntil = t + .9;
    bits.add(Bit('heart', p, const Offset(0, -90), 1, size: 13));
    if (t - pettedAt > .45) {
      pettedAt = t;
      c.pet();
    }
  }

  /* ---------- every frame ---------- */
  void _tick(Duration now) {
    final dt = ((now - last).inMicroseconds / 1e6).clamp(0.0, .05);
    last = now;
    if (game != '' || stage.isEmpty) return;
    t += dt;
    double ease(double a, double b, double speed) => a + (b - a) * (1 - exp(-dt * speed));
    final calm = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    bits.removeWhere((b) => !b.step(dt));

    final fl = flying;
    if (fl != null && t - fl.at > .55) {
      flying = null;
      _eaten(fl.food);
    }
    _pour(dt);
    final wear = mode == 'wear';
    closet = calm ? (wear ? 1 : 0) : (closet + (wear ? dt / 1.15 : -dt / .4)).clamp(0.0, 1.0);
    if (shelves != (wear && closet > .85)) setState(() => shelves = !shelves);
    k = calm ? _fit : ease(k, _fit, 9);
    final run = _ball(dt);

    // where it looks: at the food, the ball, the finger, or around
    Offset? see;
    if (fl != null) {
      see = foodAt(fl);
    } else if (carried != null) {
      see = carried;
    } else if (mode == 'play' && ball != 'caught') {
      see = ballAt;
    } else if (finger != null) {
      see = finger;
    } else if (wear && t > joyUntil && glance == Offset.zero) {
      see = closetBox.center; // it looks over its clothes, and now and then at you
    }
    var look = glance;
    if (see != null) {
      final d = toPup(see) - const Offset(160, 194);
      look = Offset((d.dx / 130).clamp(-1, 1), (d.dy / 130).clamp(-1, 1));
    } else if (t > nextGlance) {
      glance = rnd.nextDouble() < .5 ? Offset.zero : Offset(rnd.nextDouble() * 1.6 - .8, rnd.nextDouble() * .8 - .4);
      nextGlance = t + 1.4 + rnd.nextDouble() * 2.6;
    }
    if (carried != null) look *= 1.7; // wide eyes, all the way to the side the food is on
    pose.look = Offset.lerp(pose.look, look, 1 - exp(-dt * 10))!;

    if (t > nextBlink) {
      blinkAt = t;
      nextBlink = t + 2.4 + rnd.nextDouble() * 3;
    }
    final b = t - blinkAt;
    pose.blink = b < 0 || b > .16 || carried != null ? 0 : sin(b / .16 * pi);
    final glad = t < joyUntil && carried == null, chew = t < chewUntil;
    pose.happy = ease(pose.happy, glad ? 1 : 0, 14);
    pose.sad = ease(pose.sad, c.sad && !glad && mode == '' ? 1 : 0, 6);
    final wait = fl != null || foodNear;
    pose.open = chew ? .15 + .35 * (.5 + .5 * sin(t * 22)) : ease(pose.open, wait ? 1 : 0, 14);

    if (t > nextFlick && !calm) {
      flickAt = t;
      flickEar = rnd.nextInt(2);
      nextFlick = t + 3 + rnd.nextDouble() * 4;
    }
    final f = t - flickAt, flick = f < 0 || f > .5 ? 0.0 : (f < .08 ? f / .08 : exp(-(f - .08) * 9) * cos((f - .08) * 26));
    // rounded: the shape of the head is remembered for each angle of the ears
    double r2(double v) => (v * 50).round() / 50;
    pose.earL = r2(-.5 * pose.sad - (flickEar == 0 ? .22 * flick : 0));
    pose.earR = r2(.5 * pose.sad + (flickEar == 1 ? .22 * flick : 0));

    final h = t - hopAt, hop = h < 0 || h > .5 ? 0.0 : sin(h / .5 * pi);
    final trot = run ? (sin(t * 15)).abs() : 0.0;
    pose.jump = calm ? 0 : hop * 46 + trot * 14;
    pose.squash = calm ? 0 : (h > .5 && h < .75 ? sin((h - .5) / .25 * pi) * .8 : -hop * .5);
    pose.shake = t < noUntil ? sin(t * 34) * 7 : 0;
    final up = glad && !chew ? .75 + .2 * sin(t * 13) : (mode == 'bath' && foam.isNotEmpty ? .35 : 0.0);
    pose.armL = ease(pose.armL, wait ? .45 : up, 10);
    pose.armR = ease(pose.armR, wait ? .45 : up, 10);
    pose.wag = calm ? 0 : sin(t * (glad || run ? 17 : c.sad ? 2 : 6)) * (glad || run ? 1 : c.sad ? .3 : .6);
    pose.breathe = calm ? 0 : sin(t * 2.1);
    pose.tilt = ease(pose.tilt, (calm ? 0 : .035 * sin(t * .9)) + pose.look.dx * .06 + (glad && !calm ? .05 * sin(t * 9) : 0), 7);
    beat.beat();
  }

  /// moves the ball and the puppy after it; true while the puppy runs
  bool _ball(double dt) {
    final floor = ground - ballR;
    var goal = mode == 'wear' ? -_wide * .285 : 0.0;
    if (mode != 'play') ball = 'rest';
    switch (ball) {
      case 'rest':
        final dx = (stage.width * .84 - ballAt.dx) * (1 - exp(-dt * 5));
        ballTurn += dx / ballR;
        ballAt = Offset((ballAt.dx + dx).clamp(ballR, max(ballR, stage.width - ballR)), floor);
      case 'fly':
        ballV += Offset(0, 1700 * dt);
        ballAt += ballV * dt;
        ballTurn += ballV.dx * dt / ballR;
        if (ballAt.dy > floor) {
          ballAt = Offset(ballAt.dx, floor);
          ballV = Offset(ballV.dx * .8, ballV.dy.abs() < 90 ? 0 : -ballV.dy * .62);
        }
        if (ballAt.dy < ballR) {
          ballAt = Offset(ballAt.dx, ballR);
          ballV = Offset(ballV.dx, ballV.dy.abs() * .5);
        }
        if (ballAt.dx < ballR || ballAt.dx > stage.width - ballR) {
          ballV = Offset(ballAt.dx < ballR ? ballV.dx.abs() * .7 : -ballV.dx.abs() * .7, ballV.dy);
          ballAt = Offset(ballAt.dx.clamp(ballR, stage.width - ballR), ballAt.dy);
        }
        final side = stage.width / 2 - 70 * k;
        if (t - thrownAt > .3) goal = (ballAt.dx - stage.width / 2).clamp(-side, side);
        final d = toPup(ballAt);
        if (t - thrownAt > .55 && (d.dx - 160).abs() < 105 && d.dy > 90) {
          ball = 'caught';
          caughtAt = hopAt = t;
          joyUntil = t + 1.2;
          HapticFeedback.lightImpact();
          burst('star', pupMouth, 7);
          say('+1 зоос');
          c.caughtBall();
          rise();
        }
      case 'caught':
        goal = x;
        ballAt = toStage(const Offset(160, 318) - Offset(0, pose.jump));
        if (t - caughtAt > 1) {
          ball = 'rest';
          ballAt = Offset(ballAt.dx, floor);
        }
    }
    final step = (mode == 'play' ? 430 : 230) * dt, d = goal - x;
    if (d.abs() <= step) {
      x = goal;
      return false;
    }
    x += d.sign * step;
    return true;
  }

  Offset foodAt(({CareFood food, Offset from, double at}) f) {
    final v = Curves.easeInOut.transform(((t - f.at) / .55).clamp(0.0, 1.0));
    return Offset.lerp(f.from, toStage(pupMouth), v)! - Offset(0, sin(v * pi) * 60);
  }

  String get hint {
    if (mode == 'food') return c.full ? 'Одоо цатгалан байна' : 'Хоолыг дарах юм уу чирж өгөөрэй';
    if (mode == 'bath') {
      if (rinse) return foam.isNotEmpty ? 'Усаар хөөсийг нь угаана' : c.clean > 95 ? 'Цэвэрхэн болсон, баярлалаа!' : 'Эхлээд савандаарай';
      return soaped ? 'Хөөсөрлөө! Одоо усаар угаагаарай' : 'Савангаар биеийг нь үрнэ';
    }
    if (mode == 'play') return 'Бөмбөгийг шидээрэй, би барина!';
    if (mode == 'wear') return 'Надад юу зохих бол?';
    final (m, s) = [(c.food, 'Гэдэс өлсөж байна…'), (c.clean, 'Усанд ормоор байна…'), (c.joy, 'Уйдаж байна, тоглоё!')].reduce((a, b) => a.$1 <= b.$1 ? a : b);
    return m < 40 ? s : 'Толгойг минь илээрэй!';
  }

  void rename() {
    final box = TextEditingController(text: c.name);
    void done() {
      c.rename(box.text);
      closeSheet();
    }

    openSheet('carename', (_) => SheetBody(title: 'Нэр өгөх', children: [
          ZField(label: 'Нэр', controller: box, hint: 'Зууми', maxLength: 14, caps: TextCapitalization.words, action: TextInputAction.done, onSubmit: (_) => done()),
          const SizedBox(height: 14),
          ZButton('Хадгалах', onTap: done),
        ]));
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (Z.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: Z.card,
        resizeToAvoidBottomInset: false,
        body: game != ''
            ? (game == 'catch' ? CatchGame(care: c, onEnd: back) : MatchHome(care: c, onEnd: back))
            : ListenableBuilder(
                listenable: c,
                builder: (context, _) => Column(children: [
                  Expanded(
                    child: Stack(children: [
                      Positioned.fill(child: _picture(pad.top)),
                      Positioned(left: 0, right: 0, top: pad.top + 10, child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: _head()))),
                    ]),
                  ),
                  _panel(pad.bottom),
                ]),
              ),
      ),
    );
  }

  void back() {
    setState(() => game = '');
    joyUntil = t + 2;
    rise();
  }

  Widget _head() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            CircleBtn(icon: 'back', size: 44, label: 'Буцах', onTap: () => Navigator.of(context).pop()),
            const SizedBox(width: 10),
            Expanded(
              child: Semantics(
                button: true,
                label: 'Нэр солих',
                child: Press(
                  onTap: rename,
                  scale: .97,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Flexible(child: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 18, weight: FontWeight.w800, spacing: -.4, height: 1.2))),
                      const SizedBox(width: 5),
                      Ico('edit', size: 14, color: Z.muted),
                    ]),
                    const SizedBox(height: 4),
                    Row(children: [
                      Text('${c.level}-р түвшин', style: Z.ui(size: 11.5, weight: FontWeight.w700, color: Z.muted, height: 1.1)),
                      const SizedBox(width: 7),
                      Expanded(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 90), child: Align(alignment: Alignment.centerLeft, child: SizedBox(width: 90, child: _Bar(c.xp / c.need, Z.chatInk, 5))))),
                    ]),
                  ]),
                ),
              ),
            ),
            const SizedBox(width: 8),
            CoinPill(c.coins),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: _Need('Цадсан', 'food', c.food, const Color(0xFFFF9A3D))),
            const SizedBox(width: 7),
            Expanded(child: _Need('Цэвэр', 'drop', c.clean, const Color(0xFF3FA9F5))),
            const SizedBox(width: 7),
            Expanded(child: _Need('Баяр', 'heartF', c.joy, const Color(0xFFFF5C93))),
          ]),
          const SizedBox(height: 9),
          IgnorePointer(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              child: Container(
                key: ValueKey(hint),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(color: Z.card.withValues(alpha: .92), borderRadius: BorderRadius.circular(16)),
                child: Text(hint, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 13, weight: FontWeight.w700)),
              ),
            ),
          ),
        ]),
      );

  Widget _picture(double padTop) => DragTarget<CareFood>(
        onWillAcceptWithDetails: (_) => foodNear = true,
        onLeave: (_) => foodNear = false,
        onAcceptWithDetails: (d) {
          foodNear = false;
          final box = context.findRenderObject() as RenderBox;
          feed(d.data, box.globalToLocal(d.offset) + const Offset(32, 32));
        },
        builder: (context, _, _) => LayoutBuilder(builder: (context, b) {
          stage = b.biggest;
          top = padTop + 142;
          ground = stage.height - min(34, stage.height * .06);
          if (t == 0) k = _fit;
          final scene = GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => tap(d.localPosition),
            onPanDown: (d) => panDown(d.localPosition),
            onPanUpdate: (d) => panMove(d.localPosition, d.delta),
            onPanEnd: (d) => panEnd(d.velocity.pixelsPerSecond),
            onPanCancel: () => finger = null,
            child: RepaintBoundary(child: CustomPaint(painter: _Scene(this), size: Size.infinite)),
          );
          final box = closetInside;
          return Stack(children: [
            Positioned.fill(child: scene),
            if (mode == 'wear' && box.height > 0)
              Positioned.fromRect(
                rect: box,
                child: IgnorePointer(ignoring: !shelves, child: AnimatedOpacity(opacity: shelves ? 1 : 0, duration: const Duration(milliseconds: 180), child: _clothes(box.size))),
              ),
          ]);
        }),
      );

  Widget _panel(double low) => Container(
        decoration: BoxDecoration(color: Z.card, boxShadow: Z.soft(.08)),
        width: double.infinity,
        padding: EdgeInsets.only(bottom: max(low * .75, 8)),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              AnimatedSize(
                duration: const Duration(milliseconds: 260),
                curve: Z.ease,
                alignment: Alignment.topCenter,
                child: SizedBox(
                  width: double.infinity,
                  child: switch (mode) {
                    'food' => _foods(),
                    'bath' => _tools(),
                    'wear' => _wears(),
                    'play' => _plays(),
                    _ => const SizedBox.shrink(),
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
                child: Row(children: [
                  for (final (m, text, pic) in const [('food', 'Хооллох', 'kibble'), ('bath', 'Угаах', 'soap'), ('wear', 'Хувцас', 'wear'), ('play', 'Тоглох', 'ball')])
                    Expanded(child: _Dock(text: text, on: mode == m, onTap: () => open(m), pic: m == 'wear' ? const PupPic(wear: {'hat': 'beanie'}, head: true, size: 34) : ThingPic(pic, size: 32))),
                ]),
              ),
            ]),
          ),
        ),
      );

  Widget _foods() => SizedBox(
        height: 118,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(12, 12, 12, 2), children: [
          for (final f in careFoods)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Draggable<CareFood>(
                data: f,
                affinity: Axis.vertical, // sideways the row itself scrolls
                maxSimultaneousDrags: c.full || c.coins < f.cost ? 0 : 1,
                // the food sits just above the finger, so it can be seen
                dragAnchorStrategy: (_, _, _) => const Offset(32, 50),
                onDragUpdate: (d) => carried = (context.findRenderObject() as RenderBox).globalToLocal(d.globalPosition) - const Offset(0, 18),
                onDragEnd: (_) => carried = null,
                feedback: ThingPic(f.id, size: 64),
                childWhenDragging: Opacity(opacity: .4, child: _foodTile(f)),
                child: _foodTile(f),
              ),
            ),
        ]),
      );

  Widget _foodTile(CareFood f) => _Tile(
        width: 92,
        label: '${f.name}, ${f.cost == 0 ? 'үнэгүй' : '${f.cost} зоос'}',
        dim: c.coins < f.cost,
        onTap: () => feed(f),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          ThingPic(f.id, size: 42),
          const SizedBox(height: 5),
          Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 11.5, weight: FontWeight.w700)),
          const SizedBox(height: 2),
          Price(f.cost),
        ]),
      );

  Widget _tools() => Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 2),
        child: Row(children: [
          for (final (r, id, text) in const [(false, 'soap', 'Савандах'), (true, 'shower', 'Угаах')]) ...[
            if (r) const SizedBox(width: 10),
            Expanded(
              child: _Tile(
                height: 66,
                label: text,
                on: rinse == r,
                onTap: () => setState(() => rinse = r),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [ThingPic(id, size: 40), const SizedBox(width: 10), Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 14, weight: FontWeight.w800)))]),
              ),
            ),
          ],
        ]),
      );

  Widget _wears() => Padding(padding: const EdgeInsets.fromLTRB(12, 12, 12, 2), child: Seg(items: careSlots, value: slot, bg: Z.mint, onChanged: (s) => setState(() => slot = s)));

  /// inside the wardrobe: the body's clothes hang from a rail, the rest lie on shelves
  Widget _clothes(Size z) {
    final all = [for (final w in careWears) if (w.slot == slot) w];
    final across = z.width > 270 ? 3 : 2, rows = (all.length / across).ceil();
    final double wide = z.width / across, h = (z.height / rows).clamp(wide < 80 ? 104.0 : 94.0, max(110.0, min(190.0, wide + 64)));
    return ListView(key: ValueKey(slot), padding: EdgeInsets.zero, physics: const ClampingScrollPhysics(), children: [
      for (var r = 0; r < rows; r++)
        SizedBox(
          height: h,
          child: Stack(children: [
            if (slot == 'body') Positioned(left: 0, right: 0, top: 7, child: Container(height: 4, color: Z.dark ? const Color(0xFF8088DD) : const Color(0xFFA9B4EE))),
            Positioned(left: 0, right: 0, bottom: 0, child: Container(height: 5, color: Z.dark ? const Color(0xFF4A4FA3) : Colors.white)),
            Row(children: [
              for (var i = r * across; i < (r + 1) * across; i++) Expanded(child: i < all.length ? _cloth(all[i], h, wide) : const SizedBox()),
            ]),
          ]),
        ),
    ]);
  }

  Widget _cloth(CareWear w, double h, double wide) {
    final mine = c.owned.contains(w.id), on = c.wear[w.slot] == w.id;
    return Semantics(
      button: true,
      selected: on,
      label: '${w.name}, ${mine ? (on ? 'өмссөн' : 'өмсөх') : '${w.cost} зоос'}',
      excludeSemantics: true,
      child: Press(
        onTap: () => pick(w),
        scale: .94,
        child: Container(
          height: h,
          margin: const EdgeInsets.fromLTRB(2, 2, 2, 6),
          padding: const EdgeInsets.fromLTRB(2, 3, 2, 3),
          decoration: BoxDecoration(color: on ? Z.chatInk.withValues(alpha: .14) : null, borderRadius: BorderRadius.circular(12), border: Border.all(color: on ? Z.chatInk : Colors.transparent, width: 2)),
          child: Opacity(
            opacity: !mine && c.coins < w.cost ? .5 : 1,
            child: Column(children: [
              Expanded(child: LayoutBuilder(builder: (_, b) => Align(alignment: w.slot == 'body' ? Alignment.topCenter : Alignment.bottomCenter, child: ClothPic(w.id, w.slot, size: max(0, min(min(b.maxWidth, b.maxHeight), 104)))))),
              const SizedBox(height: 4),
              Text(w.name, maxLines: wide < 110 ? 2 : 1, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: Z.ui(size: wide < 80 ? 9.5 : 10.5, weight: FontWeight.w700, spacing: -.2, height: 1.2)),
              const SizedBox(height: 1),
              mine ? Text(on ? 'Өмссөн' : 'Өмсөх', maxLines: 1, style: Z.ui(size: 11, weight: FontWeight.w800, color: Z.chatInk, height: 1.3)) : Price(w.cost),
            ]),
          ),
        ),
      ),
    );
  }

  void pick(CareWear w) {
    if (c.owned.contains(w.id)) {
      c.dress(w);
      if (c.wear[w.slot] != w.id) return;
    } else {
      if (!c.buy(w)) return toast('${w.cost - c.coins} зоос дутуу байна. Тоглоод цуглуулаарай.');
      say('−${w.cost} зоос');
    }
    HapticFeedback.lightImpact();
    joyUntil = t + 1.3;
    hopAt = t;
    burst('star', const Offset(160, 180), 8);
    rise();
  }

  Widget _plays() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 2),
        child: Row(children: [
          for (final (id, name, pic, best) in [('catch', 'Амттан барих', 'bone', c.best), ('match', 'Ижлийг нийлүүлэх', 'cake', c.stars.length)]) ...[
            if (id == 'match') const SizedBox(width: 8),
            Expanded(
              child: _Tile(
                height: 78,
                label: '$name тоглоом',
                onTap: () => setState(() {
                  ball = 'rest';
                  game = id;
                }),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: Row(children: [
                    id == 'match' ? const TilePic('heart') : ThingPic(pic, size: 40),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        FittedBox(fit: BoxFit.scaleDown, child: Text(name.replaceFirst(' ', '\n'), style: Z.ui(size: 13, weight: FontWeight.w800, height: 1.2))),
                        const SizedBox(height: 2),
                        Text(id == 'match' ? '${min(best + 1, MatchLevel.count)}-р үе' : best > 0 ? 'Дээд: $best' : 'Зоос цуглуулна', maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 11, color: Z.muted, height: 1.2)),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
          ],
        ]),
      );
}

/* ---------- the picture ---------- */
class _Scene extends CustomPainter {
  _Scene(this.s) : super(repaint: s.beat);
  final CareScreenState s;

  @override
  void paint(Canvas g, Size size) {
    g.clipRect(Offset.zero & size);
    final bath = s.mode == 'bath';
    paintRoom(g, size, s.ground, s.top, bath: bath);
    if (s.closet > 0) _wardrobe(g, size);
    final k = s.k;
    void pup(VoidCallback draw) {
      g.save();
      g.translate(s._corner.dx, s._corner.dy);
      g.scale(k);
      draw();
      g.restore();
    }

    pup(() => paintPup(g, s.pose, wear: bath ? const {} : s.c.wear, dirt: ((60 - s.c.clean) / 50).clamp(0.0, 1.0), shadow: !bath));
    if (bath) {
      pup(() {
        g.save();
        g.translate(0, -s.pose.jump);
        final fill = Paint()..color = const Color(0xF2FFFFFF), line = Paint()..color = const Color(0xFFBCD8FF)..style = PaintingStyle.stroke..strokeWidth = 2;
        for (final (o, r) in s.foam) {
          g.drawCircle(o, r, fill);
          g.drawCircle(o, r, line);
          g.drawCircle(o + Offset(-r * .35, -r * .35), r * .2, Paint()..color = const Color(0xFFDDEBFF));
        }
        g.restore();
        _tub(g);
      });
      final at = s.finger ?? s.toStage(const Offset(286, 250));
      paintThing(g, s.rinse ? 'shower' : 'soap', s.rinse ? at + const Offset(10, -14) : at, 36);
    }
    if (s.mode == 'play') {
      if (s.ball != 'held' && s.ball != 'caught') {
        final up = ((s.ground - CareScreenState.ballR - s.ballAt.dy) / 400).clamp(0.0, .8);
        g.drawOval(Rect.fromCenter(center: Offset(s.ballAt.dx, s.ground), width: 44 * (1 - up), height: 9 * (1 - up)), Paint()..color = Color.fromRGBO(7, 15, 54, .16 * (1 - up)));
      }
      paintThing(g, 'ball', s.ballAt, CareScreenState.ballR * 1.13, s.ballTurn);
    }
    final fl = s.flying;
    if (fl != null) paintThing(g, fl.food.id, s.foodAt(fl), 32 - 10 * ((s.t - fl.at) / .55).clamp(0.0, 1.0));
    for (final b in s.bits) {
      b.paint(g);
    }
  }

  /// comes in from the side, then its doors swing open; the clothes themselves are widgets over it
  void _wardrobe(Canvas g, Size size) {
    final dark = Z.dark, open = s._doors;
    final b = s.closetBox.shift(Offset((1 - s._slide) * (size.width - s.closetBox.left + 40), 0));
    if (b.height < 20) return;
    final wood = dark ? const Color(0xFF4A4FA3) : Colors.white, line = dark ? const Color(0xFF8088DD) : const Color(0xFFB4BEF5);
    final edge = Paint()..color = line..style = PaintingStyle.stroke..strokeWidth = 2.5..strokeJoin = StrokeJoin.round;
    g.drawOval(Rect.fromCenter(center: b.bottomCenter + const Offset(0, 7), width: b.width * 1.08, height: 14), Paint()..color = const Color(0x22070F36));
    for (final x in [b.left + 16, b.right - 16]) {
      g.drawRRect(RRect.fromLTRBR(x - 7, b.bottom - 6, x + 7, b.bottom + 7, const Radius.circular(4)), Paint()..color = line);
    }
    final frame = RRect.fromRectAndRadius(b, const Radius.circular(12));
    g.drawRRect(frame, Paint()..color = wood);
    g.drawRRect(frame, edge);
    final top = RRect.fromLTRBR(b.left - 6, b.top - 7, b.right + 6, b.top + 7, const Radius.circular(7));
    g.drawRRect(top, Paint()..color = wood);
    g.drawRRect(top, edge);
    final inside = Rect.fromLTRB(b.left + 9, b.top + 15, b.right - 9, b.bottom - 16);
    g.drawRect(inside, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: dark ? const [Color(0xFF171C48), Color(0xFF232A62)] : const [Color(0xFFDDE3FF), Color(0xFFEDF0FF)]).createShader(inside));
    // each door turns around its outer edge, to a little past straight out
    final turn = open * pi * .56, w = inside.width / 2 * cos(turn), far = 9 * sin(turn);
    for (final side in [-1.0, 1.0]) {
      final hinge = side < 0 ? inside.left : inside.right, free = hinge - side * w;
      final door = Path()
        ..moveTo(hinge, inside.top)
        ..lineTo(free, inside.top - far)
        ..lineTo(free, inside.bottom + far)
        ..lineTo(hinge, inside.bottom)
        ..close();
      g.drawPath(door, Paint()..color = open > .9 ? (dark ? const Color(0xFF3B4090) : const Color(0xFFE3E8FF)) : wood);
      g.drawPath(door, edge);
      if (w > 14) {
        g.drawPath(heartPath(Offset(free + side * min(12, w * .2), inside.center.dy), 6), Paint()..color = const Color(0xFF899DFE));
      }
    }
  }

  void _tub(Canvas g) {
    final body = Path()
      ..moveTo(18, 344)
      ..lineTo(302, 344)
      ..quadraticBezierTo(300, 436, 250, 436)
      ..lineTo(70, 436)
      ..quadraticBezierTo(20, 436, 18, 344)
      ..close();
    for (final x in [82.0, 238.0]) {
      g.drawOval(Rect.fromCenter(center: Offset(x, 437), width: 34, height: 16), Paint()..color = const Color(0xFFF2C14E));
    }
    g.drawPath(body, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white, Color(0xFFCFE4FF)]).createShader(body.getBounds()));
    g.drawPath(body, Paint()..color = const Color(0xFFA9C8F0)..style = PaintingStyle.stroke..strokeWidth = 3);
    // suds along the rim
    for (var i = 0; i < 9; i++) {
      final o = Offset(38 + i * 30.5, 338 - (i.isEven ? 4 : 0));
      g.drawCircle(o, i.isEven ? 17 : 13, Paint()..color = Colors.white);
      g.drawCircle(o, i.isEven ? 17 : 13, Paint()..color = const Color(0xFFD5E6FF)..style = PaintingStyle.stroke..strokeWidth = 2);
    }
    final rim = RRect.fromLTRBR(8, 340, 312, 358, const Radius.circular(9));
    g.drawRRect(rim, Paint()..color = Colors.white);
    g.drawRRect(rim, Paint()..color = const Color(0xFFA9C8F0)..style = PaintingStyle.stroke..strokeWidth = 3);
    g.drawPath(heartPath(const Offset(160, 396), 14), Paint()..color = const Color(0xFF7FB6F5));
  }

  @override
  bool shouldRepaint(_Scene o) => true;
}

/// the wall, the window (day or night, as outside), a picture, the floor and the rug; or the bathroom's tiles
void paintRoom(Canvas g, Size z, double ground, double top, {bool bath = false}) {
  final dark = Z.dark, w = z.width, floor = ground - 26;
  final wall = bath
      ? (dark ? const [Color(0xFF16305A), Color(0xFF1D3D6E)] : const [Color(0xFFCDEBFF), Color(0xFFE6F6FF)])
      : (dark ? const [Color(0xFF1B2150), Color(0xFF2A3272)] : const [Color(0xFFD9DFFF), Color(0xFFEFF1FF)]);
  final up = Rect.fromLTWH(0, 0, w, floor);
  g.drawRect(up, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: wall).createShader(up));
  if (bath) {
    final line = Paint()..color = Colors.white.withValues(alpha: dark ? .07 : .6)..strokeWidth = 2;
    for (var y = floor - 46; y > 0; y -= 46) {
      g.drawLine(Offset(0, y), Offset(w, y), line);
    }
    for (var x = w / 2 % 46; x < w; x += 46) {
      g.drawLine(Offset(x, 0), Offset(x, floor), line);
    }
  } else {
    // soft paw-less dots on the wall
    final dot = Paint()..color = Colors.white.withValues(alpha: dark ? .05 : .5);
    for (var r = 0; r * 44 < floor; r++) {
      for (var x = r.isEven ? 22.0 : 48.0; x < w; x += 52) {
        g.drawCircle(Offset(x, floor - 24 - r * 44), 3.2, dot);
      }
    }
    final hour = DateTime.now().hour, night = hour < 7 || hour >= 19;
    final s = min(w * .25, 120.0), win = RRect.fromRectAndRadius(Rect.fromLTWH(w * .045, top + 4, s, s * 1.12), const Radius.circular(16));
    g.drawRRect(win, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: night ? const [Color(0xFF0D1440), Color(0xFF3A3F94)] : const [Color(0xFF8FD0FF), Color(0xFFE2F6FF)]).createShader(win.outerRect));
    g.save();
    g.clipRRect(win);
    final o = win.outerRect;
    if (night) {
      g.drawCircle(o.topRight + Offset(-s * .3, s * .32), s * .15, Paint()..color = const Color(0xFFFFF1B8));
      g.drawCircle(o.topRight + Offset(-s * .37, s * .27), s * .13, Paint()..color = const Color(0xFF141B4E));
      for (final (x, y) in const [(.2, .3), (.38, .62), (.7, .72), (.18, .85)]) {
        g.drawCircle(o.topLeft + Offset(s * x, s * y), 1.7, Paint()..color = Colors.white);
      }
    } else {
      g.drawCircle(o.topRight + Offset(-s * .28, s * .28), s * .15, Paint()..color = const Color(0xFFFFD75E));
      for (final (x, y, r) in const [(.25, .62, .12), (.4, .56, .15), (.55, .63, .11)]) {
        g.drawCircle(o.topLeft + Offset(s * x, s * y), s * r, Paint()..color = Colors.white);
      }
      g.drawOval(Rect.fromCenter(center: o.bottomCenter + Offset(0, s * .06), width: s * 1.5, height: s * .4), Paint()..color = const Color(0xFF8ED69B));
    }
    g.restore();
    final frame = Paint()..color = dark ? const Color(0xFFB9C2F0) : Colors.white..style = PaintingStyle.stroke..strokeWidth = 6;
    g.drawRRect(win, frame);
    g.drawLine(o.topCenter, o.bottomCenter, frame..strokeWidth = 4);
    g.drawLine(o.centerLeft, o.centerRight, frame);
    // a picture of a bone on the other side
    final ps = s * .62, pic = RRect.fromRectAndRadius(Rect.fromLTWH(w * .955 - ps, top + 14, ps, ps), const Radius.circular(12));
    g.drawRRect(pic, Paint()..color = dark ? const Color(0xFF3E3889) : const Color(0xFFBEF0FF));
    paintThing(g, 'bone', pic.center, ps * .33);
    g.drawRRect(pic, Paint()..color = dark ? const Color(0xFF8F87F0) : const Color(0xFF899DFE)..style = PaintingStyle.stroke..strokeWidth = 5);
  }
  final down = Rect.fromLTRB(0, floor, w, z.height);
  g.drawRect(down, Paint()..color = bath ? (dark ? const Color(0xFF122848) : const Color(0xFFB4DDF5)) : (dark ? const Color(0xFF151A40) : const Color(0xFFC6CEFB)));
  g.drawRect(Rect.fromLTWH(0, floor - 5, w, 6), Paint()..color = dark ? const Color(0xFF3A448A) : Colors.white);
  if (!bath) {
    final rug = Rect.fromCenter(center: Offset(w / 2, ground - 2), width: min(w * .82, 420), height: min(40, (z.height - floor) * .8));
    g.drawOval(rug, Paint()..color = dark ? const Color(0xFF3E3889) : const Color(0xFF8F9FF8));
    g.drawOval(rug.deflate(6), Paint()..color = dark ? const Color(0xFF5049A8) : const Color(0xFFAAB7FF));
  }
}

/* ---------- small pieces ---------- */
class _Bar extends StatelessWidget {
  const _Bar(this.v, this.color, this.h);
  final double v, h;
  final Color color;
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(h),
        child: Container(
          height: h,
          color: Z.pine.withValues(alpha: .13),
          alignment: Alignment.centerLeft,
          child: TweenAnimationBuilder(
            tween: Tween(end: v.clamp(0.0, 1.0)),
            duration: const Duration(milliseconds: 450),
            curve: Z.ease,
            builder: (_, v, _) => FractionallySizedBox(widthFactor: v, heightFactor: 1, child: DecoratedBox(decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(h)))),
          ),
        ),
      );
}

/// one of the three needs: its picture, name and how much of it there is
class _Need extends StatelessWidget {
  const _Need(this.name, this.icon, this.v, this.color);
  final String name, icon;
  final double v;
  final Color color;
  @override
  Widget build(BuildContext context) => Semantics(
        label: '$name ${v.round()} хувь',
        excludeSemantics: true,
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 6, 9, 7),
          decoration: BoxDecoration(color: Z.card.withValues(alpha: .92), borderRadius: BorderRadius.circular(14)),
          child: Row(children: [
            Ico(icon, size: 17, color: color),
            const SizedBox(width: 6),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 10.5, weight: FontWeight.w700, height: 1.2)),
                const SizedBox(height: 3),
                _Bar(v / 100, v < 25 ? const Color(0xFFE5484D) : color, 6),
              ]),
            ),
          ]),
        ),
      );
}

class CoinDot extends StatelessWidget {
  const CoinDot({super.key, this.size = 20});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size, height: size,
        decoration: BoxDecoration(color: const Color(0xFFFFC93D), shape: BoxShape.circle, border: Border.all(color: const Color(0xFFE0A516), width: size * .08)),
        alignment: Alignment.center,
        child: Ico('pawF', size: size * .58, color: const Color(0xFF9A6A00)),
      );
}

class CoinPill extends StatelessWidget {
  const CoinPill(this.n, {super.key});
  final int n;
  @override
  Widget build(BuildContext context) => Semantics(
        label: '$n зоос',
        excludeSemantics: true,
        child: Container(
          height: 38,
          padding: const EdgeInsets.fromLTRB(8, 0, 13, 0),
          decoration: BoxDecoration(color: Z.card.withValues(alpha: .92), borderRadius: BorderRadius.circular(19)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [const CoinDot(size: 23), const SizedBox(width: 6), Text('$n', style: Z.ui(size: 15, weight: FontWeight.w800))]),
        ),
      );
}

class Price extends StatelessWidget {
  const Price(this.n, {super.key});
  final int n;
  @override
  Widget build(BuildContext context) => n == 0
      ? Text('Үнэгүй', style: Z.ui(size: 11, weight: FontWeight.w800, color: Z.chatInk, height: 1.3))
      : Row(mainAxisSize: MainAxisSize.min, children: [const CoinDot(size: 13), const SizedBox(width: 3), Text('$n', style: Z.ui(size: 11.5, weight: FontWeight.w800, height: 1.2))]);
}

class _Tile extends StatelessWidget {
  const _Tile({required this.child, required this.onTap, required this.label, this.on = false, this.dim = false, this.width, this.height});
  final Widget child;
  final VoidCallback onTap;
  final String label;
  final bool on, dim;
  final double? width, height;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: on,
        label: label,
        excludeSemantics: true,
        child: Press(
          onTap: onTap,
          scale: .95,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            width: width, height: height,
            padding: const EdgeInsets.symmetric(horizontal: 5),
            decoration: BoxDecoration(color: on ? Z.blueSoft : Z.mint, borderRadius: BorderRadius.circular(18), border: Border.all(color: on ? Z.chatInk : Colors.transparent, width: 2)),
            child: Opacity(opacity: dim ? .5 : 1, child: child),
          ),
        ),
      );
}

class _Dock extends StatelessWidget {
  const _Dock({required this.text, required this.pic, required this.on, required this.onTap});
  final String text;
  final Widget pic;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: on,
        label: text,
        excludeSemantics: true,
        child: Press(
          onTap: onTap,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: 54, height: 48,
              decoration: BoxDecoration(color: on ? Z.chatFill : Z.blueSoft, borderRadius: BorderRadius.circular(17)),
              alignment: Alignment.center,
              child: pic,
            ),
            const SizedBox(height: 4),
            Text(text, maxLines: 1, style: Z.ui(size: 11.5, weight: on ? FontWeight.w800 : FontWeight.w600, color: on ? Z.pine : Z.muted)),
          ]),
        ),
      );
}
