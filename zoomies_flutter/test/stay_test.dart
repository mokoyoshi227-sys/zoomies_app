import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zoomies/screens/shell.dart';
import 'package:zoomies/widgets/stay.dart';

void main() {
  late int taps, rows;
  Future<void> show(WidgetTester t, {Size size = const Size(400, 800)}) async {
    taps = rows = 0;
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TabScroll(
          tab: 'home',
          onRefresh: () async {},
          head: const SizedBox(height: 70, child: Text('head')),
          stay: [
            const Frost(child: SizedBox(height: 50, child: Text('pets'))),
            Frost(child: SizedBox(height: 350, child: Center(child: TextButton(onPressed: () => taps++, child: const Text('picture'))))),
          ],
          children: [
            for (var i = 0; i < 30; i++) SizedBox(height: 60, child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => rows++, child: Align(alignment: Alignment.topLeft, child: Text('row $i')))),
          ],
        ),
      ),
    ));
    await t.pumpAndSettle();
  }

  double blur(WidgetTester t, int i) => t.renderObjectList<RenderFrost>(find.byWidgetPredicate((w) => '${w.runtimeType}' == '_FrostBox')).elementAt(i).blur;

  testWidgets('the picture stays and the page slides over it, blurring it little by little', (t) async {
    await show(t);
    final pic = t.getRect(find.text('picture')), pets = t.getRect(find.text('pets'));
    expect(t.getTopLeft(find.text('row 0')).dy, 470);
    expect(blur(t, 1), 0);

    tabScroll['home']!.jumpTo(120);
    await t.pumpAndSettle();
    expect(t.getRect(find.text('picture')), pic);
    expect(t.getRect(find.text('pets')), pets);
    expect(t.getTopLeft(find.text('row 0')).dy, 350);
    final some = blur(t, 1);
    expect(some, greaterThan(1));
    await t.tap(find.text('picture')); // what is not covered still works
    expect(taps, 1);

    tabScroll['home']!.jumpTo(300);
    await t.pumpAndSettle();
    expect(t.getRect(find.text('picture')), pic);
    expect(blur(t, 1), greaterThan(some));
    expect(blur(t, 0), 0); // the pets are not covered yet
    await t.tapAt(pic.center); // now a row lies there
    expect((taps, rows), (1, 1));

    tabScroll['home']!.jumpTo(700);
    await t.pumpAndSettle();
    expect(find.text('picture').hitTestable(), findsNothing);
    tabScroll['home']!.jumpTo(0);
    await t.pumpAndSettle();
    expect(blur(t, 1), 0);
    expect(t.takeException(), isNull);
  });

  testWidgets('a finger on the picture scrolls the page', (t) async {
    await show(t);
    await t.drag(find.text('picture'), const Offset(0, -150));
    await t.pumpAndSettle();
    expect(tabScroll['home']!.offset, greaterThan(100));
  });

  testWidgets('on a low screen the whole picture can be seen before it is covered', (t) async {
    await show(t, size: const Size(700, 390)); // 320 for the page, 64 of it under the bottom bar; the block is 400
    tabScroll['home']!.jumpTo(208);
    await t.pumpAndSettle();
    final end = t.getTopLeft(find.text('row 0')).dy;
    expect(end, 70 + 400 - 208);
    expect(t.getTopLeft(find.text('pets')).dy, 70 - 208);
    expect(blur(t, 1), 0);
    tabScroll['home']!.jumpTo(308);
    await t.pumpAndSettle();
    expect(t.getTopLeft(find.text('pets')).dy, 70 - 208);
    expect(blur(t, 1), greaterThan(0));
  });

  testWidgets('the sheet has nothing around it until it covers something', (t) async {
    await show(t);
    BoxDecoration deco() => (t.renderObject(find.byType(DecoratedSliver)) as RenderDecoratedSliver).decoration as BoxDecoration;
    expect(deco().color!.a, 0);
    tabScroll['home']!.jumpTo(60);
    await t.pumpAndSettle();
    expect(deco().color!.a, 1);
  });
}
