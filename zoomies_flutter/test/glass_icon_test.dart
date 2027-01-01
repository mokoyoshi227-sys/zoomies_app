import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zoomies/models.dart';
import 'package:zoomies/screens/home.dart';
import 'package:zoomies/theme.dart';
import 'package:zoomies/widgets/glass_icon.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets('the four tiles keep their size with a glass icon in each, dark: $dark', (t) async {
      Z.dark = dark;
      addTearDown(() => Z.dark = false);
      t.view.physicalSize = const Size(390, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: HealthSection(pet: Pet(id: 'd', k: 'dog', name: 'Хоггий'))))));
      await t.pumpAndSettle();
      expect(find.byType(GlassIcon), findsNWidgets(4));
      for (final k in hkeys) {
        final tile = find.bySemanticsLabel(RegExp('^${ht[k]!.n} бүртгэх'));
        final box = t.getRect(tile), icon = t.getRect(find.descendant(of: tile, matching: find.byType(GlassIcon)));
        expect(box.size, const Size(83.5, 126));
        expect(icon.left > box.left && icon.top > box.top && icon.right < box.right, isTrue);
      }
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('a finger pushes the glass in and it comes back', (t) async {
    Widget one(bool down) => MaterialApp(home: Center(child: GlassIcon('plus', glassRed, down: down, on: Colors.white)));
    double scale() => t.widget<Transform>(find.descendant(of: find.byType(GlassIcon), matching: find.byType(Transform)).first).transform.entry(0, 0);
    await t.pumpWidget(one(false));
    await t.pumpAndSettle();
    expect(scale(), 1);
    await t.pumpWidget(one(true));
    await t.pumpAndSettle();
    expect(scale(), closeTo(.92, .001));
    await t.pumpWidget(one(false));
    await t.pumpAndSettle();
    expect(scale(), closeTo(1, .001));
  });
}
