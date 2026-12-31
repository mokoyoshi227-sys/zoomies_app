import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'util.dart';

/// something to eat: what it costs in coins, and how much hunger and joy it gives
class CareFood {
  const CareFood(this.id, this.name, this.cost, this.food, [this.joy = 0]);
  final String id, name;
  final int cost, food, joy;
}

const careFoods = [
  CareFood('kibble', 'Хуурай хоол', 0, 18),
  CareFood('carrot', 'Лууван', 2, 22, 3),
  CareFood('fish', 'Загас', 4, 32, 5),
  CareFood('meat', 'Мах', 6, 45, 7),
  CareFood('cake', 'Бялуу', 10, 30, 22),
];

/// something to wear; one thing at a time in each [slot]
class CareWear {
  const CareWear(this.id, this.slot, this.name, this.cost);
  final String id, slot, name;
  final int cost;
}

const careSlots = [('hat', 'Малгай'), ('eyes', 'Шил'), ('neck', 'Хүзүү'), ('body', 'Хувцас')];
const careWears = [
  CareWear('bow', 'hat', 'Туузан зангиа', 0),
  CareWear('beanie', 'hat', 'Ноосон малгай', 25),
  CareWear('wreath', 'hat', 'Цэцгэн титэм', 40),
  CareWear('mongol', 'hat', 'Монгол малгай', 60),
  CareWear('crown', 'hat', 'Алтан титэм', 120),
  CareWear('round', 'eyes', 'Дугуй шил', 20),
  CareWear('sun', 'eyes', 'Нарны шил', 35),
  CareWear('hearts', 'eyes', 'Зүрхэн шил', 50),
  CareWear('bandana', 'neck', 'Алчуур', 0),
  CareWear('collar', 'neck', 'QR хүзүүвч', 20),
  CareWear('bowtie', 'neck', 'Эрвээхэй зангиа', 30),
  CareWear('scarf', 'neck', 'Ороолт', 35),
  CareWear('tee', 'body', 'Судалтай цамц', 25),
  CareWear('dress', 'body', 'Даашинз', 45),
  CareWear('rain', 'body', 'Борооны цув', 45),
  CareWear('cape', 'body', 'Баатрын нөмрөг', 70),
  CareWear('deel', 'body', 'Монгол дээл', 90),
];

/// The puppy of the care game: how full, clean and happy it is, its coins, level and clothes. It lives on this
/// phone only, one for each account. While the app is closed it slowly gets hungry, dirty and bored, but nothing
/// bad ever happens to it: the bars stop at [low]. The coins are only for this game; they are not bonus stars.
class Care extends ChangeNotifier {
  Care(this.prefs, String who, {DateTime Function()? clock})
      : _key = keyFor(who),
        now = clock ?? DateTime.now {
    _load();
    drain();
    daily();
  }
  static String keyFor(String who) => 'zoomies.care.v1.$who';
  static const low = 5.0;

  final SharedPreferences prefs;
  final String _key;
  final DateTime Function() now;

  String name = 'Зууми';
  double food = 60, clean = 45, joy = 60;
  int coins = 30, xp = 0, level = 1, best = 0, bestMatch = 0;

  /// the levels of the matching game that were passed, in order: how many stars each has (1 to 3)
  final stars = <int>[];

  /// a small tremble of the phone in the matching game
  bool buzz = true;
  Set<String> owned = {for (final w in careWears) if (w.cost == 0) w.id};
  Map<String, String> wear = {};
  int _at = 0;
  String _day = '';

  /// what today's first visit gave (0: it was given before)
  int gift = 0;

  /// a level reached since it was last asked for
  int _risen = 0;
  int takeRise() {
    final r = _risen;
    _risen = 0;
    return r;
  }

  int get need => 40 + level * 20; // to the next level
  bool get sad => min(food, min(clean, joy)) < 25;

  void _load() {
    try {
      final j = jsonDecode(prefs.getString(_key) ?? 'null');
      if (j is! Map) return;
      double bar(String k, double d) => ((j[k] as num?)?.toDouble() ?? d).clamp(low, 100.0);
      int whole(String k, int d) => max(0, (j[k] as num?)?.toInt() ?? d);
      food = bar('food', food);
      clean = bar('clean', clean);
      joy = bar('joy', joy);
      coins = whole('coins', coins);
      xp = whole('xp', xp);
      level = max(1, whole('level', level));
      best = whole('best', best);
      bestMatch = whole('match', bestMatch);
      stars.addAll(((j['stars'] as List?) ?? []).whereType<num>().map((e) => e.toInt().clamp(1, 3)));
      buzz = j['buzz'] != false;
      final n = (j['name'] ?? '').toString().trim();
      if (n.isNotEmpty) name = n;
      _at = whole('at', 0);
      _day = (j['day'] ?? '').toString();
      final known = {for (final w in careWears) w.id: w};
      owned.addAll(((j['owned'] as List?) ?? []).map((e) => e.toString()).where(known.containsKey));
      for (final e in ((j['wear'] as Map?) ?? {}).values) {
        final w = known[e.toString()];
        if (w != null && owned.contains(w.id)) wear[w.slot] = w.id;
      }
    } catch (_) {} // a broken copy: the puppy starts again with what could be read
  }

  void save() => prefs.setString(_key, jsonEncode({'name': name, 'food': food, 'clean': clean, 'joy': joy, 'coins': coins, 'xp': xp, 'level': level, 'best': best, 'match': bestMatch, 'stars': stars, 'buzz': buzz, 'owned': owned.toList(), 'wear': wear, 'at': _at, 'day': _day}));

  void _done() {
    save();
    notifyListeners();
  }

  /// what the time since the last look has taken: from full to empty in about a day (dirt: a day and a half)
  void drain() {
    final t = now().millisecondsSinceEpoch;
    final h = _at == 0 ? 0.0 : max(0, t - _at) / 3600000; // a clock set back takes nothing
    _at = t;
    food = max(low, food - h * 4);
    clean = max(low, clean - h * 2.7);
    joy = max(low, joy - h * 4.5);
    _done();
  }

  void daily() {
    final d = ymd(now());
    if (_day == d) return;
    _day = d;
    gift = 15;
    coins += gift;
    _done();
  }

  void _gain(int n) {
    xp += n;
    while (xp >= need) {
      xp -= need;
      level++;
      coins += 20;
      _risen = level;
    }
  }

  bool get full => food >= 97;

  /// false: too full, or not enough coins
  bool feed(CareFood f) {
    if (full || coins < f.cost) return false;
    coins -= f.cost;
    food = min(100, food + f.food);
    joy = min(100, joy + f.joy);
    clean = max(low, clean - 2); // crumbs
    _gain(6);
    _done();
    return true;
  }

  /// after the foam is washed off
  void bathe() {
    if (clean < 90) {
      coins += 5;
      _gain(15);
    }
    clean = 100;
    joy = min(100, joy + 5);
    _done();
  }

  void pet() {
    joy = min(100, joy + 2);
    _done();
  }

  void caughtBall() {
    joy = min(100, joy + 6);
    clean = max(low, clean - 1);
    food = max(low, food - .5);
    coins++;
    _gain(3);
    _done();
  }

  /// the end of a round of catching treats: the coins it earned
  int played(int score) {
    best = max(best, score);
    return _round(score ~/ 3);
  }

  /// Level [n] of the matching game is passed with [got] stars: the coins it earned. The first time gives the most,
  /// later only new stars do.
  int passed(int n, int got, int score) {
    bestMatch = max(bestMatch, score);
    if (n == stars.length + 1) {
      stars.add(got);
      return _round(10 + got * 5);
    }
    final more = n <= stars.length ? max(0, got - stars[n - 1]) : 0;
    if (more > 0) stars[n - 1] = got;
    return _round(4 + more * 5);
  }

  /// out of moves: a little for trying
  int failed() => _round(2);

  void setBuzz(bool on) {
    buzz = on;
    _done();
  }

  int _round(int won) {
    coins += won;
    joy = min(100, joy + 15);
    food = max(low, food - 3);
    _gain(min(30, won * 3 ~/ 2));
    _done();
    return won;
  }

  bool buy(CareWear w) {
    if (owned.contains(w.id) || coins < w.cost) return false;
    coins -= w.cost;
    owned.add(w.id);
    wear[w.slot] = w.id;
    joy = min(100, joy + 8);
    _gain(8);
    _done();
    return true;
  }

  /// puts it on, or takes it off when it is on already
  void dress(CareWear w) {
    if (!owned.contains(w.id)) return;
    wear[w.slot] == w.id ? wear.remove(w.slot) : wear[w.slot] = w.id;
    _done();
  }

  void rename(String n) {
    n = n.trim();
    if (n.isEmpty) return;
    name = n;
    _done();
  }
}
