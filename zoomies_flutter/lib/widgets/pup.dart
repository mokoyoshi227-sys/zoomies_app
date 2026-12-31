import 'dart:math';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';

import '../theme.dart';

part 'pup_body.dart';

/// The puppy from the app icon, peeking over the edge of the sign-in card.
///
/// It rises from behind the card and rests its paws on the edge. Then it blinks now and then, flicks an
/// ear, sways a little, and glances around. While you type in a field it watches the text (its eyes
/// follow the end of what you've typed); while you type a hidden password it covers its eyes with
/// its paws, and peeks again if you show the password.
///
/// Drawn in a 320 × 275 design space. The card's edge is at 250 ([edge] of the width): the head stops
/// there, and the paws hang over it onto the card, so place the widget [edge] × width above the card.
class PeekPup extends StatefulWidget {
  const PeekPup({super.key, this.width, this.delay = 150, this.sad = false});
  /// null: as big as the space it is given (which should have the [aspect] shape)
  final double? width;
  /// the empty-cart puppy: droopy ears, worried brows, teary eyes, a frown and the odd sigh, peeking
  /// over the rim of an empty basket (drawn by the widget itself)
  final bool sad;
  final int delay;
  static const aspect = 275 / 320, edge = 250 / 320;
  @override
  State<PeekPup> createState() => _PeekPupState();
}

class _PeekPupState extends State<PeekPup> with SingleTickerProviderStateMixin {
  late final Ticker ticker = createTicker(_tick);
  final rnd = Random();
  final pose = _Pose();
  Duration last = Duration.zero;
  double t = 0; // seconds since the puppy started moving
  // when the next blink / ear flick / glance happens, and what is going on right now
  double nextBlink = 1.8, blinkAt = -9, nextFlick = 3.2, flickAt = -9, nextGlance = 1.2;
  bool doubleBlink = false;
  int flickEar = 0;
  Offset glance = Offset.zero;
  // the sad puppy: when it next looks up at you / sighs / sheds a tear
  double nextPlead = 2.2, pleadAt = -9, nextSigh = 3.4, sighAt = -9, nextTear = 1.6, tearAt = -9;

  @override
  void initState() {
    super.initState();
    Future.delayed(Duration(milliseconds: widget.delay), () {
      if (mounted) ticker.start();
    });
  }

  @override
  void dispose() {
    ticker.dispose();
    super.dispose();
  }

  /// the text field that has the keyboard, if any
  TextField? _field() => FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<TextField>();

  void _tick(Duration now) {
    final dt = ((now - last).inMicroseconds / 1e6).clamp(0.0, .05);
    last = now;
    t += dt;
    final calm = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    double ease(double from, double to, double speed) => from + (to - from) * (1 - exp(-dt * speed));

    // coming up from behind the card, then the paws land on its edge
    pose.rise = calm ? 1 : Z.spring.transform((t / 1.0).clamp(0.0, 1.0));
    pose.paws = calm ? 1 : Curves.easeOutBack.transform(((t - .55) / .45).clamp(0.0, 1.0));

    // what the puppy looks at
    final f = widget.sad ? null : _field();
    var look = Offset.zero;
    var shy = 0.0;
    if (widget.sad) {
      // mostly looking down; now and then it looks up at you with big eyes
      if (t > nextPlead) {
        pleadAt = t;
        nextPlead = t + 4.5 + rnd.nextDouble() * 3;
      }
      look = t - pleadAt < 1.8 ? const Offset(0, -.6) : Offset(sin(t * .5) * .15, .55);
    } else if (f != null) {
      final n = f.controller?.text.length ?? 0;
      look = Offset(-.75 + min(n, 26) / 26 * 1.5, .85); // down at the field, following the end of the text
      if (f.obscureText) shy = 1;
    } else {
      if (t > nextGlance) {
        glance = rnd.nextDouble() < .45 ? Offset.zero : Offset(rnd.nextDouble() * 1.6 - .8, rnd.nextDouble() * .9 - .5);
        nextGlance = t + 1.6 + rnd.nextDouble() * 2.6;
      }
      look = glance;
    }
    pose.look = Offset.lerp(pose.look, look, 1 - exp(-dt * 9))!;
    pose.shy = ease(pose.shy, shy, 7);

    // blinks: quick, sometimes twice
    if (t > nextBlink && pose.shy < .5) {
      blinkAt = t;
      doubleBlink = rnd.nextDouble() < .25;
      nextBlink = t + 2.4 + rnd.nextDouble() * 3.2;
    }
    final lidT = widget.sad ? .24 : .16; // a sad puppy blinks slowly
    double lid(double s) => s < 0 || s > lidT ? 0 : sin(s / lidT * pi);
    pose.blink = max(lid(t - blinkAt), doubleBlink ? lid(t - blinkAt - .22) : 0);

    // an ear flick: a fast twitch back and a springy return
    if (t > nextFlick && !calm) {
      flickAt = t;
      flickEar = rnd.nextInt(2);
      nextFlick = t + 3.5 + rnd.nextDouble() * 4;
    }
    final fs = t - flickAt;
    final flick = fs < 0 || fs > .5 ? 0.0 : (fs < .08 ? fs / .08 : exp(-(fs - .08) * 9) * cos((fs - .08) * 26));
    pose.earL = flickEar == 0 ? -.22 * flick : 0;
    pose.earR = flickEar == 1 ? .22 * flick : 0;
    pose.sad = widget.sad;
    if (widget.sad) {
      // droopy ears, which only twitch a little
      pose.earL = -.62 + pose.earL * .4;
      pose.earR = .62 + pose.earR * .4;
      // a sigh: the head sinks a little and comes back up slowly
      if (t > nextSigh && !calm) {
        sighAt = t;
        nextSigh = t + 5 + rnd.nextDouble() * 3;
      }
      final ss = t - sighAt;
      pose.sigh = ss < 0 || ss > 1.6 ? 0 : sin(ss / 1.6 * pi);
      // a tear runs down from one eye
      if (t > nextTear && !calm) {
        tearAt = t;
        nextTear = t + 5.5 + rnd.nextDouble() * 3;
      }
      final ts = (t - tearAt) / 2.2;
      pose.tear = ts < 0 || ts > 1 ? -1 : ts;
    }

    // a slow sway, leaning toward where it looks, and breathing
    pose.tilt = ease(pose.tilt, (calm ? 0 : (widget.sad ? .05 : .035) * sin(t * (widget.sad ? .6 : .9))) + pose.look.dx * .06, 6);
    pose.breathe = calm ? 0 : sin(t * (widget.sad ? 1.4 : 2.1));
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    pose.sad = widget.sad;
    final paint = CustomPaint(painter: _PupPainter(pose, Z.dark));
    final w = widget.width;
    return w == null ? paint : SizedBox(width: w, height: w * PeekPup.aspect, child: paint);
  }
}

class _Pose {
  double rise = 0, paws = 0, blink = 0, shy = 0, earL = 0, earR = 0, tilt = 0, breathe = 0, sigh = 0, tear = -1;
  bool sad = false;
  Offset look = Offset.zero;
}

const _navy = Color(0xFF070F36), _lime = Color(0xFFB2EB06), _brow = Color(0xFF3B4FE6);
const _c = Offset(160, 176), _r = 100.0; // the head
const _eyeL = Offset(124, 164), _eyeR = Offset(196, 164), _eyeR0 = 25.0;

Offset _at(double deg, double d) => _c + Offset(cos(deg * pi / 180), sin(deg * pi / 180)) * d;

Path _rotated(Path p, Offset pivot, double a) {
  if (a == 0) return p;
  final m = Matrix4.identity()
    ..translateByDouble(pivot.dx, pivot.dy, 0, 1)
    ..rotateZ(a)
    ..translateByDouble(-pivot.dx, -pivot.dy, 0, 1);
  return p.transform(Float64List.fromList(m.storage));
}

/// one pointy, slightly curved ear and its inner part; [side] -1 is left, 1 is right
(Path, Path, Offset) _ear(int side) {
  double x(double v) => side < 0 ? v : 320 - v;
  final a0 = side < 0 ? 210.0 : 330.0, a1 = side < 0 ? 250.0 : 290.0;
  final b0 = _at(a0, _r - 16), b1 = _at(a1, _r - 16), tip = Offset(x(72), 44);
  final outer = Path()
    ..moveTo(b0.dx, b0.dy)
    ..quadraticBezierTo(x(56), 104, tip.dx, tip.dy)
    ..quadraticBezierTo(x(108), 52, b1.dx, b1.dy)
    ..close();
  final base = (b0 + b1) / 2;
  final it = tip + (base - tip) * .2, ib = base + (tip - base) * .12;
  final d = ib - it, n = Offset(-d.dy, d.dx) / d.distance * 15;
  final inner = Path()
    ..moveTo(ib.dx + n.dx, ib.dy + n.dy)
    ..quadraticBezierTo(it.dx + n.dx * .2, it.dy + n.dy * .2, it.dx, it.dy)
    ..quadraticBezierTo(it.dx - n.dx * .2, it.dy - n.dy * .2, ib.dx - n.dx, ib.dy - n.dy)
    ..close();
  return (outer, inner, base);
}

final _earL = _ear(-1), _earR = _ear(1);

/// the round head with soft fur bumps along its top
final Path _skull = () {
  var p = Path()..addOval(Rect.fromCircle(center: _c, radius: _r));
  var i = 0;
  for (double a = 198; a <= 342; a += 16, i++) {
    p = Path.combine(PathOperation.union, p, Path()..addOval(Rect.fromCircle(center: _at(a, _r - 9), radius: i.isEven ? 17 : 14)));
  }
  return p;
}();

/// head + ears; the last few shapes are kept, since the ears rest at the same angles most of the time
final _outlines = <(double, double), Path>{};
Path _outline(Path l, Path r, double al, double ar) {
  final key = (al, ar);
  final hit = _outlines[key];
  if (hit != null) return hit;
  final p = Path.combine(PathOperation.union, Path.combine(PathOperation.union, _skull, l), r);
  if (_outlines.length > 8) _outlines.clear();
  _outlines[key] = p;
  return p;
}

Path _star(Offset c, double s) {
  final p = Path()..moveTo(c.dx, c.dy - s);
  for (final (dx, dy) in [(1.0, 0.0), (0.0, 1.0), (-1.0, 0.0), (0.0, -1.0)]) {
    p.quadraticBezierTo(c.dx, c.dy, c.dx + dx * s, c.dy + dy * s);
  }
  return p..close();
}

class _PupPainter extends CustomPainter {
  _PupPainter(this.p, this.dark);
  final _Pose p;
  final bool dark;

  @override
  void paint(Canvas g, Size size) {
    g.scale(size.width / 320);
    final up = (1 - p.rise) * 230;
    g.save();
    // the card's edge hides the head below it (the paws come later, on top of the card)
    g.clipRect(const Rect.fromLTRB(-200, -400, 520, 250));
    g.translate(0, up + p.sigh * 7);
    // lean and breathe around the bottom middle, where the neck would be
    g.translate(160, 250);
    g.rotate(p.tilt);
    g.scale(1 + p.breathe * .004, 1 + p.breathe * .01);
    g.translate(-160, -250);

    final el = _rotated(_earL.$1, _earL.$3, p.earL), er = _rotated(_earR.$1, _earR.$3, p.earR);
    final head = _outline(el, er, p.earL, p.earR);

    // the waves from the icon, following the head's outline; on the violet sign-in page only the innermost
    // one, since three of them look like a glow there
    final rings = dark ? const [Color(0xFF1A2152), Color(0xFF222C68), Color(0xFF2D3A85)] : const [Color(0xFFE6EAFF), Color(0xFFD3DAFF), Color(0xFFBCC7FF)];
    for (var i = p.sad ? 0 : 2; i < 3; i++) {
      final d = 34.0 - i * 11;
      final paint = Paint()..color = rings[i];
      g.drawPath(head, paint);
      g.drawPath(head, Paint()..color = rings[i]..style = PaintingStyle.stroke..strokeWidth = d * 2..strokeJoin = StrokeJoin.round);
    }
    g.drawPath(head.shift(const Offset(0, 5)), Paint()..color = const Color(0x332A3AB8)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9));

    // fur: white with a faint periwinkle shade; stroked with round joins so the ear tips are soft
    final fur = Paint()..shader = const RadialGradient(center: Alignment(-.25, -.45), radius: .9, colors: [Color(0xFFFFFFFF), Color(0xFFF0F2FF), Color(0xFFD3DAFF)], stops: [0, .55, 1]).createShader(const Rect.fromLTWH(40, 30, 240, 250));
    g.drawPath(head, fur);
    g.drawPath(head, Paint()..shader = fur.shader..style = PaintingStyle.stroke..strokeWidth = 7..strokeJoin = StrokeJoin.round);
    final inner = Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFB7C2FF), Color(0xFFDDE3FF)]).createShader(const Rect.fromLTWH(40, 40, 240, 90));
    g.drawPath(_rotated(_earL.$2, _earL.$3, p.earL), inner);
    g.drawPath(_rotated(_earR.$2, _earR.$3, p.earR), inner);

    // cheeks
    final blush = Paint()..color = const Color(0x55899DFE)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
    g.drawOval(Rect.fromCenter(center: const Offset(96, 200), width: 36, height: 20), blush);
    g.drawOval(Rect.fromCenter(center: const Offset(224, 200), width: 36, height: 20), blush);

    // eyes and brows (the brows lift a little when it looks up)
    final shut = max(p.blink, p.shy);
    _eye(g, _eyeL, shut);
    _eye(g, _eyeR, shut);
    final lift = -p.look.dy.clamp(-1.0, 0.0) * 4 + p.shy * 3;
    final brow = Paint()..color = _brow..style = PaintingStyle.stroke..strokeWidth = 4.5..strokeCap = StrokeCap.round;
    if (p.sad) {
      // worried brows: the inner ends go up
      for (final side in [-1.0, 1.0]) {
        final o = Offset(160 + side * 62, 133 - lift * .5), i = Offset(160 + side * 22, 119 - lift);
        g.drawPath(Path()..moveTo(o.dx, o.dy)..quadraticBezierTo((o.dx + i.dx) / 2, o.dy - 2, i.dx, i.dy), brow);
      }
    } else {
      g.drawArc(Rect.fromCircle(center: Offset(_eyeL.dx - 4, 128 - lift), radius: 20), pi * 1.22, pi * .34, false, brow);
      g.drawArc(Rect.fromCircle(center: Offset(_eyeR.dx + 4, 128 - lift), radius: 20), pi * 1.44, pi * .34, false, brow);
    }
    if (p.tear >= 0) {
      // a tear rolls from under the left eye down the cheek, then fades
      final k = p.tear, a = (k < .15 ? k / .15 : k > .7 ? (1 - k) / .3 : 1.0).clamp(0.0, 1.0);
      final d = _eyeL + Offset(-19, 28 + Curves.easeIn.transform(k) * 32);
      final drop = Path()
        ..moveTo(d.dx, d.dy - 13)
        ..quadraticBezierTo(d.dx + 9, d.dy - 1, d.dx, d.dy + 6)
        ..quadraticBezierTo(d.dx - 9, d.dy - 1, d.dx, d.dy - 13)
        ..close();
      g.drawPath(drop, Paint()..color = const Color(0xFF7FA6FF).withValues(alpha: .9 * a));
      g.drawCircle(d + const Offset(-2.4, -1.5), 2, Paint()..color = Colors.white.withValues(alpha: a));
    }

    // nose, mouth and the little lime tongue (it wiggles a bit as the puppy breathes)
    const nose = Offset(160, 199);
    g.drawRRect(RRect.fromRectAndCorners(Rect.fromCenter(center: nose, width: 26, height: 17), topLeft: const Radius.circular(8), topRight: const Radius.circular(8), bottomLeft: const Radius.circular(10), bottomRight: const Radius.circular(10)), Paint()..color = _navy);
    g.drawOval(Rect.fromCenter(center: nose + const Offset(-5, -3.5), width: 7, height: 3.4), Paint()..color = const Color(0x66FFFFFF));
    final ink = Paint()..color = _navy..style = PaintingStyle.stroke..strokeWidth = 3.4..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
    if (p.sad) {
      // a small frown, no tongue
      g.drawLine(nose + const Offset(0, 7), nose + const Offset(0, 13), ink);
      g.drawPath(Path()..moveTo(nose.dx - 14, nose.dy + 24)..quadraticBezierTo(nose.dx, nose.dy + 10, nose.dx + 14, nose.dy + 24), ink);
    } else {
    final tongue = nose + Offset(p.breathe * .6, 27 + p.breathe * .5);
    g.drawOval(Rect.fromCenter(center: tongue, width: 15, height: 17), Paint()..color = _lime);
    g.drawLine(nose + const Offset(0, 7), nose + const Offset(0, 15), ink);
    g.drawPath(
        Path()
          ..moveTo(nose.dx - 17, nose.dy + 15)
          ..quadraticBezierTo(nose.dx - 8.5, nose.dy + 24.5, nose.dx, nose.dy + 14.5)
          ..quadraticBezierTo(nose.dx + 8.5, nose.dy + 24.5, nose.dx + 17, nose.dy + 15),
        ink);
    }
    g.restore();

    if (p.sad) {
      // the rim of the empty basket it peeks over
      final rim = RRect.fromLTRBR(14, 246, 306, 275, const Radius.circular(14));
      g.drawRRect(rim.shift(const Offset(0, 3)), Paint()..color = const Color(0x262A3AB8)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
      g.drawRRect(rim, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: dark ? const [Color(0xFF2D3A85), Color(0xFF222C68)] : const [Color(0xFFD9DFFF), Color(0xFFC2CCFF)]).createShader(rim.outerRect));
      g.drawLine(const Offset(30, 251), const Offset(290, 251), Paint()..color = Colors.white.withValues(alpha: dark ? .12 : .6)..strokeWidth = 2.5..strokeCap = StrokeCap.round);
    }

    // paws: hanging over the card's edge, or up over the eyes while a password is typed
    if (p.paws > 0) {
      final s = Curves.easeInOutCubic.transform(p.shy.clamp(0.0, 1.0));
      for (final side in [-1, 1]) {
        final rest = Offset(160 + side * 56.0, 252 - (1 - p.paws) * 20);
        final cover = (side < 0 ? _eyeL : _eyeR) + Offset(side * 3.0, 6);
        // the head moved (rise and tilt), so aim the covering paw where the eye is now
        final eye = _turn(cover, p.tilt) + Offset(0, up);
        final at = Offset.lerp(rest, eye, s)!;
        _paw(g, at, Size.lerp(const Size(60, 34), const Size(64, 50), s)!, side * (-.12 + s * .28), p.paws.clamp(0.0, 1.0));
      }
    }
  }

  Offset _turn(Offset o, double a) {
    final d = o - const Offset(160, 250);
    return const Offset(160, 250) + Offset(d.dx * cos(a) - d.dy * sin(a), d.dx * sin(a) + d.dy * cos(a));
  }

  void _eye(Canvas g, Offset c, double shut) {
    const r = _eyeR0;
    final open = 1 - shut;
    if (open > .02) {
      g.save();
      // closing squashes the eye toward its middle line
      g.translate(c.dx, c.dy);
      g.scale(1, max(.06, open));
      g.translate(-c.dx, -c.dy);
      final white = c + const Offset(0, r * .16);
      g.drawCircle(white + const Offset(0, 2), r * 1.2, Paint()..color = const Color(0x553B4FE6)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
      g.drawCircle(white, r * 1.17, Paint()..color = const Color(0xFFFFFFFF));
      // the coloured part slides inside the white toward where it looks
      g.clipPath(Path()..addOval(Rect.fromCircle(center: white, radius: r * 1.17)));
      final i = c + Offset(p.look.dx * r * .24, p.look.dy * r * .2);
      final iris = Rect.fromCircle(center: i, radius: r);
      g.drawCircle(i, r, Paint()..shader = const RadialGradient(center: Alignment(-.35, -.4), radius: 1.05, colors: [Color(0xFF3346C8), Color(0xFF111A6B), _navy], stops: [0, .55, 1]).createShader(iris));
      g.drawPath(_star(i + const Offset(r * .28, -r * .34), r * .3), Paint()..color = const Color(0xFFFFFFFF));
      g.drawCircle(i + const Offset(r * .56, -r * .02), r * .085, Paint()..color = const Color(0xFFFFFFFF));
      if (p.sad) {
        // teary eyes: a pool of light along the bottom of the coloured part
        g.save();
        g.clipPath(Path()..addOval(iris));
        g.drawOval(Rect.fromCenter(center: i + const Offset(0, r * 1.02), width: r * 1.7, height: r * .75), Paint()..color = const Color(0x528FB4FF));
        g.drawOval(Rect.fromCenter(center: i + const Offset(0, r * 1.08), width: r * 1.5, height: r * .55), Paint()..color = const Color(0x33FFFFFF));
        g.restore();
        g.drawCircle(i + const Offset(-r * .42, r * .42), r * .1, Paint()..color = const Color(0xCCFFFFFF));
      }
      g.restore();
    }
    if (shut > .5) {
      // a closed eye: a soft upside-down smile
      final a = ((shut - .5) * 2).clamp(0.0, 1.0);
      g.drawArc(Rect.fromCenter(center: c + const Offset(0, 6), width: r * 1.5, height: r * .9), pi * 1.1, pi * .8, false,
          Paint()..color = _navy.withValues(alpha: a)..style = PaintingStyle.stroke..strokeWidth = 4.5..strokeCap = StrokeCap.round);
    }
  }

  void _paw(Canvas g, Offset c, Size s, double turn, double fade) {
    g.save();
    g.translate(c.dx, c.dy);
    g.rotate(turn);
    final r = Rect.fromCenter(center: Offset.zero, width: s.width, height: s.height);
    g.drawOval(r.shift(const Offset(0, 3)), Paint()..color = Color.fromRGBO(42, 58, 184, .18 * fade)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
    g.drawOval(r, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.fromRGBO(255, 255, 255, fade), Color.fromRGBO(226, 231, 255, fade)]).createShader(r));
    g.drawOval(r, Paint()..color = Color.fromRGBO(178, 190, 255, fade)..style = PaintingStyle.stroke..strokeWidth = 2);
    // two little lines between the toes
    final toe = Paint()..color = Color.fromRGBO(169, 182, 255, fade)..strokeWidth = 2.6..strokeCap = StrokeCap.round;
    for (final x in [-s.width * .17, s.width * .17]) {
      g.drawLine(Offset(x, -s.height / 2 + 3), Offset(x, -s.height / 2 + 3 + s.height * .26), toe);
    }
    g.restore();
  }

  @override
  bool shouldRepaint(_PupPainter o) => true;
}
