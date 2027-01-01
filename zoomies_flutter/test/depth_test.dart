import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zoomies/widgets/depth.dart';

void main() {
  late StreamController<(double, double, double)> phone;

  /// held [pitch] degrees up from flat, with the right side [roll] degrees down
  Future<void> hold(WidgetTester t, double pitch, double roll, {int times = 1}) async {
    final p = pitch * pi / 180, r = roll * pi / 180;
    for (var i = 0; i < times; i++) {
      phone.add((-sin(r) * 9.81, cos(r) * sin(p) * 9.81, cos(r) * cos(p) * 9.81));
      await t.pump(const Duration(milliseconds: 16));
    }
  }

  Future<void> show(WidgetTester t, {bool still = false}) async {
    t.view.physicalSize = const Size(360, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    phone = StreamController();
    await t.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: const Size(360, 720), disableAnimations: still),
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 300, height: 300,
            child: Depth(source: () => phone.stream, builder: (_, look) => Stack(fit: StackFit.expand, children: [look.behind(const ColoredBox(key: Key('photo'), color: Colors.red)), look.front(const SizedBox(key: Key('name')))])),
          ),
        ),
      ),
    ));
  }

  Rect photo(WidgetTester t) => t.getRect(find.byKey(const Key('photo')));

  testWidgets('tilting slides the picture one way and the name the other; the edge of the picture never shows', (t) async {
    await show(t);
    expect(photo(t), const Rect.fromLTWH(0, 0, 300, 300));
    await hold(t, 45, 0);
    await hold(t, 45, 12, times: 90);
    expect(photo(t).center.dx, lessThan(144));
    expect(photo(t).center.dy, closeTo(150, 1));
    expect(t.getRect(find.byKey(const Key('name'))).center.dx, greaterThan(150));
    await hold(t, 45, -60, times: 90);
    expect(photo(t).center.dx, greaterThan(156));
    for (final (p, r) in [(89.0, 80.0), (0.0, -80.0), (91.0, 0.0), (120.0, 30.0)]) {
      await hold(t, p, r, times: 40);
      final b = photo(t);
      expect(b.left <= 0 && b.top <= 0 && b.right >= 300 && b.bottom >= 300, isTrue, reason: '$p $r $b');
    }
    await t.pumpAndSettle();
  });

  testWidgets('the mouse does the same on a computer, and leaving puts it back', (t) async {
    await show(t);
    final m = await t.createGesture(kind: PointerDeviceKind.mouse);
    await m.addPointer(location: const Offset(340, 700));
    await m.moveTo(const Offset(290, 150));
    await t.pumpAndSettle();
    expect(photo(t).center.dx, greaterThan(160));
    await m.moveTo(const Offset(340, 700));
    await t.pumpAndSettle();
    expect(photo(t).center.dx, closeTo(150, .5));
  });

  testWidgets('nothing moves for someone who asked for less motion', (t) async {
    await show(t, still: true);
    expect(phone.hasListener, isFalse);
    expect(photo(t), const Rect.fromLTWH(0, 0, 300, 300));
  });

  testWidgets('the sensor is let go with the card, and while the app is in the background', (t) async {
    await show(t);
    expect(phone.hasListener, isTrue);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await t.pump();
    expect(phone.hasListener, isFalse);
    phone = StreamController();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
    expect(phone.hasListener, isTrue);
    await t.pumpWidget(const SizedBox());
    expect(phone.hasListener, isFalse);
  });
}
