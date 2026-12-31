import 'dart:math';

import 'package:material_ui/material_ui.dart';

/// The glossy blocks of the matching game: a coloured glass block with a picture pressed into it.
/// Everything is drawn on a block 316 wide; the pressed pictures on a sheet of 500, laid at 60,60 at .4 of its size.
const tiles = ['heart', 'leaf', 'star', 'sun', 'moon', 'drop', 'ice']; // the last is only a goal: the ice over a place

class _Look {
  const _Look(this.edge, this.rim, this.body, this.dark, this.light, this.top, this.low, this.shade);
  final int edge; // the thin line around
  final List<int> rim; // the outer rim: top, middle, bottom
  final List<int> body; // the inside, from top to bottom
  final int dark, light; // the walls of the pressed picture: upper and lower
  final int top, low, shade; // its floor, and the shade along the edge of the floor
}

const _looks = {
  'heart': _Look(0xFF520504, [0xFFEC1014, 0xFFAA0909, 0xFF930505], [0xFFF58C90, 0xFFEC383D, 0xFFE50A0E, 0xFFD4090B, 0xFFB40706, 0xFFC00808], 0xFFE3060C, 0xFFF1595E, 0xFFDF0909, 0xFFDF0909, 0xFFA80407),
  'leaf': _Look(0xFF024203, [0xFF11DE07, 0xFF04960A, 0xFF036A00], [0xFF1BFF1E, 0xFF11E00E, 0xFF09C408, 0xFF05AC02, 0xFF018F00, 0xFF049D00], 0xFF02AC02, 0xFF14DE16, 0xFF0DD10B, 0xFF05B204, 0xFF018A02),
  'star': _Look(0xFFB36F02, [0xFFFFF107, 0xFFF5C200, 0xFFEDA900], [0xFFFFF719, 0xFFFFF205, 0xFFFCE700, 0xFFF1D600, 0xFFF2C200, 0xFFF5CA00], 0xFFF2CA00, 0xFFFFF012, 0xFFFFEA00, 0xFFF9D500, 0xFFDDA800),
  'sun': _Look(0xFF7A3500, [0xFFFFA000, 0xFFF27000, 0xFFC95800], [0xFFFDC311, 0xFFFFA503, 0xFFFF8F00, 0xFFFF7C00, 0xFFEE6902, 0xFFFF7000], 0xFFFF8A00, 0xFFFFA300, 0xFFFF8B00, 0xFFFF7900, 0xFFC95600),
  'moon': _Look(0xFF93303F, [0xFFFC92AD, 0xFFE46882, 0xFFD25068], [0xFFFEC0D0, 0xFFFC9DB6, 0xFFF888A2, 0xFFEF7492, 0xFFE1627A, 0xFFE86981], 0xFFF9849F, 0xFFFDA8BC, 0xFFFC9AB3, 0xFFF27595, 0xFFCE5674),
  'drop': _Look(0xFF023876, [0xFF04BDF8, 0xFF027AD3, 0xFF005AB4], [0xFF0AD6FA, 0xFF02C2FB, 0xFF02ADF4, 0xFF0296E8, 0xFF0177CC, 0xFF0087D9], 0xFF0099E6, 0xFF00C0FB, 0xFF03B0FA, 0xFF007ACF, 0xFF005EB0),
};

final _shapes = <String, Path>{};
Path _shape(String id) => _shapes[id] ??= () {
      final p = Path();
      switch (id) {
        case 'heart':
          p
            ..moveTo(243, 126)
            ..cubicTo(218, 98, 186, 88, 155, 90)
            ..cubicTo(85, 93, 38, 140, 38, 205)
            ..cubicTo(38, 300, 120, 370, 215, 440)
            ..quadraticBezierTo(243, 462, 271, 440)
            ..cubicTo(366, 370, 448, 300, 448, 205)
            ..cubicTo(448, 140, 401, 93, 331, 90)
            ..cubicTo(300, 88, 268, 98, 243, 126);
        case 'leaf':
          p
            ..moveTo(64, 412)
            ..cubicTo(98, 388, 110, 350, 113, 300)
            ..cubicTo(116, 220, 135, 135, 230, 124)
            ..quadraticBezierTo(262, 120, 280, 126)
            ..quadraticBezierTo(290, 130, 288, 146)
            ..cubicTo(282, 215, 250, 285, 212, 334)
            ..cubicTo(285, 275, 322, 200, 343, 100)
            ..quadraticBezierTo(346, 88, 358, 90)
            ..lineTo(384, 94)
            ..quadraticBezierTo(394, 97, 390, 108)
            ..lineTo(376, 152)
            ..cubicTo(420, 175, 440, 215, 435, 262)
            ..cubicTo(424, 372, 330, 450, 215, 450)
            ..cubicTo(150, 450, 100, 442, 68, 430)
            ..quadraticBezierTo(56, 422, 64, 412);
        case 'star':
          p
            ..moveTo(230, 78)
            ..quadraticBezierTo(245, 54, 260, 78)
            ..cubicTo(285, 110, 300, 150, 322, 170)
            ..cubicTo(365, 165, 410, 172, 440, 190)
            ..quadraticBezierTo(458, 203, 445, 220)
            ..cubicTo(425, 250, 395, 275, 373, 303)
            ..cubicTo(385, 345, 392, 390, 386, 428)
            ..quadraticBezierTo(382, 451, 356, 448)
            ..cubicTo(315, 443, 280, 420, 245, 408)
            ..cubicTo(210, 420, 175, 443, 134, 448)
            ..quadraticBezierTo(108, 451, 104, 428)
            ..cubicTo(98, 390, 105, 345, 117, 303)
            ..cubicTo(95, 275, 65, 250, 45, 220)
            ..quadraticBezierTo(32, 203, 50, 190)
            ..cubicTo(80, 172, 125, 165, 168, 170)
            ..cubicTo(190, 150, 205, 110, 230, 78);
        case 'sun':
          const c = Offset(240, 252);
          var all = Path()..addOval(Rect.fromCircle(center: c, radius: 136));
          final ray = Path()..addRRect(RRect.fromLTRBR(-20, -201, 20, 0, const Radius.circular(20)));
          for (var i = 0; i < 8; i++) {
            final turn = Matrix4.translationValues(c.dx, c.dy, 0)..rotateZ(i * pi / 4);
            all = Path.combine(PathOperation.union, all, ray.transform(turn.storage));
          }
          return all;
        case 'moon':
          p
            ..moveTo(192, 75)
            ..arcToPoint(const Offset(70, 378), radius: const Radius.circular(190), largeArc: true)
            ..arcToPoint(const Offset(192, 75), radius: const Radius.circular(166), clockwise: false);
        case 'drop':
          p
            ..moveTo(232, 93)
            ..quadraticBezierTo(245, 70, 258, 93)
            ..cubicTo(300, 165, 345, 225, 364, 256)
            ..arcToPoint(const Offset(126, 256), radius: const Radius.circular(135), largeArc: true)
            ..cubicTo(145, 225, 190, 165, 232, 93);
      }
      return p..close();
    }();

/// one block in the middle of [c], [size] wide
void paintTile(Canvas g, String id, Offset c, double size) {
  if (id == 'ice') return paintIce(g, c, size, 2);
  final l = _looks[id]!;
  g.save();
  g.translate(c.dx - size / 2, c.dy - size / 2);
  g.scale(size / 316);
  Paint down(List<int> colors, List<double> at) => Paint()
    ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [for (final v in colors) Color(v)], stops: [for (final y in at) y / 316]).createShader(const Rect.fromLTWH(0, 0, 316, 316));
  MaskFilter soft(double s) => MaskFilter.blur(BlurStyle.normal, s);

  final whole = RRect.fromLTRBR(0, 0, 316, 316, const Radius.circular(70)), rim = RRect.fromLTRBR(5.5, 5.5, 310.5, 310.5, const Radius.circular(65));
  final pane = RRect.fromLTRBR(26, 26, 290, 301, const Radius.circular(56));
  g.drawRRect(whole.shift(const Offset(0, 7)), Paint()..color = const Color(0x66000000)..maskFilter = soft(5));
  g.drawRRect(whole, Paint()..color = Color(l.edge));
  g.save();
  g.clipRRect(rim);
  g.drawRRect(rim, down(l.rim, const [6, 170, 300]));
  g.drawRRect(pane.deflate(3), down(l.body, const [70, 150, 205, 240, 280, 300])..maskFilter = soft(12));
  // the lower edge of the inside is sharp, the upper melts into the rim
  final floor = l.body.last & 0xFFFFFF;
  g.drawRRect(pane, down([floor, floor, l.body[4] & 0xFFFFFF | 0x99000000, l.body.last], const [0, 205, 275, 300]));
  g.restore();

  // the shine along the top
  final glass = Path.combine(PathOperation.difference, Path()..addRRect(pane), Path()..addRRect(RRect.fromLTRBR(26, 69, 290, 400, const Radius.circular(56))));
  g.drawPath(glass, down(const [0xC8FFFFFF, 0xB8FFFFFF, 0x70FFFFFF, 0x00FFFFFF], const [26, 50, 70, 108]));

  // the pressed picture
  final p = _shape(id);
  g.save();
  g.translate(60, 60);
  g.scale(.4);
  void wall(double dy, int color) {
    final q = p.shift(Offset(0, dy)), paint = Paint()..color = Color(color)..maskFilter = soft(2);
    g.drawPath(q, paint);
    g.drawPath(q, paint..style = PaintingStyle.stroke..strokeWidth = 14..strokeJoin = StrokeJoin.round);
  }

  wall(18, l.light);
  wall(-20, l.dark);
  final sheet = const Rect.fromLTWH(0, 60, 500, 400);
  g.save();
  g.clipPath(p);
  g.drawRect(sheet, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(l.top), Color(l.low)]).createShader(sheet));
  // light comes from above: the shade lies under the upper edge
  final around = Path()
    ..fillType = PathFillType.evenOdd
    ..addRect(const Rect.fromLTWH(-200, -200, 900, 900))
    ..addPath(p, const Offset(0, 5));
  g.drawPath(around, Paint()..color = Color(l.shade).withValues(alpha: .75)..maskFilter = soft(9));
  if (id == 'leaf') {
    final vein = Path()
      ..moveTo(340, 110)
      ..cubicTo(320, 205, 275, 295, 172, 392)
      ..cubicTo(272, 330, 326, 235, 356, 120)
      ..close();
    g.drawPath(vein, Paint()..color = Color(l.dark)..maskFilter = soft(2));
  }
  g.restore();
  g.restore();

  void spot(Offset at, double long, double short, Color color) {
    g.save();
    g.translate(at.dx, at.dy);
    g.rotate(-pi / 4);
    g.drawOval(Rect.fromCenter(center: Offset.zero, width: long * 2, height: short * 2), Paint()..color = color);
    g.restore();
  }

  spot(const Offset(54, 55), 21, 16.5, Colors.white);
  spot(const Offset(272, 279), 13, 10.5, Color(l.body[2]));
  g.restore();
}

class TilePic extends StatelessWidget {
  const TilePic(this.id, {super.key, this.size = 40});
  final String id;
  final double size;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(child: CustomPaint(size: Size.square(size), painter: _TilePainter(id)));
}

class _TilePainter extends CustomPainter {
  const _TilePainter(this.id);
  final String id;
  @override
  void paint(Canvas g, Size z) => paintTile(g, id, z.center(Offset.zero), z.shortestSide * .94);
  @override
  bool shouldRepaint(_TilePainter o) => o.id != id;
}

/// Ice over a place: one layer lets the block be seen well, two are thicker. [layers] 1 or 2.
void paintIce(Canvas g, Offset c, double size, int layers) {
  g.save();
  g.translate(c.dx - size / 2, c.dy - size / 2);
  g.scale(size / 100);
  const box = Rect.fromLTWH(0, 0, 100, 100);
  final all = RRect.fromRectAndRadius(box, const Radius.circular(20)), thick = layers > 1;
  Paint line(Color c, double w) => Paint()..color = c..style = PaintingStyle.stroke..strokeWidth = w..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
  g.drawRRect(all, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: thick ? const [Color(0xE6F4FCFF), Color(0xB08FD6FF), Color(0xCCD5F2FF)] : const [Color(0x8CF4FCFF), Color(0x3D8FD6FF), Color(0x66D5F2FF)]).createShader(box));
  g.save();
  g.clipRRect(all);
  final shine = Paint()..color = Color(thick ? 0x99FFFFFF : 0x66FFFFFF);
  g.drawPath(Path()..addPolygon(const [Offset(0, 46), Offset(46, 0), Offset(66, 0), Offset(0, 66)], true), shine);
  g.drawPath(Path()..addPolygon(const [Offset(58, 100), Offset(100, 58), Offset(100, 68), Offset(68, 100)], true), shine);
  g.restore();
  final crack = line(const Color(0xCC4FA9E0), 2.6);
  g.drawPath(Path()..moveTo(100, 30)..lineTo(80, 38)..lineTo(72, 28)..moveTo(80, 38)..lineTo(76, 54), crack);
  g.drawPath(Path()..moveTo(22, 100)..lineTo(30, 82)..lineTo(20, 72)..moveTo(30, 82)..lineTo(44, 78), crack);
  g.drawRRect(all.deflate(3), line(const Color(0xF2FFFFFF), 5));
  g.drawRRect(all.deflate(.8), line(const Color(0xFF6DBDEB), 2.4));
  g.restore();
}
