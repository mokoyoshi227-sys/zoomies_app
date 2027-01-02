import 'dart:math';

import 'models.dart';
import 'util.dart';

/* The daily habit: what to log again with one tap, and how many days in a row something was logged.
   Worked out on the phone from the pet's own log. */

int _min(String t) => int.parse(t.substring(0, 2)) * 60 + int.parse(t.substring(3, 5));
final _hm = RegExp(r'^\d{2}:\d{2}$');

/// something of the last logged day that today does not have yet. [time]: when to log it
class Again {
  const Again(this.from, this.time, {required this.yesterday});
  final HealthLog from;
  final String time;
  final bool yesterday;
  String get type => from.type;

  HealthLog toLog(String today) => HealthLog(id: uuid(), type: type, date: today, time: time, amount: from.amount, minutes: from.minutes, km: from.km, name: from.name);
}

const againAhead = 180; // minutes: the evening meal is not offered in the morning
const againLate = 300; // and breakfast not at dinner time, right after dinner was logged
const againBack = 14; // days: older habits are not offered

/// one of each kind (food, walk): of that kind's last day before [today] whatever is nearest to [now] and not done yet
List<Again> againOf(Pet p, String today, String now) {
  final out = <Again>[];
  for (final k in ['food', 'walk']) {
    final of = p.logs.where((l) => l.type == k && isDate(l.date) && (k == 'food' ? l.amount ?? 0 : l.minutes ?? 0) > 0);
    final before = of.where((l) => l.date.compareTo(today) < 0);
    if (before.isEmpty) continue;
    final day = before.map((l) => l.date).reduce((a, b) => a.compareTo(b) > 0 ? a : b);
    if (dayNo(today) - dayNo(day) > againBack) continue;
    int at(HealthLog l) => _hm.hasMatch(l.time) ? _min(l.time) : _min(now);
    final left = before.where((l) => l.date == day).toList()..sort((a, b) => at(a).compareTo(at(b)));
    for (final d in of.where((l) => l.date == today).toList()..sort((a, b) => at(a).compareTo(at(b)))) {
      if (left.isEmpty) break;
      left.remove(left.reduce((a, b) => (at(a) - at(d)).abs() <= (at(b) - at(d)).abs() ? a : b));
    }
    final ready = left.where((l) => at(l) <= _min(now) + againAhead && at(l) >= _min(now) - againLate).toList();
    if (ready.isEmpty) continue;
    final l = ready.reduce((a, b) => (at(a) - _min(now)).abs() <= (at(b) - _min(now)).abs() ? a : b);
    out.add(Again(l, at(l) < _min(now) ? l.time : now, yesterday: day == addDays(today, -1)));
  }
  return out;
}

enum DayMark { done, skipped, missed, open }

const skipsAMonth = 2;
const streakSteps = [3, 7, 14, 30, 60, 100, 200, 365];

/// days in a row with at least one log. Up to [skipsAMonth] days a month may be left out: they do not count, but nothing is lost
class Streak {
  const Streak({this.days = 0, this.best = 0, this.today = false, this.skips = skipsAMonth, this.week = const []});
  final int days, best, skips;
  final bool today; // something was logged today
  final List<(String, DayMark)> week; // the last seven days, today last

  /// the next badge, null when all are won
  int? get next => streakSteps.where((s) => s > best).firstOrNull;
}

Streak streakOf(Pet p, String today) {
  final on = {for (final l in p.logs) if (isDate(l.date) && l.date.compareTo(today) <= 0) l.date};
  final oldest = addDays(today, -1100);
  final first = on.isEmpty ? today : on.reduce((a, b) => a.compareTo(b) < 0 ? a : b);
  var run = 0, best = 0, gap = 0;
  final used = <String, int>{}, skipped = <String>[];
  for (var d = first.compareTo(oldest) < 0 ? oldest : first; d.compareTo(today) <= 0; d = addDays(d, 1)) {
    if (on.contains(d)) {
      run++;
      gap = 0;
      best = max(best, run);
    } else if (d != today && run > 0) {
      final m = d.substring(0, 7);
      if (gap < skipsAMonth && (used[m] ?? 0) < skipsAMonth) {
        gap++;
        used[m] = (used[m] ?? 0) + 1;
        skipped.add(d);
      } else {
        skipped.length -= gap; // it broke after all: these were missed
        run = gap = 0;
        used.clear();
      }
    }
  }
  return Streak(
    days: run, best: best, today: on.contains(today), skips: skipsAMonth - (used[today.substring(0, 7)] ?? 0),
    week: [
      for (var i = 6; i >= 0; i--)
        if (addDays(today, -i) case final d) (d, on.contains(d) ? DayMark.done : skipped.contains(d) ? DayMark.skipped : i == 0 ? DayMark.open : DayMark.missed),
    ],
  );
}

/// the badge won by going from [before] to [after], if any
int? stepWon(Streak before, Streak after) => streakSteps.where((s) => before.best < s && after.best >= s).lastOrNull;

/* ---------- reminders (supabase/remind.sql) ---------- */
/// what can be reminded of: the slot, its name, the time offered first
const remindSlots = {
  'food1': ('Өглөөний хоол', '08:00'),
  'food2': ('Оройн хоол', '19:00'),
  'walk1': ('Өглөөний салхилуулалт', '07:30'),
  'walk2': ('Оройн салхилуулалт', '18:30'),
};
const remindFrom = 6, remindTo = 22; // hours: never at night

List<String> slotsFor(Pet p) => [for (final s in remindSlots.keys) if (p.k == 'dog' || s.startsWith('food')) s];

/// the time offered for a slot: when it was last done in the morning or the evening, rounded to five minutes
String remindTime(Pet p, String slot) {
  final k = slot.substring(0, 4), early = slot.endsWith('1');
  final l = p.logs.where((l) => l.type == k && isDate(l.date) && _hm.hasMatch(l.time) && (early ? _min(l.time) < 12 * 60 : _min(l.time) >= 16 * 60) && _min(l.time) >= remindFrom * 60 && _min(l.time) < (remindTo + 1) * 60 - 5).toList()
    ..sort((a, b) => (a.date + a.time).compareTo(b.date + b.time));
  if (l.isEmpty) return remindSlots[slot]!.$2;
  final m = (_min(l.last.time) / 5).round() * 5;
  return '${pad2(m ~/ 60)}:${pad2(m % 60)}';
}
