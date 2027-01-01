import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zoomies/util.dart';
import 'package:zoomies/week.dart';
import 'package:zoomies/widgets/common.dart';
import 'package:zoomies/widgets/schedule.dart';

final work = [for (var i = 0; i < 5; i++) ['09:00', '18:00'], ['10:00', '15:00'], null];

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  test('which hours hold on a day', () {
    expect(weekOf({'week': null}), isNull);
    expect(weekOf({'week': [1, 2]}), isNull);
    expect(hoursOn({'week': work}, 6), ('10:00', '15:00'));
    expect(hoursOn({'week': work}, 7), isNull);
    expect(hoursOn({'week': null, 'open_time': '09:00:00', 'close_time': '20:00:00'}, 7), ('09:00', '20:00')); // not set: every day, as before
    expect(hoursOn({}, 1), isNull);
    expect(weekJson(weekOf({'week': work})!), work);
    expect(hoursText(('00:00', '24:00')), '24 цаг');
    expect(hoursText(null), 'Амарна');
  });

  test('open now, and when it opens next', () {
    final c = {'week': work};
    // 2027-01-01 is a Friday
    expect(openAt(c, DateTime(2027, 1, 1, 8, 59)), (false, '09:00-д нээгдэнэ'));
    expect(openAt(c, DateTime(2027, 1, 1, 9)), (true, '18:00 хүртэл'));
    expect(openAt(c, DateTime(2027, 1, 1, 18)), (false, 'Маргааш 10:00-д нээгдэнэ'));
    expect(openAt(c, DateTime(2027, 1, 2, 16)), (false, 'Даваа 09:00-д нээгдэнэ')); // over the day off
    expect(openAt(c, DateTime(2027, 1, 3, 12)), (false, 'Маргааш 09:00-д нээгдэнэ'));
    expect(openAt({'week': List.filled(7, ['00:00', '24:00'])}, DateTime(2027, 1, 1, 23, 59)), (true, '24 цаг'));
    expect(openAt({'week': List.filled(7, null)}, DateTime(2027, 1, 1)), (false, 'Түр амарч байна'));
    expect(openAt({}, DateTime(2027, 1, 1)), isNull);
  });

  test('minutes', () {
    expect(plusMin('10:30', 45), '11:15');
    expect(plusMin('23:30', 30), '24:00');
    expect(minText(30), '30 мин');
    expect(minText(60), '1 цаг');
    expect(minText(90), '1 цаг 30 мин');
  });

  testWidgets('switching days off and on, one time for all', (t) async {
    t.view.physicalSize = const Size(320, 900); // the narrowest phone
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Week w = weekOf({'week': work})!;
    await t.pumpWidget(MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: StatefulBuilder(builder: (_, set) => WeekEditor(week: w, onChanged: (v) => set(() => w = v))))),
    ));
    expect(find.text('Амарна'), findsOneWidget);
    await t.tap(find.byType(ZSwitch).at(0));
    await t.pumpAndSettle();
    expect(w[0], isNull);
    await t.tap(find.byType(ZSwitch).at(5));
    await t.pumpAndSettle();
    await t.tap(find.byType(ZSwitch).at(5)); // back on with its own hours
    await t.pumpAndSettle();
    expect(w[5], ('10:00', '15:00'));
    await t.tap(find.text('Бямба'));
    await t.pumpAndSettle();
    expect(find.text('Нээх цаг'), findsOneWidget);
    await t.tap(find.text('Бүх ажлын өдөрт хэрэглэх'));
    await t.pumpAndSettle();
    expect(w, [null, for (var i = 0; i < 5; i++) ('10:00', '15:00'), null]); // days off stay off
    expect(t.takeException(), isNull);
  });

  testWidgets('a day off cannot be picked', (t) async {
    final days = [for (var i = 0; i < 7; i++) addDays('2027-03-01', i)]; // Monday first
    var day = days.first;
    await t.pumpWidget(MaterialApp(
      navigatorKey: navKey,
      home: Scaffold(body: StatefulBuilder(builder: (_, set) => DayStrip(days: days, day: day, closed: (d) => d.weekday == 2, onPick: (d) => set(() => day = d)))),
    ));
    await t.tap(find.text('2'));
    await t.pump(const Duration(milliseconds: 300));
    expect(day, days.first);
    await t.tap(find.text('3'));
    await t.pump(const Duration(milliseconds: 300));
    expect(day, days[2]);
    expect(find.text('амарна'), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
  });
}
