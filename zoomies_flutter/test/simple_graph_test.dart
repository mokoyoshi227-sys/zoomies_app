import 'dart:ui' show PointerDeviceKind;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zoomies/widgets/simple_graph.dart';

void main() {
  test('the curve passes through every point and never beyond its two neighbours', () {
    final ys = <double>[100, 20, 20, 90, 100, 100, 0, 55, 54];
    final pts = [for (final (i, y) in ys.indexed) Offset(i * 10.0, y)];
    final m = smooth(pts).computeMetrics().single;
    for (var d = 0.0; d <= m.length; d += .5) {
      final p = m.getTangentForOffset(d)!.position, i = (p.dx / 10).floor().clamp(0, ys.length - 2);
      final lo = ys[i] < ys[i + 1] ? ys[i] : ys[i + 1], hi = ys[i] < ys[i + 1] ? ys[i + 1] : ys[i];
      expect(p.dy, inInclusiveRange(lo - .2, hi + .2), reason: '$p');
    }
    expect(smooth([]).computeMetrics(), isEmpty);
  });

  GraphPainter painter(WidgetTester t) => t.widget<CustomPaint>(find.descendant(of: find.byType(SimpleGraph), matching: find.byType(CustomPaint))).painter! as GraphPainter;

  Future<void> show(WidgetTester t, List<double> v, {double w = 358, bool still = false}) => t.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: still),
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: w, child: SimpleGraph(values: v, count: 31, top: 200, ticks: const [1, 5, 10, 31], color: Colors.purple, tip: (i) => ('12-р сарын ${i + 1}', '${v[i]} гр'))),
          ),
        ),
      ));
  double x(int day, double w) => 36 + (w - 46) / 31 * (day - .5);

  testWidgets('a tap shows a day, the same tap hides it, a drag moves on; days to come show nothing', (t) async {
    await show(t, [0, 0, 0, 0, 150, 200, 0, 40, 0, 0]);
    await t.pumpAndSettle();
    await t.tapAt(Offset(x(5, 358), 80));
    await t.pump();
    expect(painter(t).on, 4);
    await t.tapAt(Offset(x(5, 358), 80));
    await t.pump();
    expect(painter(t).on, isNull);
    await t.tapAt(Offset(x(20, 358), 80));
    await t.pump();
    expect(painter(t).on, isNull);
    await t.dragFrom(Offset(x(1, 358), 80), Offset(x(8, 358) - x(1, 358), 0));
    await t.pump();
    expect(painter(t).on, 7);
  });

  testWidgets('the mouse shows the day under it, and nothing once it is gone', (t) async {
    await show(t, List.filled(31, 200));
    final m = await t.createGesture(kind: PointerDeviceKind.mouse);
    await m.addPointer(location: const Offset(700, 500));
    await m.moveTo(Offset(x(31, 358), 60));
    await t.pumpAndSettle();
    expect(painter(t).on, 30);
    await m.moveTo(const Offset(700, 500));
    await t.pump();
    expect(painter(t).on, isNull);
  });

  testWidgets('no days, one day and a narrow screen are drawn without trouble; less motion draws at once', (t) async {
    for (final v in [<double>[], [0.0], [200.0], List<double>.filled(31, 0)]) {
      await show(t, v, w: 250);
      await t.pumpAndSettle();
      await t.tapAt(Offset(x(1, 250), 60));
      await t.pump();
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    }
    await show(t, [1, 2, 3], still: true);
    expect(painter(t).draw.value, 1);
  });
}
