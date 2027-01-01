import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zoomies/models.dart';
import 'package:zoomies/screens/status.dart';

ChatStatus one(String id, String text, {String who = '', String pet = 'Коко', Map? look}) => ChatStatus({
      'id': id, 'mine': who.isEmpty, 'who': who, 'kind': 'text', 'body': text, 'seen': true, 'pet': 'p$who', 'pet_name': pet, 'pet_kind': 'cat', 'look': look,
      'created_at': DateTime.now().subtract(const Duration(hours: 3)).toIso8601String(),
    });

void main() {
  Future<void> show(WidgetTester t, {Size size = const Size(390, 800), bool still = false}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final people = [
      [one('a', 'Нэг'), one('b', 'Хоёр')],
      [one('c', 'Гурав', who: 'u2', pet: 'Хоггий', look: {'g': 1, 't': [{'s': 'Гурав', 'x': .5, 'y': .5}]})],
    ];
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => TextButton(onPressed: () => Navigator.push(c, MaterialPageRoute<void>(builder: (_) => MediaQuery(data: MediaQuery.of(c).copyWith(disableAnimations: still), child: StatusViewer(people, 0)))), child: const Text('open')),
      ),
    ));
    await t.tap(find.text('open'));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 9; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('a tap on the right goes on, on the left goes back; after the last it closes', (t) async {
    await show(t);
    expect(find.text('Миний төлөв'), findsOneWidget);
    expect(find.text('3 цаг'), findsOneWidget);
    await t.tapAt(const Offset(300, 400));
    await settle(t);
    expect(find.text('Хоёр'), findsOneWidget);
    expect(find.text('Нэг'), findsNothing);
    await t.tapAt(const Offset(40, 400));
    await settle(t);
    expect(find.text('Нэг'), findsOneWidget);
    await t.tapAt(const Offset(300, 400));
    await settle(t);
    await t.tapAt(const Offset(300, 400));
    await settle(t);
    expect(find.text('Хоггий'), findsOneWidget);
    await t.tapAt(const Offset(300, 400));
    await t.pumpAndSettle();
    expect(find.byType(StatusViewer), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('it goes on by itself, and not while it is stopped', (t) async {
    await show(t);
    await t.tap(find.bySemanticsLabel('Түр зогсоох'));
    for (var i = 0; i < 80; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Нэг'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Үргэлжлүүлэх'));
    for (var i = 0; i < 60; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Хоёр'), findsOneWidget);
    final g = await t.startGesture(const Offset(200, 400));
    for (var i = 0; i < 80; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Хоёр'), findsOneWidget);
    await g.up();
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
    expect(t.takeException(), isNull);
  });

  testWidgets('arrows, space and Esc work on a computer', (t) async {
    await show(t, size: const Size(1280, 720), still: true);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await settle(t);
    expect(find.text('Хоёр'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.space);
    await t.pump();
    expect(find.bySemanticsLabel('Үргэлжлүүлэх'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.byType(StatusViewer), findsNothing);
  });

  for (final size in const [Size(320, 568), Size(360, 640), Size(390, 844), Size(844, 390), Size(1280, 720)]) {
    testWidgets('the card keeps 9:16 and everything fits on $size', (t) async {
      await show(t, size: size);
      expect(t.takeException(), isNull);
      final b = t.getRect(find.descendant(of: find.byType(StatusViewer), matching: find.byType(ClipRRect)).first);
      expect(b.width / b.height, closeTo(9 / 16, .005));
      expect(b.left >= 0 && b.top >= 0 && b.right <= size.width && b.bottom <= size.height - 60, isTrue, reason: '$b');
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 1));
    });
  }
}
