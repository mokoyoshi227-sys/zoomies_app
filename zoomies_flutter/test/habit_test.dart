import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;
import 'package:zoomies/habit.dart';
import 'package:zoomies/models.dart';
import 'package:zoomies/screens/habit.dart';
import 'package:zoomies/screens/home.dart';
import 'package:zoomies/store.dart';
import 'package:zoomies/theme.dart';
import 'package:zoomies/util.dart';
import 'package:zoomies/widgets/common.dart';

const day = '2027-01-20';
var _id = 0;
HealthLog food(String date, String time, [int g = 300]) => HealthLog(id: '${_id++}', type: 'food', date: date, time: time, amount: g, name: 'Хуурай', note: 'сайн идсэн');
HealthLog walk(String date, String time, [int m = 40]) => HealthLog(id: '${_id++}', type: 'walk', date: date, time: time, minutes: m, km: 2.4);
Pet dog(List<HealthLog> l, {String k = 'dog'}) => Pet(id: 'd', k: k, name: 'Хоггий', logs: l);
String ago(int n, [String from = day]) => addDays(from, -n);
Pet onDays(List<int> back, [String from = day]) => dog([for (final n in back) food(ago(n, from), '08:00')]);
List<String> offered(Pet p, String now) => [for (final a in againOf(p, day, now)) '${a.type} ${a.from.amount ?? a.from.minutes} ${a.time}'];

void main() {
  group('the same as last time', () {
    final y = ago(1);
    List<HealthLog> yesterday() => [food(y, '08:00', 300), food(y, '19:00', 290), walk(y, '18:30')];

    test('the meal of this time of day is offered, not the evening one in the morning', () {
      expect(offered(dog(yesterday()), '08:10'), ['food 300 08:00']);
      expect(offered(dog(yesterday()), '16:30'), ['food 290 16:30', 'walk 40 16:30']); // not in the future
      expect(offered(dog(yesterday()), '19:20'), ['food 290 19:00', 'walk 40 18:30']);
    });

    test('what today already has is not offered again, whatever its exact time', () {
      expect(offered(dog([...yesterday(), food(day, '09:10', 250)]), '09:20'), isEmpty);
      expect(offered(dog([...yesterday(), food(day, '09:10', 250)]), '19:00'), ['food 290 19:00', 'walk 40 18:30']);
      expect(offered(dog([...yesterday(), food(day, '18:40'), walk(day, '18:00')]), '19:00'), isEmpty); // a forgotten breakfast is not pushed at dinner
      expect(offered(dog([...yesterday(), food(day, '11:00')]), '12:30'), isEmpty);
      expect(offered(dog([...yesterday(), food(day, '08:00'), food(day, '12:00'), food(day, '18:40'), walk(day, '18:00')]), '19:00'), isEmpty);
    });

    test('from the last day it was done, up to two weeks ago', () {
      final a = againOf(dog([food(ago(3), '08:00'), food(ago(9), '08:00', 999)]), day, '09:00').single;
      expect((a.from.amount, a.yesterday), (300, false));
      expect(againOf(dog([food(ago(15), '08:00')]), day, '09:00'), isEmpty);
      expect(againOf(dog([]), day, '09:00'), isEmpty);
    });

    test('the copy is a log of its own, without the note', () {
      final p = dog([walk(y, '09:00', 45)]), l = againOf(p, day, '09:30').single.toLog(day);
      expect((l.type, l.date, l.time, l.minutes, l.km, l.note, l.dirty, l.synced), ('walk', day, '09:00', 45, 2.4, '', true, false));
      expect(l.id, isNot(p.logs.single.id));
    });

    test('logs without a time or an amount do no harm', () {
      expect(offered(dog([food(y, ''), food(y, '08:00', 0)]), '09:00'), ['food 300 09:00']);
    });
  });

  group('days in a row', () {
    test('none, one, and today still open', () {
      expect(streakOf(dog([]), day).days, 0);
      expect(streakOf(onDays([0]), day).days, 1);
      final s = streakOf(onDays([1, 2, 3]), day);
      expect((s.days, s.today, s.week.last.$2), (3, false, DayMark.open));
    });

    test('two days a month may be left out, the third breaks it', () {
      final s = streakOf(onDays([0, 1, 3, 4, 6]), day);
      expect((s.days, s.skips), (5, 0));
      expect([for (final (_, m) in s.week) m], [DayMark.done, DayMark.skipped, DayMark.done, DayMark.done, DayMark.skipped, DayMark.done, DayMark.done]);
      expect(streakOf(onDays([0, 1, 3, 5, 7, 8]), day).days, 2); // 2, 4 and 6 are out
    });

    test('three days without anything break it, also over the end of a month', () {
      expect(streakOf(onDays([0, 3, 4]), day).days, 3);
      final s = streakOf(onDays([0, 4, 5]), day);
      expect((s.days, s.best, s.skips), (1, 2, 2));
      expect(s.week.map((w) => w.$2).where((m) => m == DayMark.skipped), isEmpty);
      expect(streakOf(onDays([0, 4], '2027-02-02'), '2027-02-02').days, 1);
    });

    test('a new month gives new days to leave out', () {
      // January 27 and 29 out, February 2 and 4 out
      final on = [for (final d in ['2027-01-26', '2027-01-28', '2027-01-30', '2027-01-31', '2027-02-01', '2027-02-03', '2027-02-05']) food(d, '08:00')];
      final s = streakOf(dog(on), '2027-02-05');
      expect((s.days, s.skips), (7, 0));
    });

    test('given up long ago is no streak, but the longest stays', () {
      final s = streakOf(onDays([for (var i = 40; i < 50; i++) i]), day);
      expect((s.days, s.best, s.next), (0, 10, 14));
    });

    test('a badge is won once', () {
      final a = streakOf(onDays([1, 2]), day), b = streakOf(onDays([0, 1, 2]), day);
      expect(stepWon(a, b), 3);
      expect(stepWon(b, b), isNull);
      expect(stepWon(streakOf(onDays([for (var i = 30; i < 40; i++) i, 1, 2]), day), streakOf(onDays([for (var i = 30; i < 40; i++) i, 0, 1, 2]), day)), isNull); // won it long ago
    });
  });

  test('the time offered is when it was last done in the morning or the evening', () {
    final p = dog([food(ago(1), '07:43'), food(ago(1), '20:02'), walk(ago(1), '23:30'), walk(ago(2), '02:00'), food(day, '13:55')]);
    expect([for (final s in slotsFor(p)) remindTime(p, s)], ['07:45', '20:00', '07:30', '18:30']);
    expect(slotsFor(dog([], k: 'cat')), ['food1', 'food2']);
    expect(remindTime(dog([food(day, '22:54')]), 'food2'), '22:55');
  });

  test('a reminder opens its pet', () {
    expect(petLink('https://x.mn/app/#pet=0B7E3E0E-1111-4222-8333-444455556666'), '0b7e3e0e-1111-4222-8333-444455556666');
    expect(petLink('https://x.mn/app/#chat=0b7e3e0e-1111-4222-8333-444455556666'), isNull);
  });

  testWidgets('a switched-on time is saved, turning the wheels saves only the last one, and a failure is taken back', (t) async {
    SharedPreferences.setMockInitialValues({});
    final said = <String>[];
    var ok = true;
    await t.runAsync(() => Supabase.initialize(
          url: 'http://localhost', publishableKey: 'k', authOptions: const FlutterAuthClientOptions(localStorage: EmptyLocalStorage(), autoRefreshToken: false, detectSessionInUri: false),
          httpClient: MockClient((r) async {
            said.add('${r.method} ${r.method == 'POST' ? jsonDecode(r.body)['at'] : r.url.query}');
            return http.Response('', ok ? 201 : 500, request: r);
          }),
        ));
    st.prefs = await SharedPreferences.getInstance();
    addTearDown(() => st.reminders = {});
    final p = dog([]);
    await t.pumpWidget(MaterialApp(navigatorKey: navKey, home: const Scaffold()));
    openReminders(p);
    await t.pumpAndSettle();
    Future<void> settle() async {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await t.pumpAndSettle();
    }

    await t.tap(find.byType(ZSwitch).first);
    await settle();
    expect(said, ['POST 08:00']);
    expect(st.reminders['d'], {'food1': '08:00'});
    await t.tap(find.text('08:00'));
    await t.pumpAndSettle();
    await t.drag(find.text('09').first, const Offset(0, -72));
    await t.pumpAndSettle();
    expect(said, hasLength(1)); // still turning
    closeSheet(); // without «Болсон»
    await t.pumpAndSettle();
    await settle();
    expect(said, ['POST 08:00', 'POST 10:00']);
    expect(st.reminders['d'], {'food1': '10:00'});
    ok = false;
    openReminders(p);
    await t.pumpAndSettle();
    await t.tap(find.byType(ZSwitch).first);
    await settle();
    expect(said.last, startsWith('DELETE pet_id=eq.d&slot=eq.food1'));
    expect(st.reminders['d'], {'food1': '10:00'});
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
  });

  testWidgets('one tap logs it, a double tap does not log the next meal', (t) async {
    SharedPreferences.setMockInitialValues({});
    st.prefs = await SharedPreferences.getInstance();
    final today = todayStr(), y = addDays(today, -1);
    final p = dog([food(y, nowHM(), 310), food(y, nowHM(), 290)]);
    await t.pumpWidget(MaterialApp(navigatorKey: navKey, home: Scaffold(body: SingleChildScrollView(child: ListenableBuilder(listenable: st, builder: (_, _) => HealthSection(pet: p))))));
    await t.pumpAndSettle();
    expect(find.text('Өчигдрийнх шиг нэг товчоор'), findsOneWidget);
    final btn = find.bySemanticsLabel(RegExp('цагт бүртгэх'));
    await t.tap(btn);
    await t.pump(const Duration(milliseconds: 50));
    await t.tap(btn, warnIfMissed: false);
    await t.pump(const Duration(milliseconds: 50));
    expect(p.logs.where((l) => l.date == today), hasLength(1));
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
  });

  for (final (w, scale, dark) in [(320.0, 1.0, false), (320.0, 1.3, false), (390.0, 1.0, true), (900.0, 1.0, false)]) {
    testWidgets('the row, the pill and both sheets fit, $w wide, text ×$scale', (t) async {
      t.view.physicalSize = Size(w, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      Z.dark = dark;
      addTearDown(() => Z.dark = false);
      final today = todayStr(), y = addDays(today, -1);
      final p = dog([for (var i = 0; i < 130; i++) food(addDays(today, -i), '23:59', 12500), food(y, '00:00', 12500), walk(y, '00:00', 1200)]);
      await t.pumpWidget(MaterialApp(
        navigatorKey: navKey,
        builder: (_, c) => MediaQuery(data: MediaQueryData(size: Size(w, 800), textScaler: TextScaler.linear(scale)), child: c!),
        home: Scaffold(body: SingleChildScrollView(child: HealthSection(pet: p))),
      ));
      await t.pumpAndSettle();
      expect(find.text('130'), findsOneWidget);
      await t.tap(find.text('130'));
      await t.pumpAndSettle();
      expect(find.text('130 өдөр дараалан'), findsOneWidget);
      expect(find.text('365 өдөр'), findsOneWidget);
      closeSheet();
      await t.pumpAndSettle();
      openReminders(p);
      await t.pumpAndSettle();
      expect(find.byType(ZSwitch), findsNWidgets(4));
      await t.tap(find.text('07:30'));
      await t.pumpAndSettle();
      expect(find.text('Болсон'), findsOneWidget);
      closeSheet();
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  }
}
