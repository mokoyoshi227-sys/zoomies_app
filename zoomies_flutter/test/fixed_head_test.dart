import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zoomies/screens/shell.dart';

void main() {
  testWidgets('the top row stays while the page scrolls under it', (t) async {
    var taps = 0;
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TabScroll(
          tab: 'home',
          onRefresh: () async {},
          head: SizedBox(height: 70, child: TextButton(onPressed: () => taps++, child: const Text('head'))),
          children: [for (var i = 0; i < 30; i++) SizedBox(height: 60, child: Text('row $i'))],
        ),
      ),
    ));
    await t.pump();
    final head = t.getRect(find.text('head')), row = t.getTopLeft(find.text('row 3'));
    expect(t.getTopLeft(find.text('row 0')).dy, 70);
    double fade() => t.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity;
    expect(fade(), 0);

    await t.drag(find.text('row 5'), const Offset(0, -150));
    await t.pumpAndSettle();
    expect(t.getRect(find.text('head')), head);
    expect(t.getTopLeft(find.text('row 3')).dy, lessThan(row.dy - 100));
    expect(fade(), 1);
    await t.tap(find.text('head'));
    expect(taps, 1);

    await t.drag(find.text('row 6'), const Offset(0, 600));
    await t.pumpAndSettle();
    expect(t.getRect(find.text('head')), head);
    expect(fade(), 0);
  });
}
