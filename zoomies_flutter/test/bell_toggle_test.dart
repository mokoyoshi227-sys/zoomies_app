import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zoomies/widgets/bell_toggle.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('the bell rings when it is turned on, and a switched-off button does nothing', (t) async {
    t.view.physicalSize = const Size(280, 400); // a very narrow phone
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var on = false, can = true, taps = 0;
    late StateSetter set;
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(builder: (_, s) {
          set = s;
          return BellToggle(on: on, count: 12, label: on ? 'Мэдэгдэл асаалттай' : 'Мэдэгдэл асаах', onTap: can ? () => s(() { on = !on; taps++; }) : null);
        }),
      ),
    ));
    bool swings() => t.widgetList<Transform>(find.descendant(of: find.byType(BellToggle), matching: find.byType(Transform))).any((w) => w.transform.storage[1].abs() > .01);
    expect(find.text('9+'), findsOneWidget);
    expect(swings(), isFalse);

    await t.tap(find.byType(BellToggle));
    await t.pump();
    await t.pump(const Duration(milliseconds: 80));
    expect(swings(), isTrue);
    await t.pumpAndSettle();
    expect(swings(), isFalse);
    expect(find.text('Мэдэгдэл асаалттай'), findsOneWidget);

    await t.tap(find.byType(BellToggle)); // off: no ringing
    await t.pump();
    await t.pump(const Duration(milliseconds: 80));
    expect(swings(), isFalse);
    await t.pumpAndSettle();

    set(() => can = false);
    await t.pump();
    await t.tap(find.byType(BellToggle));
    await t.pumpAndSettle();
    expect(taps, 2);
  });
}
