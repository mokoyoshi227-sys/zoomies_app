import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zoomies/widgets/hold_button.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<void> show(WidgetTester t, Widget w) async {
    t.view.physicalSize = const Size(280, 400); // a very narrow phone
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: ListView(children: [w, const SizedBox(height: 900)]))));
  }

  testWidgets('a tap, a short hold and a scroll delete nothing; two seconds do, once', (t) async {
    var n = 0;
    await show(t, HoldButton('Энэ бүртгэлийг устгах', doneText: 'Устгалаа', note: 'Дахин сэргэхгүй.', onHold: () => n++));
    await t.tap(find.byType(Hold));
    await t.pumpAndSettle();
    var g = await t.startGesture(t.getCenter(find.byType(Hold)));
    await t.pump(const Duration(milliseconds: 200));
    await t.pump(const Duration(milliseconds: 1600));
    expect(find.text('Барьсаар байгаарай…'), findsOneWidget);
    await g.up();
    await t.pumpAndSettle();
    g = await t.startGesture(t.getCenter(find.byType(Hold)));
    await g.moveBy(const Offset(0, -60));
    await t.pump(const Duration(milliseconds: 2500));
    await g.up();
    await t.pumpAndSettle();
    expect(n, 0);
    await t.drag(find.byType(ListView), const Offset(0, 200));
    await t.pumpAndSettle();

    g = await t.startGesture(t.getCenter(find.byType(Hold)));
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(milliseconds: 2000));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Устгалаа'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 500));
    expect(n, 1);
    await g.up();
    await t.pump(const Duration(milliseconds: 800));
    await t.pumpAndSettle();
    expect(n, 1);
    expect(find.text('Энэ бүртгэлийг устгах'), findsOneWidget);
  });

  testWidgets('sliding off the button lets it go', (t) async {
    var n = 0;
    await show(t, HoldButton('Устгах', onHold: () => n++));
    final g = await t.startGesture(t.getCenter(find.byType(Hold)));
    await t.pump(const Duration(milliseconds: 500));
    await g.moveBy(const Offset(0, 120));
    await t.pump(const Duration(milliseconds: 2500));
    await g.up();
    await t.pumpAndSettle();
    expect(n, 0);
  });

  testWidgets('while the server is asked it waits, and does not ask twice', (t) async {
    var n = 0;
    final answer = Completer<void>();
    await show(t, HoldButton('Бүлгийг устгах', onHold: () { n++; return answer.future; }));
    for (var i = 0; i < 2; i++) {
      final g = await t.startGesture(t.getCenter(find.byType(Hold)));
      await t.pump(const Duration(milliseconds: 100));
      await t.pump(const Duration(milliseconds: 2100));
      await g.up();
      await t.pump(const Duration(milliseconds: 300));
    }
    expect(n, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    answer.complete();
    await t.pumpAndSettle();
    expect(find.text('Бүлгийг устгах'), findsOneWidget);
  });

  testWidgets('a round button and a menu line are held too', (t) async {
    var n = 0;
    await show(t, Align(child: HoldIcon(icon: 'close', label: 'Устгах', tip: '', onHold: () => n++)));
    var g = await t.startGesture(t.getCenter(find.byType(Hold)));
    await t.pump(const Duration(milliseconds: 500));
    await t.pump(const Duration(milliseconds: 2050));
    await g.up();
    await t.pumpAndSettle();
    expect(n, 1);

    String? got;
    await show(t, Builder(builder: (c) => TextButton(onPressed: () async => got = await showMenu<String>(context: c, position: RelativeRect.fill, items: const [HoldMenuItem('drop', 'trash', 'Бүгдээс устгах')]), child: const Text('menu'))));
    await t.tap(find.text('menu'));
    await t.pumpAndSettle();
    await t.tap(find.text('Бүгдээс устгах'));
    await t.pumpAndSettle();
    expect(got, isNull);
    g = await t.startGesture(t.getCenter(find.text('Бүгдээс устгах')));
    await t.pump(const Duration(milliseconds: 500));
    await t.pump(const Duration(milliseconds: 2050));
    await t.pump();
    await g.up();
    await t.pumpAndSettle();
    expect(got, 'drop');
  });
}
