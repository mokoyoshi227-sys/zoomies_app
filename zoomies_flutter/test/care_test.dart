import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zoomies/care.dart';

void main() {
  var t = DateTime(2026, 12, 31, 10);
  late SharedPreferences prefs;
  Care open() => Care(prefs, 'u1', clock: () => t);
  setUp(() async {
    t = DateTime(2026, 12, 31, 10);
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  test('time makes it hungry, dirty and bored, but never below the floor', () {
    final a = open();
    a
      ..food = 100
      ..clean = 100
      ..joy = 100
      ..save();
    t = t.add(const Duration(hours: 5));
    final b = open();
    expect(b.food, closeTo(80, .01));
    expect(b.clean, closeTo(86.5, .01));
    expect(b.joy, closeTo(77.5, .01));
    t = t.add(const Duration(days: 30));
    final c = open();
    expect([c.food, c.clean, c.joy], everyElement(Care.low));
    expect(c.sad, isTrue);
    t = t.subtract(const Duration(days: 60)); // the phone's clock was set back
    expect(open().food, Care.low);
  });

  test('levels of the matching game: stars are kept, and only new ones earn more', () {
    final a = open();
    expect(a.passed(1, 2, 1500), 20);
    expect(a.passed(1, 1, 900), 4); // no better: the two stars stay
    expect(a.passed(1, 3, 2500), 9);
    expect(a.passed(2, 1, 1000), 15);
    expect(a.failed(), 2);
    a.setBuzz(false);
    final b = open();
    expect((b.stars.join(), b.bestMatch, b.buzz), ('31', 2500, false));
  });

  test('the gift comes once a day', () {
    final a = open();
    expect((a.gift, a.coins), (15, 45));
    final b = open();
    expect((b.gift, b.coins), (0, 45));
    t = t.add(const Duration(days: 1));
    expect(open().coins, 60);
  });

  test('food costs coins and is refused when full or too dear', () {
    final a = open()
      ..coins = 5
      ..food = 50;
    expect(a.feed(careFoods[3]), isFalse); // meat: 6
    expect(a.feed(careFoods[2]), isTrue); // fish: 4
    expect((a.coins, a.food), (1, 82.0));
    a.food = 100;
    expect(a.feed(careFoods[0]), isFalse);
    expect(a.coins, 1);
  });

  test('clothes are bought once, put on and taken off, one in each place, and kept', () {
    final a = open()..coins = 100;
    final beanie = careWears.firstWhere((w) => w.id == 'beanie'), bow = careWears.firstWhere((w) => w.id == 'bow');
    a.dress(beanie); // not mine yet
    expect(a.wear, isEmpty);
    expect(a.buy(beanie), isTrue);
    expect(a.buy(beanie), isFalse);
    expect(a.coins, 75);
    a.dress(bow);
    expect(a.wear, {'hat': 'bow'});
    expect(open().wear, {'hat': 'bow'});
    a.dress(bow);
    expect(a.wear, isEmpty);
    expect(open().owned, contains('beanie'));
  });

  test('levels, the best score, and another account has its own puppy', () {
    final a = open();
    final before = a.coins;
    expect(a.played(60), 20);
    expect(a.level, 1);
    a.played(80);
    expect((a.level, a.takeRise(), a.takeRise()), (2, 2, 0));
    expect(a.coins, before + 20 + 26 + 20);
    expect(a.best, 80);
    a.rename('  ');
    a.rename(' Банхар ');
    expect(open().name, 'Банхар');
    expect(Care(prefs, 'u2', clock: () => t).name, 'Зууми');
  });

  test('a broken copy does not stop the game', () async {
    await prefs.setString(Care.keyFor('u1'), '{"food":"x","coins":-4');
    expect(open().food, 60);
  });

  test('every id is unique and every place is known', () {
    expect({for (final w in careWears) w.id}.length, careWears.length);
    expect(careWears.map((w) => w.slot).toSet(), careSlots.map((s) => s.$1).toSet());
  });
}
