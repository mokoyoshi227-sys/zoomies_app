part of 'pup.dart';

/* The same puppy with a whole body, for the care game: it stands, eats, jumps, gets dirty and wears clothes. */

/// how the puppy stands at this moment
class PupPose {
  double jump = 0, squash = 0, shake = 0; // up from the floor, pressed down (1) or stretched (-1), sideways
  double armL = 0, armR = 0; // 0 hanging, 1 straight up
  double wag = 0, tilt = 0, breathe = 0, earL = 0, earR = 0;
  double blink = 0, happy = 0; // eyes: a quick blink, or closed with joy
  double open = 0; // the mouth
  double sad = 0;
  Offset look = Offset.zero;
}

/// the box [paintPup] draws in; the feet stand at [pupFeet]
const pupBox = Size(320, 440);
const pupFeet = 436.0;

/// where the mouth and the top of the head are, for food and for petting
const pupMouth = Offset(160, 250), pupHead = Offset(160, 206);

const _gold = Color(0xFFF2C14E), _violet = Color(0xFF564CD6), _pink = Color(0xFFFF8FC0), _red = Color(0xFFE5484D);

final Path _torso = Path()
  ..moveTo(160, 236)
  ..cubicTo(112, 236, 100, 280, 94, 326)
  ..cubicTo(88, 378, 112, 398, 160, 398)
  ..cubicTo(208, 398, 232, 378, 226, 326)
  ..cubicTo(220, 280, 208, 236, 160, 236)
  ..close();
final Path _tail = Path()
  ..moveTo(204, 372)
  ..cubicTo(238, 382, 276, 360, 278, 322)
  ..cubicTo(279, 302, 258, 298, 252, 314)
  ..cubicTo(246, 332, 228, 340, 206, 336)
  ..close();
final Path _arm = Path()..addRRect(RRect.fromLTRBR(-17, -10, 17, 60, const Radius.circular(17)));
Rect _foot(int side) => Rect.fromCenter(center: Offset(160 + side * 34.0, 391), width: 58, height: 32);

Matrix4 _spin(Offset pivot, double a) => Matrix4.identity()
  ..translateByDouble(pivot.dx, pivot.dy, 0, 1)
  ..rotateZ(a)
  ..translateByDouble(-pivot.dx, -pivot.dy, 0, 1);

Paint _fill(Color c) => Paint()..color = c;
Paint _pen(Color c, double w) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

/// Draws the puppy in [pupBox]. [wear]: the thing worn in each place (see care.dart); [dirt]: 0 clean … 1 very muddy.
void paintPup(Canvas g, PupPose p, {Map<String, String> wear = const {}, double dirt = 0, bool shadow = true}) {
  g.save();
  g.translate(0, 30); // room for tall hats
  if (shadow) {
    final near = (1 - p.jump / 170).clamp(.35, 1.0);
    g.drawOval(Rect.fromCenter(center: Offset(160 + p.shake, 405), width: 196 * near, height: 22 * near), Paint()..color = Color.fromRGBO(7, 15, 54, .16 * near)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
  }
  g.translate(160 + p.shake, 406 - p.jump);
  g.scale(1 + p.squash * .1, 1 - p.squash * .1 + p.breathe * .005);
  g.translate(-160, -406);

  final head = _outline(_rotated(_earL.$1, _earL.$3, p.earL), _rotated(_earR.$1, _earR.$3, p.earR), p.earL, p.earR);
  final headAt = _spin(const Offset(160, 258), p.tilt)..translateByDouble(0, p.breathe * 1.2, 0, 1);
  final tailAt = _spin(const Offset(212, 356), p.wag * .28);
  Matrix4 armAt(int side) => Matrix4.identity()
    ..translateByDouble(160 + side * 52, 284, 0, 1)
    ..rotateZ(-side * (.42 + (side < 0 ? p.armL : p.armR) * 2.1));
  void at(Matrix4 m, VoidCallback draw) {
    g.save();
    g.transform(m.storage);
    draw();
    g.restore();
  }

  final body = wear['body'];
  if (body == 'cape') _cape(g, p);

  // one soft outline around the whole puppy
  const ring = Color(0xFFBCC7FF);
  final edge = _pen(ring, 11);
  void outline(Path s) {
    g.drawPath(s, _fill(ring));
    g.drawPath(s, edge);
  }

  at(tailAt, () => outline(_tail));
  outline(_torso);
  for (final s in [-1, 1]) {
    outline(Path()..addOval(_foot(s)));
    at(armAt(s), () => outline(_arm));
  }
  at(headAt, () => outline(head));

  final fur = Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFDDE3FF), Color(0xFFFFFFFF), Color(0xFFE2E7FF)], stops: [0, .45, 1]).createShader(const Rect.fromLTWH(80, 240, 160, 160));
  at(tailAt, () => g.drawPath(_tail, fur));
  g.drawPath(_torso, fur);
  if (dirt > 0) _mud(g, _torso, const [(Offset(124, 340), 15.0), (Offset(192, 366), 18.0), (Offset(180, 312), 9.0)], dirt);
  if (body != null) _bodyWear(g, body);

  for (final s in [-1, 1]) {
    final f = _foot(s);
    g.drawOval(f, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white, Color(0xFFE2E7FF)]).createShader(f));
    g.drawOval(f, _pen(const Color(0xFFB2BEFF), 2));
    for (final x in [-8.0, 8.0]) {
      g.drawLine(f.center + Offset(x, 4), f.center + Offset(x, 12), _pen(const Color(0xFFA9B6FF), 2.6));
    }
    at(armAt(s), () {
      g.drawPath(_arm, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFF0F2FF), Colors.white]).createShader(const Rect.fromLTRB(-17, -10, 17, 60)));
      if (body != null) _sleeve(g, body);
      g.drawPath(_arm, _pen(const Color(0xFFB2BEFF), 2));
    });
  }

  at(headAt, () {
    g.drawPath(head.shift(const Offset(0, 4)), Paint()..color = const Color(0x262A3AB8)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    final face = Paint()..shader = const RadialGradient(center: Alignment(-.25, -.45), radius: .9, colors: [Color(0xFFFFFFFF), Color(0xFFF0F2FF), Color(0xFFD3DAFF)], stops: [0, .55, 1]).createShader(const Rect.fromLTWH(40, 30, 240, 250));
    g.drawPath(head, face);
    g.drawPath(head, Paint()..shader = face.shader..style = PaintingStyle.stroke..strokeWidth = 5..strokeJoin = StrokeJoin.round);
    final inner = Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFB7C2FF), Color(0xFFDDE3FF)]).createShader(const Rect.fromLTWH(40, 40, 240, 90));
    g.drawPath(_rotated(_earL.$2, _earL.$3, p.earL), inner);
    g.drawPath(_rotated(_earR.$2, _earR.$3, p.earR), inner);
    if (dirt > 0) _mud(g, head, const [(Offset(88, 214), 16.0), (Offset(222, 124), 13.0), (Offset(238, 206), 10.0), (Offset(112, 108), 9.0)], dirt);
    _face(g, p);
    final eyes = wear['eyes'], hat = wear['hat'];
    if (eyes != null) _glasses(g, eyes);
    if (hat != null) _hat(g, hat);
  });
  if (body == 'cape') {
    g.drawPath(Path()..moveTo(104, 258)..quadraticBezierTo(160, 304, 216, 258), _pen(const Color(0xFFD93A46), 13));
    g.drawCircle(const Offset(160, 282), 9, _fill(_gold));
    g.drawCircle(const Offset(160, 282), 9, _pen(const Color(0xFFDB9F22), 2.5));
  }
  final neck = wear['neck'];
  if (neck != null) _neck(g, neck);
  g.restore();
}

void _face(Canvas g, PupPose p) {
  final blush = Paint()..color = const Color(0x55899DFE)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
  for (final x in [96.0, 224.0]) {
    g.drawOval(Rect.fromCenter(center: Offset(x, 200), width: 36, height: 20), blush);
  }
  final eye = _PupPainter(_Pose()..look = p.look, false), shut = max(p.blink, p.happy);
  eye._eye(g, _eyeL, shut);
  eye._eye(g, _eyeR, shut);
  // the brows: raised a little, or with their inner ends up when it is sad
  final lift = -p.look.dy.clamp(-1.0, 0.0) * 4 + p.happy * 3, s = p.sad;
  for (final side in [-1.0, 1.0]) {
    final o = Offset(160 + side * 58, 126 - lift + s * 6), i = Offset(160 + side * 34, 118 - lift - s * 2);
    g.drawPath(Path()..moveTo(o.dx, o.dy)..quadraticBezierTo((o.dx + i.dx) / 2 + side * 2, i.dy - 6 + s * 8, i.dx, i.dy), _pen(_brow, 4.5));
  }
  const nose = Offset(160, 199);
  final ink = _pen(_navy, 3.4), open = p.open.clamp(0.0, 1.0);
  g.drawLine(nose + const Offset(0, 7), nose + Offset(0, 15 - s * 2), ink);
  if (open > .08) {
    // a round open mouth with the tongue at its bottom
    final m = Rect.fromCenter(center: nose + Offset(0, 16 + open * 14), width: 24 + open * 14, height: 6 + open * 30);
    g.drawOval(m, _fill(_navy));
    g.save();
    g.clipPath(Path()..addOval(m.deflate(2)));
    g.drawOval(Rect.fromCenter(center: m.bottomCenter - Offset(0, m.height * .12), width: m.width * .75, height: m.height * .55), _fill(_lime));
    g.restore();
  } else if (s > .5) {
    g.drawPath(Path()..moveTo(nose.dx - 14, nose.dy + 24)..quadraticBezierTo(nose.dx, nose.dy + 10, nose.dx + 14, nose.dy + 24), ink);
  } else {
    g.drawOval(Rect.fromCenter(center: nose + Offset(p.breathe * .6, 27 + p.breathe * .5), width: 15, height: 17), _fill(_lime));
    g.drawPath(
        Path()
          ..moveTo(nose.dx - 17, nose.dy + 15)
          ..quadraticBezierTo(nose.dx - 8.5, nose.dy + 24.5, nose.dx, nose.dy + 14.5)
          ..quadraticBezierTo(nose.dx + 8.5, nose.dy + 24.5, nose.dx + 17, nose.dy + 15),
        ink);
  }
  g.drawRRect(RRect.fromRectAndCorners(Rect.fromCenter(center: nose, width: 26, height: 17), topLeft: const Radius.circular(8), topRight: const Radius.circular(8), bottomLeft: const Radius.circular(10), bottomRight: const Radius.circular(10)), _fill(_navy));
  g.drawOval(Rect.fromCenter(center: nose + const Offset(-5, -3.5), width: 7, height: 3.4), _fill(const Color(0x66FFFFFF)));
}

void _mud(Canvas g, Path on, List<(Offset, double)> spots, double k) {
  g.save();
  g.clipPath(on);
  final c = _fill(const Color(0xFFA9886B).withValues(alpha: .62 * k.clamp(0.0, 1.0)));
  for (final (o, r) in spots) {
    // three overlapping rounds make one uneven spot
    var spot = Path()..addOval(Rect.fromCenter(center: o, width: r * 2.3, height: r * 1.6));
    spot = Path.combine(PathOperation.union, spot, Path()..addOval(Rect.fromCircle(center: o + Offset(r * .7, r * .5), radius: r * .6)));
    spot = Path.combine(PathOperation.union, spot, Path()..addOval(Rect.fromCircle(center: o + Offset(-r * .6, -r * .5), radius: r * .5)));
    g.drawPath(spot, c);
  }
  g.restore();
}

/* ---------- clothes ---------- */

void _cape(Canvas g, PupPose p) {
  final sway = p.wag * 6;
  final cape = Path()
    ..moveTo(112, 250)
    ..cubicTo(56, 286, 34 + sway, 340, 26 + sway, 384)
    ..quadraticBezierTo(58 + sway, 402, 92 + sway, 386)
    ..quadraticBezierTo(160 + sway, 410, 228 + sway, 386)
    ..quadraticBezierTo(262 + sway, 402, 294 + sway, 384)
    ..cubicTo(286 + sway, 340, 264, 286, 208, 250)
    ..close();
  g.drawPath(cape, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFF0555A), Color(0xFFC92F3F)]).createShader(cape.getBounds()));
  g.drawPath(cape, _pen(const Color(0xFFA82335), 2));
}

/// what covers the body; the head is drawn over its top
void _bodyWear(Canvas g, String id) {
  if (id == 'dress') {
    final skirt = Path()..moveTo(104, 312)..quadraticBezierTo(88, 350, 74, 372);
    for (var i = 0; i < 5; i++) {
      skirt.relativeQuadraticBezierTo(17.2, 16, 34.4, 0);
    }
    skirt
      ..quadraticBezierTo(232, 350, 216, 312)
      ..close();
    g.save();
    g.clipPath(_torso);
    g.drawRect(const Rect.fromLTRB(80, 230, 240, 330), _fill(_pink));
    g.restore();
    g.drawPath(skirt, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [_pink, Color(0xFFFFB9D8)]).createShader(skirt.getBounds()));
    g.drawPath(skirt, _pen(const Color(0xFFE56BA2), 2));
    for (final o in const [Offset(112, 356), Offset(142, 344), Offset(172, 360), Offset(202, 346)]) {
      g.drawCircle(o, 3.6, _fill(Colors.white));
    }
    g.drawPath(Path()..moveTo(104, 313)..quadraticBezierTo(160, 326, 216, 313), _pen(Colors.white, 6));
    return;
  }
  g.save();
  g.clipPath(_torso);
  switch (id) {
    case 'tee':
      g.drawRect(const Rect.fromLTRB(80, 230, 240, 364), _fill(Colors.white));
      for (var y = 278.0; y < 360; y += 20) {
        g.drawPath(Path()..moveTo(80, y)..quadraticBezierTo(160, y + 12, 240, y), _pen(_violet, 9));
      }
      g.drawPath(Path()..moveTo(80, 361)..quadraticBezierTo(160, 373, 240, 361), _pen(_violet, 5));
    case 'rain':
      g.drawRect(const Rect.fromLTRB(80, 230, 240, 384), _fill(const Color(0xFFFFD23F)));
      g.drawPath(Path()..moveTo(80, 380)..quadraticBezierTo(160, 392, 240, 380), _pen(const Color(0xFFE5B21E), 6));
      g.drawLine(const Offset(160, 270), const Offset(160, 392), _pen(const Color(0xFFE5B21E), 2.5));
      for (final y in [302.0, 330.0, 358.0]) {
        g.drawCircle(Offset(171, y), 5, _fill(_navy));
      }
      for (final x in [124.0, 208.0]) {
        g.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, 352), width: 26, height: 22), const Radius.circular(5)), _pen(const Color(0xFFE5B21E), 2.5));
      }
    case 'deel':
      g.drawRect(const Rect.fromLTRB(80, 230, 240, 400), Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF2F5BE0), Color(0xFF1E3FAE)]).createShader(const Rect.fromLTRB(80, 240, 240, 400)));
      // woven rings on the silk
      for (final o in const [Offset(118, 306), Offset(186, 306), Offset(124, 372), Offset(196, 372)]) {
        g.drawCircle(o, 7, _pen(const Color(0x66F2C14E), 1.8));
        g.drawCircle(o, 2.4, _fill(const Color(0x66F2C14E)));
      }
      // the edge that goes over to the side and down, with its knots
      final hem = Path()..moveTo(150, 262)..quadraticBezierTo(168, 290, 208, 292)..quadraticBezierTo(214, 340, 212, 400);
      g.drawPath(hem, _pen(_gold, 7));
      g.drawPath(hem, _pen(_red, 2));
      g.drawPath(Path()..moveTo(80, 390)..quadraticBezierTo(160, 402, 240, 390), _pen(_gold, 6));
      // the sash
      g.drawPath(Path()..moveTo(80, 334)..quadraticBezierTo(160, 348, 240, 334), _pen(const Color(0xFFFF9A2E), 17));
      g.drawPath(Path()..moveTo(80, 337)..quadraticBezierTo(160, 351, 240, 337), _pen(const Color(0xFFE07A12), 1.8));
      g.drawCircle(const Offset(184, 292), 4.5, _fill(_gold));
  }
  g.restore();
  if (id == 'deel') {
    g.drawRRect(RRect.fromLTRBR(118, 344, 130, 378, const Radius.circular(5)), _fill(const Color(0xFFFF9A2E)));
    g.drawRRect(RRect.fromLTRBR(131, 344, 142, 370, const Radius.circular(5)), _fill(const Color(0xFFE88618)));
  }
}

/// the arm hangs from (0, 0) down to 60
void _sleeve(Canvas g, String id) {
  final (Color, double, Color?)? s = switch (id) {
    'tee' => (Colors.white, 26, _violet),
    'dress' => (_pink, 16, Colors.white),
    'rain' => (const Color(0xFFFFD23F), 42, const Color(0xFFE5B21E)),
    'deel' => (const Color(0xFF2F5BE0), 44, _gold),
    _ => null,
  };
  if (s == null) return;
  g.save();
  g.clipPath(_arm);
  g.drawRect(Rect.fromLTRB(-20, -14, 20, s.$2), _fill(s.$1));
  if (id == 'tee') g.drawLine(const Offset(-20, 8), const Offset(20, 8), _pen(_violet, 8));
  if (s.$3 != null) g.drawLine(Offset(-20, s.$2), Offset(20, s.$2), _pen(s.$3!, 6));
  g.restore();
}

void _neck(Canvas g, String id) {
  Path under(double y, double sag) => Path()..moveTo(106, y)..quadraticBezierTo(160, y + sag, 214, y);
  switch (id) {
    case 'bandana':
      final b = Path()..moveTo(102, 256)..quadraticBezierTo(160, 296, 218, 256)..quadraticBezierTo(206, 296, 160, 330)..quadraticBezierTo(114, 296, 102, 256)..close();
      g.drawPath(b, _fill(_red));
      g.save();
      g.clipPath(b);
      for (final o in const [Offset(130, 284), Offset(160, 292), Offset(190, 284), Offset(145, 304), Offset(175, 304), Offset(160, 316)]) {
        g.drawCircle(o, 3.2, _fill(Colors.white));
      }
      g.restore();
      g.drawPath(b, _pen(const Color(0xFFB9303A), 2));
    case 'collar':
      g.drawPath(under(260, 42), _pen(_navy, 13));
      g.drawPath(under(260, 42), _pen(const Color(0xFFBEF0FF), 9));
      final tag = RRect.fromRectAndRadius(Rect.fromCenter(center: const Offset(160, 301), width: 32, height: 32), const Radius.circular(8));
      g.drawRRect(tag, _fill(Colors.white));
      g.drawRRect(tag, _pen(_navy, 2.5));
      for (final o in const [Offset(153, 294), Offset(167, 294), Offset(153, 308)]) {
        g.drawRect(Rect.fromCenter(center: o, width: 7, height: 7), _pen(_navy, 2));
      }
      g.drawRect(Rect.fromCenter(center: const Offset(166, 307), width: 5, height: 5), _fill(_navy));
    case 'bowtie':
      for (final s in [-1.0, 1.0]) {
        final w = Path()..moveTo(160, 281)..lineTo(160 + s * 32, 264)..quadraticBezierTo(160 + s * 40, 282, 160 + s * 32, 300)..close();
        g.drawPath(w, _fill(_violet));
        g.drawPath(w, _pen(_violet, 5));
        g.drawLine(Offset(160 + s * 12, 281), Offset(160 + s * 24, 276), _pen(const Color(0xFF8F87F0), 2.5));
      }
      g.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: const Offset(160, 281), width: 16, height: 20), const Radius.circular(6)), _fill(const Color(0xFF433AB5)));
    case 'scarf':
      final end = RRect.fromLTRBR(182, 276, 208, 336, const Radius.circular(6));
      g.drawRRect(end, _fill(const Color(0xFF2FB38E)));
      for (final y in [306.0, 320.0]) {
        g.drawLine(Offset(184, y), Offset(206, y), _pen(Colors.white, 4));
      }
      for (var x = 186.0; x < 208; x += 6) {
        g.drawLine(Offset(x, 336), Offset(x, 343), _pen(const Color(0xFF2FB38E), 3));
      }
      g.drawPath(under(260, 40), _pen(const Color(0xFF238C6F), 28));
      g.drawPath(under(260, 40), _pen(const Color(0xFF34C49C), 24));
      for (final x in [128.0, 160.0, 192.0]) {
        final y = 260 + 40 * 2 * ((x - 106) / 108) * (1 - (x - 106) / 108);
        g.drawLine(Offset(x - 2, y - 9), Offset(x + 2, y + 9), _pen(Colors.white, 4));
      }
  }
}

void _glasses(Canvas g, String id) {
  switch (id) {
    case 'round':
      for (final c in [_eyeL, _eyeR]) {
        g.drawCircle(c + const Offset(0, 4), 34, _fill(const Color(0x22BEF0FF)));
        g.drawCircle(c + const Offset(0, 4), 34, _pen(const Color(0xFFC98A1B), 5));
      }
      g.drawPath(Path()..moveTo(156, 160)..quadraticBezierTo(160, 155, 164, 160), _pen(const Color(0xFFC98A1B), 5));
    case 'sun':
      final lens = Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF3B3F78), _navy]).createShader(const Rect.fromLTRB(88, 140, 232, 194));
      for (final (l, r) in const [(88.0, 154.0), (166.0, 232.0)]) {
        final f = RRect.fromRectAndCorners(Rect.fromLTRB(l, 142, r, 192), topLeft: const Radius.circular(12), topRight: const Radius.circular(12), bottomLeft: const Radius.circular(24), bottomRight: const Radius.circular(24));
        g.drawRRect(f, lens);
        g.drawRRect(f, _pen(_navy, 4));
        g.drawLine(Offset(l + 14, 166), Offset(l + 26, 152), _pen(const Color(0x88FFFFFF), 5));
      }
      g.drawLine(const Offset(152, 150), const Offset(168, 150), _pen(_navy, 6));
    case 'hearts':
      for (final c in [_eyeL, _eyeR]) {
        final h = heartPath(c + const Offset(0, 4), 37);
        g.drawPath(h, _fill(const Color(0xB3FF6FA8)));
        g.drawPath(h, _pen(const Color(0xFFE5487F), 5));
        g.drawLine(c + const Offset(-20, -4), c + const Offset(-13, -13), _pen(const Color(0xAAFFFFFF), 4.5));
      }
      g.drawLine(const Offset(154, 158), const Offset(166, 158), _pen(const Color(0xFFE5487F), 5));
  }
}

void _hat(Canvas g, String id) {
  switch (id) {
    case 'bow':
      g.save();
      g.translate(206, 82);
      g.rotate(.35);
      for (final s in [-1.0, 1.0]) {
        final w = Path()..moveTo(0, 0)..cubicTo(s * 16, -30, s * 44, -28, s * 42, 0)..cubicTo(s * 44, 26, s * 16, 26, 0, 0)..close();
        g.drawPath(w, _fill(_pink));
        g.drawPath(w, _pen(const Color(0xFFE56BA2), 2.5));
        g.drawPath(Path()..moveTo(s * 9, -2)..quadraticBezierTo(s * 20, -8, s * 28, -6), _pen(const Color(0xFFE56BA2), 2.5));
      }
      g.drawCircle(Offset.zero, 9, _fill(const Color(0xFFFF6FA8)));
      g.restore();
    case 'beanie':
      final dome = Path()..moveTo(100, 96)..cubicTo(100, 30, 220, 30, 220, 96)..close();
      g.drawPath(dome, _fill(const Color(0xFF6E64E8)));
      g.save();
      g.clipPath(dome);
      for (var x = 112.0; x < 220; x += 16) {
        g.drawLine(Offset(x, 40), Offset(160 + (x - 160) * 1.12, 100), _pen(const Color(0xFF564CD6), 3));
      }
      g.restore();
      final band = RRect.fromLTRBR(94, 84, 226, 110, const Radius.circular(13));
      g.drawRRect(band, _fill(const Color(0xFFBEF0FF)));
      g.drawRRect(band, _pen(const Color(0xFF8FD3E8), 2));
      g.drawCircle(const Offset(160, 40), 17, _fill(Colors.white));
      g.drawCircle(const Offset(160, 40), 17, _pen(const Color(0xFFD3DAFF), 2.5));
    case 'wreath':
      const c = [_pink, _gold, Color(0xFF8F87F0), Color(0xFFFF9A6B), Color(0xFF7FC8FF)];
      g.drawPath(Path()..moveTo(94, 106)..quadraticBezierTo(160, 60, 226, 106), _pen(const Color(0xFF4FAE6A), 7));
      for (var i = 0; i < 5; i++) {
        final x = 98 + i * 31.0, t = (x - 94) / 132, o = Offset(x, 106 - 2 * t * (1 - t) * 46);
        g.drawOval(Rect.fromCenter(center: o + const Offset(15, 4), width: 15, height: 9), _fill(const Color(0xFF6CCB86)));
        for (var k = 0; k < 5; k++) {
          final a = k * 2 * pi / 5 - pi / 2;
          g.drawCircle(o + Offset(cos(a), sin(a)) * 7.5, 6.6, _fill(c[i]));
        }
        g.drawCircle(o, 5, _fill(i == 1 ? Colors.white : const Color(0xFFFFF1B8)));
      }
    case 'mongol':
      // a pointed silk crown, turned-up velvet brim, and a red knot on top
      final top = Path()..moveTo(102, 88)..cubicTo(110, 52, 144, 44, 160, 4)..cubicTo(176, 44, 210, 52, 218, 88)..close();
      g.drawPath(top, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF3D6BEF), Color(0xFF1E3FAE)]).createShader(top.getBounds()));
      g.drawPath(Path()..moveTo(160, 12)..lineTo(160, 80), _pen(_gold, 3));
      g.drawPath(Path()..moveTo(155, 26)..quadraticBezierTo(142, 58, 126, 80), _pen(_gold, 2.5));
      g.drawPath(Path()..moveTo(165, 26)..quadraticBezierTo(178, 58, 194, 80), _pen(_gold, 2.5));
      final brim = Path()..moveTo(90, 108)..quadraticBezierTo(82, 76, 98, 68)..quadraticBezierTo(160, 92, 222, 68)..quadraticBezierTo(238, 76, 230, 108)..quadraticBezierTo(160, 90, 90, 108)..close();
      g.drawPath(brim, _fill(_navy));
      g.drawPath(brim, _pen(_navy, 4));
      g.drawPath(Path()..moveTo(100, 72)..quadraticBezierTo(160, 95, 220, 72), _pen(_gold, 3));
      g.drawCircle(const Offset(160, 4), 9, _fill(_red));
      g.drawCircle(const Offset(157, 1), 2.6, _fill(const Color(0x99FFFFFF)));
    case 'crown':
      final k = Path()..moveTo(108, 96)..lineTo(102, 38)..lineTo(132, 64)..lineTo(160, 24)..lineTo(188, 64)..lineTo(218, 38)..lineTo(212, 96)..quadraticBezierTo(160, 82, 108, 96)..close();
      g.drawPath(k, _pen(const Color(0xFFDB9F22), 7));
      g.drawPath(k, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFE08A), _gold]).createShader(k.getBounds()));
      for (final (o, c) in const [(Offset(102, 36), _red), (Offset(160, 22), Color(0xFF7FC8FF)), (Offset(218, 36), _red)]) {
        g.drawCircle(o, 7, _fill(c));
      }
      for (final (o, c) in const [(Offset(134, 80), Color(0xFF7FC8FF)), (Offset(160, 76), _red), (Offset(186, 80), Color(0xFF7FC8FF))]) {
        g.drawCircle(o, 5.5, _fill(c));
      }
  }
}

Path heartPath(Offset c, double r) => Path()
  ..moveTo(c.dx, c.dy + r * .85)
  ..cubicTo(c.dx - r * 1.5, c.dy - r * .1, c.dx - r * .75, c.dy - r * 1.15, c.dx, c.dy - r * .42)
  ..cubicTo(c.dx + r * .75, c.dy - r * 1.15, c.dx + r * 1.5, c.dy - r * .1, c.dx, c.dy + r * .85)
  ..close();

/* ---------- food, toys and other small things ---------- */

/// one small thing, about 2 × [r] wide, around [c]: the foods of care.dart, 'bone', 'ball', 'sock', 'stone', 'soap', 'shower'
void paintThing(Canvas g, String id, Offset c, double r, [double turn = 0]) {
  g.save();
  g.translate(c.dx, c.dy);
  g.rotate(turn);
  g.scale(r / 50);
  switch (id) {
    case 'kibble':
      for (final o in const [Offset(-22, -12), Offset(0, -20), Offset(22, -12), Offset(-10, -8), Offset(12, -6)]) {
        g.drawCircle(o, 12, _fill(const Color(0xFFC98A4B)));
        g.drawCircle(o + const Offset(-3, -4), 3, _fill(const Color(0xFFE3B07A)));
      }
      final b = Path()..moveTo(-46, -8)..lineTo(46, -8)..lineTo(36, 32)..quadraticBezierTo(0, 40, -36, 32)..close();
      g.drawPath(b, _pen(_violet, 5));
      g.drawPath(b, _fill(const Color(0xFF6E64E8)));
      g.drawPath(heartPath(const Offset(0, 12), 11), _fill(Colors.white));
    case 'carrot':
      g.rotate(.7);
      for (final x in [-9.0, 0.0, 9.0]) {
        g.drawLine(const Offset(0, -24), Offset(x * 1.6, -46), _pen(const Color(0xFF4FAE6A), 8));
      }
      final k = Path()..moveTo(-17, -22)..quadraticBezierTo(0, -32, 17, -22)..quadraticBezierTo(16, 14, 0, 46)..quadraticBezierTo(-16, 14, -17, -22)..close();
      g.drawPath(k, _fill(const Color(0xFFFF8A3D)));
      for (final (a, b) in const [(Offset(-14, -8), Offset(-3, -6)), (Offset(13, 4), Offset(3, 6)), (Offset(-9, 16), Offset(-1, 18))]) {
        g.drawLine(a, b, _pen(const Color(0xFFDB6A1E), 3));
      }
    case 'fish':
      final t = Path()..moveTo(22, 0)..lineTo(46, -20)..quadraticBezierTo(40, 0, 46, 20)..close();
      g.drawPath(t, _pen(const Color(0xFF4E8FE0), 4));
      g.drawPath(t, _fill(const Color(0xFF4E8FE0)));
      g.drawOval(const Rect.fromLTRB(-46, -23, 30, 23), _fill(const Color(0xFF7FB6F5)));
      g.drawPath(Path()..moveTo(-18, -20)..quadraticBezierTo(-6, 0, -18, 20), _pen(const Color(0xFF4E8FE0), 3));
      for (final o in const [Offset(0, -6), Offset(12, 4), Offset(-2, 9)]) {
        g.drawArc(Rect.fromCircle(center: o, radius: 6), -pi / 2, pi, false, _pen(const Color(0xFF4E8FE0), 2.5));
      }
      g.drawCircle(const Offset(-29, -5), 5, _fill(Colors.white));
      g.drawCircle(const Offset(-30, -5), 2.8, _fill(_navy));
    case 'meat':
      g.rotate(-.6);
      g.drawLine(const Offset(18, 0), const Offset(40, 0), _pen(Colors.white, 13));
      g.drawCircle(const Offset(43, -7), 8, _fill(Colors.white));
      g.drawCircle(const Offset(43, 7), 8, _fill(Colors.white));
      g.drawPath(Path()..moveTo(26, -7)..lineTo(36, -7), _pen(const Color(0xFFD3DAFF), 2));
      final m = Path()..moveTo(26, 0)..cubicTo(14, -36, -48, -36, -46, 0)..cubicTo(-48, 36, 14, 36, 26, 0)..close();
      g.drawPath(m, _fill(const Color(0xFFB5562F)));
      g.drawPath(Path()..moveTo(-34, -6)..quadraticBezierTo(-28, -20, -10, -21), _pen(const Color(0xFFDD8557), 5));
    case 'cake':
      g.drawRRect(RRect.fromLTRBR(-36, -4, 36, 36, const Radius.circular(8)), _fill(const Color(0xFFFFE3B8)));
      g.drawRect(const Rect.fromLTRB(-36, 14, 36, 21), _fill(_pink));
      final ice = Path()..moveTo(-38, 2)..quadraticBezierTo(-38, -16, -22, -16)..lineTo(22, -16)..quadraticBezierTo(38, -16, 38, 2)..quadraticBezierTo(30, 12, 22, 2)..quadraticBezierTo(12, 14, 2, 2)..quadraticBezierTo(-8, 12, -18, 2)..quadraticBezierTo(-28, 12, -38, 2)..close();
      g.drawPath(ice, _fill(const Color(0xFFFFB9D8)));
      g.drawCircle(const Offset(0, -24), 9, _fill(_red));
      g.drawPath(Path()..moveTo(0, -32)..quadraticBezierTo(4, -42, 12, -44), _pen(const Color(0xFF4FAE6A), 3));
    case 'bone':
      g.rotate(-.6);
      final w = _pen(Colors.white, 15), l = _pen(const Color(0xFFB2BEFF), 20);
      for (final (p, extra) in [(l, 3.0), (w, 0.0)]) {
        g.drawLine(const Offset(-24, 0), const Offset(24, 0), p);
        for (final o in const [Offset(-31, -9), Offset(-31, 9), Offset(31, -9), Offset(31, 9)]) {
          g.drawCircle(o, 11 + extra, _fill(p.color));
        }
      }
    case 'ball':
      g.drawCircle(Offset.zero, 44, _fill(const Color(0xFFFF6B6B)));
      g.save();
      g.clipPath(Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: 44)));
      g.drawPath(Path()..moveTo(-50, -10)..quadraticBezierTo(0, 16, 50, -10), _pen(Colors.white, 13));
      g.drawPath(Path()..moveTo(-50, 16)..quadraticBezierTo(0, 42, 50, 16), _pen(const Color(0xFFFFD23F), 9));
      g.restore();
      g.drawOval(const Rect.fromLTRB(-24, -34, -4, -22), _fill(const Color(0x88FFFFFF)));
    case 'sock':
      final s = Path()..moveTo(-14, -40)..lineTo(16, -40)..lineTo(16, 4)..quadraticBezierTo(18, 14, 34, 18)..quadraticBezierTo(44, 36, 24, 38)..lineTo(4, 36)..quadraticBezierTo(-14, 32, -14, 10)..close();
      g.drawPath(s, _pen(const Color(0xFF7B8794), 5));
      g.drawPath(s, _fill(const Color(0xFFA7B1BC)));
      for (final y in [-26.0, -12.0]) {
        g.drawLine(Offset(-13, y), Offset(15, y), _pen(const Color(0xFF7B8794), 5));
      }
      g.drawPath(Path()..moveTo(0, 16)..lineTo(10, 24)..moveTo(10, 16)..lineTo(0, 24), _pen(const Color(0xFF5B6570), 3));
    case 'stone':
      final s = Path()..moveTo(-40, 22)..quadraticBezierTo(-44, -10, -16, -24)..quadraticBezierTo(14, -36, 34, -8)..quadraticBezierTo(48, 12, 38, 26)..quadraticBezierTo(0, 36, -40, 22)..close();
      g.drawPath(s, _fill(const Color(0xFF8A93A6)));
      g.drawPath(Path()..moveTo(-26, -2)..quadraticBezierTo(-20, -14, -6, -18), _pen(const Color(0xFFB4BCCB), 5));
      g.drawPath(Path()..moveTo(8, -6)..lineTo(16, 4)..lineTo(10, 14), _pen(const Color(0xFF6B7488), 3));
    case 'soap':
      final s = RRect.fromLTRBR(-42, -24, 42, 28, const Radius.circular(20));
      g.drawRRect(s, _fill(const Color(0xFFFFC93D)));
      g.drawRRect(s, _pen(const Color(0xFFE0A516), 3));
      for (final (o, q) in const [(Offset(-22, -6), 6.0), (Offset(2, 10), 7.0), (Offset(22, -8), 5.0), (Offset(-14, 14), 4.0), (Offset(26, 12), 4.0), (Offset(2, -12), 4.0)]) {
        g.drawCircle(o, q, _fill(const Color(0xFFE0A516)));
      }
      for (final (o, q) in const [(Offset(-30, -32), 9.0), (Offset(-10, -36), 12.0), (Offset(14, -32), 9.0)]) {
        g.drawCircle(o, q, _fill(Colors.white));
        g.drawCircle(o, q, _pen(const Color(0xFFBCD8FF), 2));
      }
    case 'shower':
      g.drawPath(Path()..moveTo(40, 40)..quadraticBezierTo(34, -14, -2, -20), _pen(const Color(0xFF8A93A6), 10));
      g.save();
      g.rotate(-.35);
      g.drawRRect(RRect.fromLTRBAndCorners(-36, -26, 22, 0, topLeft: const Radius.circular(18), topRight: const Radius.circular(18), bottomLeft: const Radius.circular(5), bottomRight: const Radius.circular(5)), _fill(const Color(0xFFA7B1C4)));
      g.restore();
      for (final o in const [Offset(-36, 14), Offset(-20, 24), Offset(-4, 16), Offset(-30, 36), Offset(-10, 40)]) {
        g.drawLine(o, o + const Offset(-3, 8), _pen(const Color(0xFF6DB8FF), 5));
      }
  }
  g.restore();
}

/// a small thing as a picture
class ThingPic extends StatelessWidget {
  const ThingPic(this.id, {super.key, this.size = 44});
  final String id;
  final double size;
  @override
  Widget build(BuildContext context) => RepaintBoundary(child: CustomPaint(size: Size.square(size), painter: _ThingPainter(id)));
}

class _ThingPainter extends CustomPainter {
  const _ThingPainter(this.id);
  final String id;
  @override
  void paint(Canvas canvas, Size size) => paintThing(canvas, id, size.center(Offset.zero), size.shortestSide / 2);
  @override
  bool shouldRepaint(_ThingPainter o) => o.id != id;
}

/// the puppy standing still, [head]: only its upper part, close by
class PupPic extends StatelessWidget {
  const PupPic({super.key, this.wear = const {}, this.head = false, required this.size});
  final Map<String, String> wear;
  final bool head;
  final double size;
  @override
  Widget build(BuildContext context) => RepaintBoundary(child: ClipRect(child: CustomPaint(size: Size.square(size), painter: _PupPic(wear, head))));
}

class _PupPic extends CustomPainter {
  const _PupPic(this.wear, this.head);
  final Map<String, String> wear;
  final bool head;
  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / (head ? 270 : 440);
    canvas.scale(k);
    canvas.translate(size.width / k / 2 - 160, head ? -22 : 2);
    paintPup(canvas, PupPose(), wear: wear, shadow: false);
  }

  @override
  bool shouldRepaint(_PupPic o) => o.head != head || o.wear.toString() != wear.toString();
}

/// one piece of clothing by itself: the body's on a hanger, the rest as it would lie on a shelf
class ClothPic extends StatelessWidget {
  const ClothPic(this.id, this.slot, {super.key, required this.size});
  final String id, slot;
  final double size;
  @override
  Widget build(BuildContext context) => RepaintBoundary(child: CustomPaint(size: Size.square(size), painter: _ClothPic(id, slot)));
}

class _ClothPic extends CustomPainter {
  const _ClothPic(this.id, this.slot);
  final String id, slot;

  @override
  void paint(Canvas g, Size size) {
    final body = slot == 'body';
    final r = switch (slot) {
      'body' => id == 'cape' ? const Rect.fromLTRB(20, 200, 300, 408) : const Rect.fromLTRB(56, 200, 264, 404),
      'eyes' => const Rect.fromLTRB(80, 122, 240, 212),
      'neck' => const Rect.fromLTRB(98, 240, 222, 346),
      _ => id == 'bow' ? const Rect.fromLTRB(156, 46, 256, 118) : const Rect.fromLTRB(84, -6, 236, 118),
    };
    final k = min(size.width / r.width, size.height / r.height);
    // a hanger hangs from the top, the rest stands on the shelf
    g.translate(size.width / 2, body ? 0 : size.height - r.height * k);
    g.scale(k);
    g.translate(-r.center.dx, -r.top);
    if (!body) {
      switch (slot) {
        case 'eyes':
          _glasses(g, id);
        case 'neck':
          _neck(g, id);
        default:
          _hat(g, id);
      }
      return;
    }
    final wire = _pen(const Color(0xFFB98A5A), 6);
    g.drawPath(Path()..moveTo(160, 238)..lineTo(160, 226)..cubicTo(178, 222, 174, 202, 160, 204)..cubicTo(154, 205, 151, 209, 151, 213), wire);
    g.drawPath(Path()..moveTo(112, 268)..quadraticBezierTo(118, 250, 160, 238)..quadraticBezierTo(202, 250, 208, 268), wire);
    if (id == 'cape') {
      _cape(g, PupPose());
      g.drawPath(Path()..moveTo(112, 254)..quadraticBezierTo(160, 282, 208, 254), _pen(const Color(0xFFD93A46), 13));
      g.drawCircle(const Offset(160, 268), 9, _fill(_gold));
      return;
    }
    for (final s in [-1, 1]) {
      g.save();
      g.translate(160 + s * 48, 276);
      g.rotate(-s * .62);
      _sleeve(g, id);
      g.restore();
    }
    _bodyWear(g, id);
  }

  @override
  bool shouldRepaint(_ClothPic o) => o.id != id;
}
