import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zoomies/call.dart';
import 'package:zoomies/screens/call_allow.dart';
import 'package:zoomies/screens/call_screen.dart';
import 'package:zoomies/widgets/common.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  const id = '0b9f2c1e-1111-4222-8333-444455556666';

  testWidgets('«Авах» outside the app hides everything else until the call is found, and gives up by itself', (t) async {
    var taps = 0;
    await t.pumpWidget(MaterialApp(
      builder: (_, c) => CallCover(child: c!),
      home: Scaffold(body: Center(child: TextButton(onPressed: () => taps++, child: const Text('миний чат')))),
    ));
    expect(find.text('Холбогдож байна…'), findsNothing);
    calls.take(id);
    await t.pump();
    expect(find.text('Холбогдож байна…'), findsOneWidget);
    await t.tapAt(t.getCenter(find.text('миний чат')));
    await t.pump();
    expect(taps, 0, reason: 'the app under it cannot be used: the phone may be locked');
    await t.pump(const Duration(seconds: 20));
    expect(calls.finding, isTrue);
    await t.pump(const Duration(seconds: 8));
    expect(calls.finding, isFalse);
    expect(find.text('Холбогдож байна…'), findsNothing);
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('the red button gives up at once', (t) async {
    await t.pumpWidget(MaterialApp(builder: (_, c) => CallCover(child: c!), home: const Scaffold(body: Text('апп'))));
    calls.take(id);
    await t.pump();
    await t.tap(find.byType(Press));
    await t.pump();
    expect(calls.finding, isFalse);
    expect(find.text('Холбогдож байна…'), findsNothing);
    await t.pump(const Duration(seconds: 30));
  });

  for (final (w, scale) in [(280.0, 1.0), (360.0, 1.5), (412.0, 1.0)]) {
    testWidgets('the page of what to allow fits, $w wide, text ×$scale', (t) async {
      t.view.physicalSize = Size(w, 760);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      Future<void> show(List<String> needs) => t.pumpWidget(MaterialApp(
            home: MediaQuery(data: MediaQueryData(size: Size(w, 760), textScaler: TextScaler.linear(scale)), child: Scaffold(body: CallAllow(needs, key: ValueKey(needs.length)))),
          ));
      await show(['full', 'over', 'xiaomi']);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('Нээх'), findsNWidgets(3));
      await show([]);
      await t.pumpAndSettle();
      expect(find.text('Нээх'), findsNothing);
      expect(find.textContaining('Бүгд бэлэн'), findsOneWidget);
    });
  }
}
