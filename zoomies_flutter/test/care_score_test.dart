import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zoomies/care_score.dart';
import 'package:zoomies/models.dart';
import 'package:zoomies/screens/care_page.dart';
import 'package:zoomies/store.dart';
import 'package:zoomies/theme.dart';
import 'package:zoomies/util.dart';

const day = '2027-01-02';
String ago(int n) => addDays(day, -n);
var _id = 0;
HealthLog food(int n, [int g = 300]) => HealthLog(id: '${_id++}', type: 'food', date: ago(n), time: '08:00', amount: g);
HealthLog walk(int n, [int m = 40]) => HealthLog(id: '${_id++}', type: 'walk', date: ago(n), time: '09:00', minutes: m);
HealthLog shot(int n, {String due = '', String name = 'Галзуу'}) => HealthLog(id: '${_id++}', type: 'vaccine', date: ago(n), name: name, due: due);
HealthLog med(int n, [String name = 'Шимэгчийн эм']) => HealthLog(id: '${_id++}', type: 'med', date: ago(n), name: name);
Pet dog(List<HealthLog> l, {String birth = ''}) => Pet(id: 'd', k: 'dog', name: 'Хоггий', birth: birth, logs: l);
CarePart part(Pet p, String k, {String on = day, bool over = false}) => careOf(p, on, over: over).parts.firstWhere((x) => x.k == k);

void main() {
  test('nothing logged: no score, and nothing counts as bad', () {
    final s = careOf(dog([]), day);
    expect(s.score, isNull);
    expect(s.parts.map((p) => p.score), everyElement(isNull));
    expect(s.todos, hasLength(4));
  });

  test('everything done on time is 100', () {
    final s = careOf(dog([for (var i = 0; i < 20; i++) ...[food(i), walk(i)], shot(20, due: ago(-345)), med(30)]), day);
    expect(s.score, 100);
    expect(s.todos, isEmpty);
  });

  test('one good day is not a score yet; the third is', () {
    expect(part(dog([food(0)]), 'food').score, isNull);
    expect(part(dog([food(0), food(1)]), 'food').note, contains('1 хоног'));
    expect(part(dog([food(0), food(1), food(2)]), 'food').score, 100);
  });

  test('today without a log does not count against today, but does once it is over', () {
    final p = dog([for (var i = 1; i < 12; i++) walk(i)]);
    expect(part(p, 'walk').score, 100);
    expect(part(p, 'walk', over: true).score, 86); // 6 of 7
  });

  test('a skipped day counts; food and walks of more than a week ago do not', () {
    expect(part(dog([for (final i in [0, 1, 2, 4, 5, 6, 8]) food(i)]), 'food').score, 86);
    expect(part(dog([for (var i = 0; i < 7; i++) food(i), food(20)]), 'food').score, 100);
    expect(part(dog([food(40), food(41), food(42)]), 'food').score, isNull); // given up long ago: not known
  });

  test('a long walk does not make up for the other days', () => expect(part(dog([walk(0, 600), walk(2, 15), walk(3, 30)]), 'walk').score, 63)); // 1, 0, .5, 1

  test('a puppy and an old dog need less', () {
    expect([for (final b in ['2026-10-01', '2024-01-01', '2016-01-01', '', 'x']) walkGoal(dog([], birth: b), day)], [20, 30, 20, 30, 30]);
  });

  test('eating much less or more than the month before is said, and is for a vet', () {
    Pet p(int now) => dog([for (var i = 0; i < 7; i++) food(i, now), for (var i = 7; i < 30; i++) food(i, 300)]);
    expect((part(p(180), 'food').score, part(p(180), 'food').vet), (75, true));
    expect(part(p(180), 'food').note, contains('40% бага'));
    expect(part(p(450), 'food').note, contains('50% их'));
    expect((part(p(330), 'food').score, part(p(330), 'food').vet), (100, false));
  });

  test('vaccines: overdue, soon, later, without a date, and settled by a newer one', () {
    int? v(List<HealthLog> l) => part(dog(l), 'vaccine').score;
    expect(v([shot(370, due: ago(5))]), 50);
    expect(v([shot(470, due: ago(105))]), 20);
    expect(v([shot(470, due: ago(105)), shot(3, due: ago(-362))]), 100);
    expect((v([shot(300)]), v([shot(400)])), (100, 50));
    final soon = part(dog([shot(360, due: ago(-5))]), 'vaccine');
    expect((soon.score, soon.vet), (100, true));
    expect(soon.todo, contains('5 хоногийн дараа'));
  });

  test('parasites: only a medicine against them, good for three months', () {
    int? m(List<HealthLog> l) => part(dog(l), 'parasite').score;
    expect((m([med(90)]), m([med(91)]), m([med(200)])), (100, 60, 20));
    expect(m([med(3, 'Антибиотик')]), isNull);
    expect(m([med(3, 'Хачигны дусаалга')]), 100);
  });

  test('what is for a vet comes first, then the weakest, then what was never logged', () {
    final s = careOf(dog([for (var i = 0; i < 7; i++) walk(i, 3), shot(370, due: ago(5)), for (final i in [0, 1, 2, 4, 5, 6]) food(i)]), day);
    expect(s.todos.map((p) => p.k), ['vaccine', 'walk', 'food', 'parasite']);
  });

  test('only what fits the animal: no walks for a cat, only food for a fish', () {
    List<String> k(String kind, [List<HealthLog> l = const []]) => [for (final p in careOf(Pet(id: 'x', k: kind, name: 'x', logs: l), day).parts) p.k];
    expect(k('cat'), ['food', 'vaccine', 'parasite']);
    expect(k('fish'), ['food']);
    expect(k('rabbit', [shot(3)]), ['food', 'vaccine']);
  });

  test('history starts with the first score and does not look ahead', () {
    final p = dog([for (var i = 0; i < 10; i++) food(i), shot(2, due: ago(-300))]);
    final h = careHistory(p, day);
    expect((h.first.$1, h.last.$1, h.length), (ago(7), day, 8));
    expect(h.map((x) => x.$2), everyElement(100));
    expect(careHistory(dog([]), day), isEmpty);
  });

  for (final (w, scale, dark) in [(320.0, 1.3, false), (390.0, 1.0, true), (900.0, 1.0, false)]) {
    testWidgets('the box on Home and the page fit, $w wide, text ×$scale', (t) async {
      Z.dark = dark;
      addTearDown(() => Z.dark = false);
      t.view.physicalSize = Size(w, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final now = todayStr();
      HealthLog at(String type, int n, {int? g, int? m, String name = '', String due = ''}) => HealthLog(id: '$type$n', type: type, date: addDays(now, -n), amount: g, minutes: m, name: name, due: due);
      final p = Pet(id: 'd', k: 'dog', name: 'Хоггий', breed: 'Герман хоньч', birth: '2022-01-01', weight: '28', logs: [
        for (var i = 0; i < 40; i++) ...[at('food', i, g: i < 7 ? 12000 : 20000), if (i % 2 == 0) at('walk', i, m: 25)],
        at('vaccine', 400, name: 'Галзуу өвчний эсрэг маш урт нэртэй вакцин', due: addDays(now, -35)),
      ]);
      st.profiles = [p];
      st.cur = 'd';
      Widget app(Widget c) => MaterialApp(home: MediaQuery(data: MediaQueryData(size: Size(w, 800), textScaler: TextScaler.linear(scale)), child: c));
      await t.pumpWidget(app(Scaffold(body: SingleChildScrollView(child: CareSection(pet: p)))));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      final s = careOf(p, now).score!;
      expect(find.bySemanticsLabel(RegExp('Арчилгааны оноо $s')), findsOneWidget);
      await t.pumpWidget(app(CarePage(p)));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('Эмчид цаг авах'), findsNWidgets(2)); // eats less, vaccine overdue
      expect(find.text('Сүүлийн 30 хоног'), findsOneWidget);
      await t.drag(find.byType(SingleChildScrollView), const Offset(0, -3000));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  }
}
