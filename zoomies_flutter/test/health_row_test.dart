import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zoomies/models.dart';
import 'package:zoomies/screens/home.dart';
import 'package:zoomies/util.dart';

void main() {
  for (final (w, scale) in [(320.0, 1.0), (390.0, 1.0), (320.0, 1.3), (640.0, 1.0)]) {
    testWidgets('the four of today stand in one row and fit, $w wide, text ×$scale', (t) async {
      t.view.physicalSize = Size(w, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final day = todayStr();
      final pet = Pet(id: 'd', k: 'dog', name: 'Хоггий', logs: [
        HealthLog(id: 'f', type: 'food', date: day, time: '08:00', amount: 12500),
        HealthLog(id: 'w', type: 'walk', date: day, time: '09:00', minutes: 1240),
      ]);
      await t.pumpWidget(MaterialApp(
        home: MediaQuery(data: MediaQueryData(size: Size(w, 900), textScaler: TextScaler.linear(scale)), child: Scaffold(body: SingleChildScrollView(child: HealthSection(pet: pet)))),
      ));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      final boxes = [for (final k in hkeys) t.getRect(find.bySemanticsLabel(RegExp('^${ht[k]!.n} бүртгэх')))];
      expect(boxes.map((b) => b.top).toSet(), hasLength(1));
      expect(boxes.map((b) => b.width.round()).toSet(), hasLength(1));
      expect(boxes.first.left, 16);
      expect(boxes.last.right, closeTo(w - 16, .1));
      for (final (i, k) in hkeys.indexed) {
        final n = t.getRect(find.text(ht[k]!.n).first);
        expect(n.left >= boxes[i].left && n.right <= boxes[i].right, isTrue, reason: '$k $n ${boxes[i]}');
      }
    });
  }

  for (final w in [320.0, 390.0, 560.0, 640.0]) {
    testWidgets('the tiles of a month end right under their text, $w wide', (t) async {
      t.view.physicalSize = Size(w, 1600);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      hp.open = true;
      hp.mode = 'month';
      hp.anchor = todayStr();
      addTearDown(() => hp.open = false);
      final pet = Pet(id: 'd', k: 'dog', name: 'Хоггий', logs: [HealthLog(id: 'f', type: 'food', date: todayStr(), time: '08:00', amount: 150)]);
      await t.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: HealthSection(pet: pet)))));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      Rect tile(String k) => t.getRect(find.ancestor(of: find.text(ht[k]!.n.toUpperCase()), matching: find.byType(Container)).first);
      final a = tile('food'), b = tile('walk'), c = tile('med');
      expect(a.height, b.height);
      expect(c.top - a.bottom, 8);
      expect(a.right + 8, b.left);
      expect(c.bottom - t.getRect(find.text('Бүртгэл алга').first).bottom, closeTo(10, .5));
    });
  }
}
