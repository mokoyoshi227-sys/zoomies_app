import 'dart:math';

import 'models.dart';
import 'util.dart';

/* The care score: 0–100 worked out on the phone from the pet's own log, nothing else. It says how regular the care is,
   never how healthy the pet is. What was never logged is left out of it instead of counting as bad. */

enum CareLevel { good, fair, low }

CareLevel careLevel(int score) => score >= 80 ? CareLevel.good : score >= 50 ? CareLevel.fair : CareLevel.low;

const careDays = 7; // food and walks: the last week
const careStart = 3; // and only once there are this many days of them
const parasiteDays = 90; // a treatment against parasites is good for this many days
const parasiteName = 'Шимэгчийн эм';
final parasiteRe = RegExp('шимэгч|паразит|туулга|хорхой|хачиг|бөөс|бүүрэг', caseSensitive: false);

/// one thing that counts. [score] null = not enough in the log yet
class CarePart {
  const CarePart(this.k, this.weight, {this.score, this.value = '', required this.note, this.todo = '', this.vet = false});
  final String k; // food, walk, vaccine, parasite
  final int weight;
  final int? score;
  final String value, note, todo;
  final bool vet; // [todo] is something for a vet
}

class CareScore {
  CareScore(this.parts);
  final List<CarePart> parts;
  late final known = [for (final p in parts) if (p.score != null) p];

  /// null = nothing to go by yet
  late final int? score = known.isEmpty ? null : (known.fold(0, (a, p) => a + p.score! * p.weight) / known.fold(0, (a, p) => a + p.weight)).round();

  /// what to do: what is for a vet, then the weakest, then what was never logged
  late final todos = [...([for (final p in known) if (p.todo.isNotEmpty) p]..sort((a, b) => a.vet != b.vet ? (a.vet ? -1 : 1) : a.score!.compareTo(b.score!))), for (final p in parts) if (p.score == null && p.todo.isNotEmpty) p];
}

int? _months(String birth, String day) {
  if (!isDate(birth) || birth.compareTo(day) > 0) return null;
  final a = parts(birth), b = parts(day);
  return (b[0] - a[0]) * 12 + b[1] - a[1] - (b[2] < a[2] ? 1 : 0);
}

/// minutes of walking a day: less for a puppy and an old dog
int walkGoal(Pet p, String day) {
  final m = _months(p.birth, day);
  return m != null && (m < 6 || m >= 120) ? 20 : 30;
}

/// how [p] was cared for up to [day]. [over]: that day is behind us, so a day without a log counts; today still may get one
CareScore careOf(Pet p, String day, {bool over = false}) {
  final logs = [for (final l in p.logs) if (isDate(l.date) && l.date.compareTo(day) <= 0) l];
  final shots = p.k == 'dog' || p.k == 'cat';
  return CareScore([
    _food(logs, day, over),
    if (p.k == 'dog') _walk(logs, day, over, walkGoal(p, day)),
    if (shots || logs.any((l) => l.type == 'vaccine')) _vaccine(logs, day),
    if (shots || logs.any((l) => l.type == 'med' && parasiteRe.hasMatch(l.name))) _parasite(logs, day),
  ]);
}

/// the scores of the last [n] days up to today, from the first day there was one
List<(String, int)> careHistory(Pet p, String today, {int n = 30}) {
  final out = <(String, int)>[];
  for (var i = n - 1; i >= 0; i--) {
    final d = addDays(today, -i), s = careOf(p, d, over: i > 0).score;
    if (s != null) out.add((d, s));
  }
  return out;
}

/// the days a daily habit is judged by: up to a week, ending today if it was already done today
({List<String> days, Map<String, int> sum, int wait})? _week(List<HealthLog> logs, String day, bool over, int Function(HealthLog) val) {
  final sum = <String, int>{};
  for (final l in logs) {
    sum[l.date] = (sum[l.date] ?? 0) + val(l);
  }
  if (sum.isEmpty) return null;
  final all = sum.keys.toList()..sort();
  if (dayNo(day) - dayNo(all.last) > 30) return null;
  final end = over || sum.containsKey(day) ? day : addDays(day, -1);
  final since = dayNo(end) - dayNo(all.first) + 1, n = min(careDays, since);
  return (days: [for (var i = n - 1; i >= 0; i--) addDays(end, -i)], sum: sum, wait: max(0, careStart - since));
}

CarePart _food(List<HealthLog> logs, String day, bool over) {
  final food = logs.where((l) => l.type == 'food').toList();
  final w = _week(food, day, over, (l) => l.amount ?? 0);
  if (w == null) return const CarePart('food', 30, note: 'Бүртгэл алга', todo: 'Хооллолтоо бүртгэж эхлээрэй');
  if (w.wait > 0) return CarePart('food', 30, note: 'Дахиад ${w.wait} хоног бүртгэвэл оноо гарна');
  final fed = w.days.where(w.sum.containsKey).toList(), grams = [for (final d in fed) if (w.sum[d]! > 0) w.sum[d]!];
  final perDay = grams.isEmpty ? 0.0 : grams.reduce((a, b) => a + b) / grams.length;

  // this week's helpings against those of the four weeks before it
  final from = addDays(w.days.first, -28);
  final old = [for (final e in w.sum.entries) if (e.value > 0 && e.key.compareTo(from) >= 0 && e.key.compareTo(w.days.first) < 0) e.value];
  final was = old.length >= 5 && grams.length >= 3 ? old.reduce((a, b) => a + b) / old.length : 0.0;
  final change = was > 0 ? (perDay - was) / was : 0.0, odd = change.abs() >= .3;
  final pct = '${(change.abs() * 100).round()}%';
  return CarePart(
    'food', 30,
    score: max(0, (fed.length / w.days.length * 100).round() - (odd ? 25 : 0)),
    value: perDay > 0 ? '${num0(perDay, 0)} гр' : '${fed.length} хоног',
    note: odd ? 'Өмнөх сарынхаас $pct ${change < 0 ? 'бага' : 'их'} идэж байна' : '${w.days.length} өдрөөс ${fed.length} өдөр бүртгэсэн',
    todo: odd ? 'Хоолны хэмжээ $pct ${change < 0 ? 'багассан' : 'нэмэгдсэн'} байна. Шалтгаан нь тодорхойгүй бол эмчээс асуугаарай' : fed.length < w.days.length ? 'Хооллолтоо өдөр бүр бүртгээрэй' : '',
    vet: odd,
  );
}

CarePart _walk(List<HealthLog> logs, String day, bool over, int goal) {
  final w = _week(logs.where((l) => l.type == 'walk').toList(), day, over, (l) => l.minutes ?? 0);
  if (w == null) return const CarePart('walk', 30, note: 'Бүртгэл алга', todo: 'Салхилуулалтаа бүртгэж эхлээрэй');
  if (w.wait > 0) return CarePart('walk', 30, note: 'Дахиад ${w.wait} хоног бүртгэвэл оноо гарна');
  final mins = [for (final d in w.days) w.sum[d] ?? 0], met = mins.where((m) => m >= goal).length;
  return CarePart(
    'walk', 30,
    score: (mins.fold(0.0, (a, m) => a + min(1, m / goal)) / mins.length * 100).round(),
    value: '${num0(mins.reduce((a, b) => a + b) / mins.length, 0)} мин',
    note: '${mins.length} өдрөөс $met өдөр $goal минут хүрсэн',
    todo: met < mins.length ? 'Өдөрт $goal минутаас доошгүй салхилуулаарай' : '',
  );
}

CarePart _vaccine(List<HealthLog> logs, String day) {
  final v = logs.where((l) => l.type == 'vaccine').toList()..sort((a, b) => a.date.compareTo(b.date));
  if (v.isEmpty) return const CarePart('vaccine', 25, note: 'Бүртгэл алга', todo: 'Хийлгэсэн вакцинаа бүртгээрэй');
  final due = vaccineDue(v, day);
  if (due.late case final l?) {
    final n = dayNo(day) - dayNo(l.due);
    return CarePart('vaccine', 25, score: n <= 30 ? 50 : 20, value: 'Хэтэрсэн', note: '${l.name} · $n хоног', todo: '${l.name}: хугацаа нь $n хоног хэтэрсэн', vet: true);
  }
  if (due.next case final l?) {
    final n = dayNo(l.due) - dayNo(day);
    return CarePart('vaccine', 25, score: 100, value: n == 0 ? 'Өнөөдөр' : '$n хоног', note: n == 0 ? l.name : '${l.name} хүртэл', todo: n <= 14 ? '${l.name}: ${n == 0 ? 'өнөөдөр' : '$n хоногийн дараа'} хийлгэнэ' : '', vet: n <= 14);
  }
  final n = dayNo(day) - dayNo(v.last.date), old = n > 365;
  return CarePart('vaccine', 25, score: old ? 50 : 100, value: prettyDate(v.last.date), note: old ? '${v.last.name} · жил өнгөрсөн' : v.last.name, todo: old ? 'Сүүлийн вакцинаас хойш жил өнгөрсөн. Дараагийнхыг эмчээс асуугаарай' : '', vet: old);
}

CarePart _parasite(List<HealthLog> logs, String day) {
  final m = logs.where((l) => l.type == 'med' && parasiteRe.hasMatch(l.name)).map((l) => l.date).toList()..sort();
  if (m.isEmpty) return const CarePart('parasite', 15, note: 'Бүртгэл алга', todo: 'Шимэгчийн эм өгсөн бол бүртгээрэй');
  final n = dayNo(day) - dayNo(m.last), ok = n <= parasiteDays;
  return CarePart('parasite', 15, score: ok ? 100 : n <= parasiteDays + 30 ? 60 : 20, value: n == 0 ? 'Өнөөдөр' : '$n хоног', note: n == 0 ? 'өгсөн' : 'өмнө өгсөн', todo: ok ? '' : 'Шимэгчийн эм өгснөөс хойш 3 сар өнгөрсөн', vet: !ok);
}

/// the vaccine that is overdue the longest and the one that comes next; a later shot of the same name settles the earlier one
({HealthLog? late, HealthLog? next}) vaccineDue(List<HealthLog> logs, String today) {
  final v = logs.where((l) => l.type == 'vaccine' && l.due.isNotEmpty);
  final open = v.where((l) => !logs.any((x) => x.type == 'vaccine' && x.id != l.id && x.name.toLowerCase() == l.name.toLowerCase() && x.date.compareTo(l.date) > 0)).toList();
  final late = open.where((l) => l.due.compareTo(today) < 0).toList()..sort((a, b) => a.due.compareTo(b.due));
  final next = open.where((l) => l.due.compareTo(today) >= 0).toList()..sort((a, b) => a.due.compareTo(b.due));
  return (late: late.firstOrNull, next: next.firstOrNull);
}
