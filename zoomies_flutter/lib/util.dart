import 'dart:math';

/* dates are local calendar strings 'YYYY-MM-DD' and times 'HH:MM', never timestamps, so totals never shift */
String pad2(int n) => n.toString().padLeft(2, '0');
String ymd(DateTime d) => '${d.year}-${pad2(d.month)}-${pad2(d.day)}';
String todayStr() => ymd(DateTime.now());
String nowHM() {
  final d = DateTime.now();
  return '${pad2(d.hour)}:${pad2(d.minute)}';
}

List<int> parts(String s) => s.split('-').map((x) => int.tryParse(x) ?? 0).toList();
int dayNo(String s) {
  final p = parts(s);
  return DateTime.utc(p[0], p[1], p[2]).millisecondsSinceEpoch ~/ 86400000;
}

int daysIn(int y, int m) => DateTime.utc(y, m + 1, 0).day;
String prettyDate(String s) {
  if (!isDate(s)) return s;
  final p = parts(s);
  return '${p[0]}.${pad2(p[1])}.${pad2(p[2])}';
}

String mon(int m) => '$m-р сар';
bool isDate(String? s) => s != null && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s);
String addDays(String s, int n) {
  final p = parts(s);
  return ymd(DateTime(p[0], p[1], p[2] + n));
}

String hm(Object? t) {
  final s = (t ?? '').toString();
  return s.length >= 5 ? s.substring(0, 5) : s;
}

const dayMn = ['Да', 'Мя', 'Лх', 'Пү', 'Ба', 'Бя', 'Ня']; // DateTime.weekday 1 = Monday

String _group(int n) {
  final s = n.abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return (n < 0 ? '-' : '') + b.toString();
}

String fmt(num n) => '${_group(n.round())}₮';

/// 1,234.5 with at most [max] decimals
String num0(num v, [int max = 1]) {
  final f = pow(10, max);
  final r = (v * f).round() / f;
  final whole = r.truncate();
  final frac = (r - whole).abs();
  var s = _group(whole);
  if (frac > 0 && max > 0) {
    var d = frac.toStringAsFixed(max).substring(2).replaceAll(RegExp(r'0+$'), '');
    if (d.isNotEmpty) s += '.$d';
  }
  if (whole == 0 && r < 0) s = '-$s';
  return s;
}

String fmtG(num g) => g >= 1000 ? '${(g / 1000).toStringAsFixed(g % 1000 != 0 ? 1 : 0)} кг' : '${g.round()} гр';

String ago(int t) {
  final m = (DateTime.now().millisecondsSinceEpoch - t) ~/ 60000;
  if (m < 1) return 'Дөнгөж сая';
  if (m < 60) return '$m минутын өмнө';
  final h = m ~/ 60;
  if (h < 24) return '$h цагийн өмнө';
  return '${h ~/ 24} өдрийн өмнө';
}

/// the same where there is little room
String agoShort(int t) {
  final m = (DateTime.now().millisecondsSinceEpoch - t) ~/ 60000;
  return m < 1 ? 'сая' : m < 60 ? '$m мин' : m < 1440 ? '${m ~/ 60} цаг' : '${m ~/ 1440} өдөр';
}

int parseTime(String? iso) => DateTime.tryParse(iso ?? '')?.millisecondsSinceEpoch ?? DateTime.now().millisecondsSinceEpoch;

/// "2 нас 3 сар" from a yyyy-mm-dd birth date
String ageText(String birth) {
  if (!isDate(birth)) return '';
  final p = parts(birth), n = DateTime.now();
  final b = DateTime(p[0], p[1], p[2]);
  if (b.isAfter(n)) return '';
  var m = (n.year - b.year) * 12 + n.month - b.month;
  if (n.day < b.day) m--;
  final y = m ~/ 12, r = m % 12;
  if (y == 0 && r == 0) return '1 сар хүрээгүй';
  return [if (y > 0) '$y нас', if (r > 0) '$r сар'].join(' ');
}

final _rnd = Random.secure();
String uuid() {
  final b = List<int>.generate(16, (_) => _rnd.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

bool isUUID(String? s) => RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$', caseSensitive: false).hasMatch(s ?? '');

String telHref(String? p) => 'tel:${(p ?? '').replaceAll(RegExp(r'[^\d+]'), '')}';

/// 8 digits typed into a phone box are shown as "9911 2233"
String fmtPhone(String v) {
  final d = v.replaceAll(RegExp(r'\D'), '');
  final x = d.length > 8 ? d.substring(0, 8) : d;
  return x.length > 4 ? '${x.substring(0, 4)} ${x.substring(4)}' : x;
}

bool phoneOk(String v) => v.replaceAll(RegExp(r'\D'), '').length == 8;
bool emailOk(String v) => RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(v.trim());

String prettyCode(String? c) => c == null || c.length < 5 ? (c ?? '') : '${c.substring(0, 4)}-${c.substring(4)}';
String tagCodeText(String c) => c.length < 6 ? c : '${c.substring(0, 5)} ${c.substring(5)}';
final codeRe = RegExp(r'^[A-HJ-NP-Z2-9]{10}$');

String fmtDist(double m) => m < 1000 ? '${max(10, (m / 10).round() * 10)} м' : '${(m / 1000).toStringAsFixed(m < 10000 ? 1 : 0)} км';
String fmtDur(double s) {
  final m = max(1, (s / 60).round());
  return m < 60 ? '$m мин' : '${m ~/ 60} ц${m % 60 != 0 ? ' ${m % 60} мин' : ''}';
}

double crowM(double lat1, double lng1, double lat2, double lng2) {
  const r = pi / 180;
  final x = pow(sin((lat2 - lat1) * r / 2), 2) + cos(lat1 * r) * cos(lat2 * r) * pow(sin((lng2 - lng1) * r / 2), 2);
  return 12742e3 * asin(sqrt(x));
}

double niceMax(double v) {
  final p = pow(10, (log(v) / ln10).floor()).toDouble();
  return [1, 2, 2.5, 5, 10].map((s) => s * p).firstWhere((x) => x >= v, orElse: () => 10 * p);
}
