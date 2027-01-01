import 'util.dart';

/* A page's working days (supabase/schedule.sql): seven entries, Monday first; ('09:00', '18:00') or null for a day off.
   '24:00' closes at midnight. */

const dayLong = ['Даваа', 'Мягмар', 'Лхагва', 'Пүрэв', 'Баасан', 'Бямба', 'Ням'];
typedef Week = List<(String, String)?>;

/// the week as the page keeps it, or null while it is not set
Week? weekOf(Map? row) {
  final w = row?['week'];
  if (w is! List || w.length != 7) return null;
  return [for (final d in w) d is List && d.length == 2 ? (d[0].toString(), d[1].toString()) : null];
}

List<Object?> weekJson(Week w) => [for (final d in w) d == null ? null : [d.$1, d.$2]];

/// that weekday's hours (1 = Monday); a clinic whose week is not set is open every day between its two old times
(String, String)? hoursOn(Map c, int weekday) {
  final w = weekOf(c);
  if (w != null) return w[weekday - 1];
  final o = hm(c['open_time']), cl = hm(c['close_time']);
  return o.length == 5 && cl.length == 5 ? (o, cl) : null;
}

String hoursText((String, String)? h) => h == null ? 'Амарна' : h == ('00:00', '24:00') ? '24 цаг' : '${h.$1}–${h.$2}';

/// open at [now]? and what comes next: "18:00 хүртэл", "Маргааш 09:00-д нээгдэнэ"; null when nothing is known
(bool, String)? openAt(Map c, DateTime now) {
  final t = '${pad2(now.hour)}:${pad2(now.minute)}', today = hoursOn(c, now.weekday);
  if (today != null && t.compareTo(today.$1) >= 0 && t.compareTo(today.$2) < 0) return (true, today == ('00:00', '24:00') ? '24 цаг' : '${today.$2} хүртэл');
  if (today != null && t.compareTo(today.$1) < 0) return (false, '${today.$1}-д нээгдэнэ');
  for (var i = 1; i <= 7; i++) {
    final wd = (now.weekday - 1 + i) % 7, h = hoursOn(c, wd + 1);
    if (h != null) return (false, '${i == 1 ? 'Маргааш' : dayLong[wd]} ${h.$1}-д нээгдэнэ');
  }
  return weekOf(c) == null ? null : (false, 'Түр амарч байна');
}

/// "10:30" + 45 → "11:15"
String plusMin(String at, int m) {
  final p = at.split(':'), n = int.parse(p[0]) * 60 + int.parse(p[1]) + m;
  return n >= 1440 ? '24:00' : '${pad2(n ~/ 60)}:${pad2(n % 60)}';
}

/// "30 мин", "1 цаг", "1 цаг 30 мин"
String minText(int m) => [if (m >= 60) '${m ~/ 60} цаг', if (m % 60 > 0) '${m % 60} мин'].join(' ');
