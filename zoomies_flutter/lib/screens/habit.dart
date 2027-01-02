import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../habit.dart';
import '../icons.dart';
import '../platform/platform.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import '../widgets/glass_icon.dart';
import 'home.dart';

/* ---------- logging again with one tap, days in a row, and the reminders ---------- */

/// the pet a reminder's link opens (`./#pet=` and its id)
String? petLink(String url) => RegExp(r'#pet=([0-9a-fA-F-]{36})$').firstMatch(url)?[1]?.toLowerCase();

void showPet(String id) {
  st.pendingPet = null;
  if (!st.profiles.any((p) => p.id == id)) return;
  closeSheet();
  navKey.currentState?.popUntil((r) => r.isFirst);
  st.cur = id;
  st.save();
  st.go('home');
}

/// what to say after something was logged: a badge if that won one
String loggedText(Pet p, String kind, Streak was) {
  final step = stepWon(was, streakOf(p, todayStr()));
  return step == null ? '${ht[kind]!.n} бүртгэгдлээ.' : '$step өдөр дараалан бүртгэлээ! Шинэ тэмдэг авлаа.';
}

Color get _flame => Z.dark ? const Color(0xFFFFA24A) : const Color(0xFFD9480F); // readable on light and dark

/// the number of days in a row, next to «Өнөөдөр»; grey until today has a log
class StreakPill extends StatelessWidget {
  const StreakPill(this.pet, {super.key});
  final Pet pet;
  @override
  Widget build(BuildContext context) {
    final s = streakOf(pet, todayStr());
    if (s.days == 0) return const SizedBox();
    final c = s.today ? _flame : Z.muted;
    return Semantics(
      button: true,
      label: '${s.days} өдөр дараалан бүртгэсэн',
      excludeSemantics: true,
      child: Press(
        onTap: () => openStreak(pet),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          height: 30,
          padding: const EdgeInsets.fromLTRB(8, 0, 11, 0),
          decoration: BoxDecoration(color: s.today ? glassOrange.$1.withValues(alpha: Z.dark ? .2 : .24) : Z.card, borderRadius: BorderRadius.circular(15)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Ico('flame', size: 16, color: c),
            const SizedBox(width: 4),
            Text('${s.days}', style: Z.ui(size: 14, weight: FontWeight.w800, color: c, height: 1)),
          ]),
        ),
      ),
    );
  }
}

/// the same as last time, one tap each
class AgainRow extends StatefulWidget {
  const AgainRow(this.pet, {super.key});
  final Pet pet;
  @override
  State<AgainRow> createState() => _AgainRowState();
}

class _AgainRowState extends State<AgainRow> with WidgetsBindingObserver {
  DateTime last = DateTime(0);
  Timer? tick;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    tick = Timer.periodic(const Duration(minutes: 5), (_) => setState(() {})); // what is offered follows the clock
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) setState(() {});
  }

  @override
  void dispose() {
    tick?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void log(Again a) {
    final now = DateTime.now(), p = widget.pet;
    if (now.difference(last).inMilliseconds < 1200) return; // a double tap must not log the next meal too
    last = now;
    final was = streakOf(p, todayStr()), rec = a.toLog(todayStr());
    p.logs.add(rec);
    if (!st.save()) {
      p.logs.remove(rec);
      return toast('Утасны санах ой дүүрсэн тул хадгалж чадсангүй.');
    }
    HapticFeedback.mediumImpact();
    st.pushItems();
    st.changed();
    setState(() {});
    toast(loggedText(p, a.type, was));
  }

  @override
  Widget build(BuildContext context) {
    final list = againOf(widget.pet, todayStr(), nowHM());
    return AnimatedSize(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: list.isEmpty
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                  child: Text(list.every((a) => a.yesterday) ? 'Өчигдрийнх шиг нэг товчоор' : 'Өмнөх шигээ нэг товчоор', style: Z.ui(size: 12.5, weight: FontWeight.w700, color: Z.muted)),
                ),
                IntrinsicHeight(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    for (final (i, a) in list.indexed) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(child: _again(a)),
                    ],
                  ]),
                ),
              ]),
            ),
    );
  }

  Widget _again(Again a) {
    final what = a.type == 'food' ? '${num0(a.from.amount!, 0)} гр' : '${num0(a.from.minutes!, 0)} мин';
    return Semantics(
      button: true,
      label: '${ht[a.type]!.n} $what, ${a.time} цагт бүртгэх',
      excludeSemantics: true,
      child: Press(
        onTap: () => log(a),
        scale: .96,
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
          decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(20)),
          child: Row(children: [
            HealthGlass(a.type, size: 34, on: Z.card),
            const SizedBox(width: 8),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(what, maxLines: 1, style: Z.ui(size: 15, weight: FontWeight.w800, color: Z.ink, height: 1.2))),
                Text(a.time, style: Z.ui(size: 12, color: Z.muted, height: 1.3)),
              ]),
            ),
            const SizedBox(width: 4),
            Container(width: 30, height: 30, decoration: BoxDecoration(color: Z.pine, shape: BoxShape.circle), alignment: Alignment.center, child: Ico('check', size: 14, color: Z.onPine)),
          ]),
        ),
      ),
    );
  }
}

/// offered once the pet has a log and no reminder yet; gone for good when it is closed
class RemindHint extends StatelessWidget {
  const RemindHint(this.pet, {super.key});
  final Pet pet;
  static const _key = 'zoomies.remindhint';
  @override
  Widget build(BuildContext context) {
    if (!st.canRemind || !pet.cloud || pet.logs.isEmpty || st.reminders.values.any((m) => m.isNotEmpty) || (st.prefs.getBool(_key) ?? false)) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Press(
        onTap: () => openReminders(pet),
        scale: .98,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
          decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(20)),
          child: Row(children: [
            IconTile(icon: 'bell', fg: Z.pine, bg: Z.blueSoft, size: 38),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Цагт нь сануулах уу?', style: Z.ui(size: 13.5, weight: FontWeight.w700, color: Z.pine)),
                Text('Хооллох${pet.k == 'dog' ? ', салхилуулах' : ''} цагаа сонгоорой.', style: Z.ui(size: 12, color: Z.muted, height: 1.35)),
              ]),
            ),
            Semantics(
              button: true,
              label: 'Дахиж бүү харуул',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  unawaited(st.prefs.setBool(_key, true));
                  st.changed();
                },
                child: SizedBox(width: 44, height: 44, child: Center(child: Ico('close', size: 15, color: Z.muted))),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/* ---------- the sheet behind the flame ---------- */
void openStreak(Pet p) => openSheet('streak', (_) => _StreakSheet(p));

const _dayShort = ['Да', 'Мя', 'Лх', 'Пү', 'Ба', 'Бя', 'Ня'];

class _StreakSheet extends StatelessWidget {
  const _StreakSheet(this.pet);
  final Pet pet;
  @override
  Widget build(BuildContext context) {
    final s = streakOf(pet, todayStr()), next = s.next;
    return SheetBody(title: '${pet.name} · өдрийн цуврал', children: [
      Container(
        padding: const EdgeInsets.fromLTRB(12, 28, 12, 16),
        decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(24)),
        child: Column(children: [
          GlassIcon('flame', glassOrange, size: 54, on: Z.card, calm: true),
          const SizedBox(height: 12),
          Text('${s.days} өдөр дараалан', textAlign: TextAlign.center, style: Z.ui(size: 24, weight: FontWeight.w800, color: Z.pine, spacing: -.7, height: 1.2)),
          const SizedBox(height: 3),
          Text(s.today ? 'Өнөөдрийн бүртгэл хийгдсэн.' : 'Өнөөдөр нэг зүйл бүртгэвэл үргэлжилнэ.', textAlign: TextAlign.center, style: Z.ui(size: 13, color: Z.muted, height: 1.4)),
          const SizedBox(height: 16),
          Row(children: [for (final (d, m) in s.week) Expanded(child: _day(d, m))]),
        ]),
      ),
      const SizedBox(height: 8),
      IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: _fact('${s.best} өдөр', 'хамгийн урт цуврал')),
          const SizedBox(width: 8),
          Expanded(child: _fact('${s.skips} өдөр', 'энэ сард алгасаж болно')),
        ]),
      ),
      const Lbl('Тэмдгүүд'),
      LayoutBuilder(
        builder: (_, box) => Wrap(runSpacing: 12, children: [
          for (final n in streakSteps) SizedBox(width: box.maxWidth / 4, child: _badge(n, s.best >= n)),
        ]),
      ),
      const SizedBox(height: 14),
      Text('${next == null ? 'Бүх тэмдгийг цуглуулжээ!' : 'Дараагийн тэмдэг: $next өдөр.'} Хоол, салхилуулалт, эм, вакцины аль нэгийг бүртгэсэн өдөр тооцогдоно. Сард $skipsAMonth өдөр алгассан ч цуврал тасрахгүй.', style: Z.ui(size: 12.5, color: Z.muted, height: 1.5)),
      if (st.canRemind && pet.cloud) ...[
        const SizedBox(height: 16),
        ZButton('Сануулгын цаг', icon: 'bell', kind: BtnKind.book, onTap: () => openReminders(pet)),
      ],
    ]);
  }

  Widget _day(String d, DayMark m) {
    final q = parts(d), c = _flame;
    final (bg, icon, ink) = switch (m) {
      DayMark.done => (glassOrange.$1.withValues(alpha: Z.dark ? .24 : .28), 'check', c),
      DayMark.skipped => (Z.mint, 'minus', Z.muted),
      _ => (Colors.transparent, '', Z.muted),
    };
    return Semantics(
      label: '${prettyDate(d)}: ${switch (m) { DayMark.done => 'бүртгэсэн', DayMark.skipped => 'алгассан, цуврал хэвээр', DayMark.missed => 'бүртгээгүй', DayMark.open => 'өнөөдөр, бүртгээгүй байна' }}',
      excludeSemantics: true,
      child: Column(children: [
        Text(_dayShort[DateTime(q[0], q[1], q[2]).weekday - 1], style: Z.ui(size: 11.5, weight: FontWeight.w700, color: Z.muted)),
        const SizedBox(height: 6),
        Container(
          width: 32, height: 32,
          decoration: BoxDecoration(color: bg, shape: BoxShape.circle, border: m == DayMark.open ? Border.all(color: c, width: 2) : m == DayMark.missed ? Border.all(color: Z.line, width: 2) : null),
          alignment: Alignment.center,
          child: icon.isEmpty ? null : icon == 'minus' ? Container(width: 11, height: 2.5, decoration: BoxDecoration(color: ink, borderRadius: BorderRadius.circular(2))) : Ico(icon, size: 14, color: ink),
        ),
      ]),
    );
  }

  Widget _fact(String n, String t) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(20)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(n, style: Z.ui(size: 18, weight: FontWeight.w800, color: Z.pine, spacing: -.4)),
          Text(t, style: Z.ui(size: 12, color: Z.muted, height: 1.35)),
        ]),
      );

  Widget _badge(int n, bool won) => Semantics(
        label: '$n өдрийн тэмдэг, ${won ? 'авсан' : 'аваагүй'}',
        excludeSemantics: true,
        child: Column(children: [
          Container(
            width: 54, height: 54,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: won ? null : Z.card,
              gradient: won ? LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [glassOrange.$1, glassOrange.$2]) : null,
            ),
            alignment: Alignment.center,
            child: Ico('flame', size: 24, color: won ? Colors.white : Color.alphaBlend(Z.pine.withValues(alpha: .28), Z.card)),
          ),
          const SizedBox(height: 5),
          Text('$n өдөр', maxLines: 1, style: Z.ui(size: 12, weight: FontWeight.w700, color: won ? Z.ink : Z.muted)),
        ]),
      );
}

/* ---------- the times ---------- */
void openReminders(Pet p) => openSheet('remind', (_) => RemindSheet(p));

class RemindSheet extends StatefulWidget {
  const RemindSheet(this.pet, {super.key});
  final Pet pet;
  @override
  State<RemindSheet> createState() => _RemindSheetState();
}

class _RemindSheetState extends State<RemindSheet> {
  late final slots = slotsFor(widget.pet);
  late final Map<String, String> times = {for (final s in slots) s: st.reminders[widget.pet.id]?[s] ?? remindTime(widget.pet, s)};
  String open = '';
  bool busy = false;

  bool on(String s) => st.reminders[widget.pet.id]?[s] != null;

  Future<void> put(String slot, String? at) async {
    if (!await st.setReminder(widget.pet.id, slot, at)) toast('Сануулгыг хадгалж чадсангүй. Интернэтээ шалгана уу.');
  }

  /// the wheels turn through many times; only the one they stop at is saved
  void keep() {
    final s = open;
    if (s.isNotEmpty && on(s) && st.reminders[widget.pet.id]![s] != times[s]) unawaited(put(s, times[s]));
  }

  void toggleWheels(String s) {
    keep();
    setState(() => open = open == s ? '' : s);
  }

  Future<void> flip(String s, bool v) async {
    if (!v) {
      if (open == s) setState(() => open = '');
      return put(s, null);
    }
    // the phone asks for its permission straight from this tap
    if (st.push == 'off') {
      setState(() => busy = true);
      final said = await st.setPush(true);
      if (!mounted) return;
      setState(() => busy = false);
      if (st.push != 'on') return toast(said);
    }
    await put(s, times[s]);
  }

  @override
  void dispose() {
    final s = open, id = widget.pet.id, t = times[s];
    if (s.isNotEmpty && on(s) && st.reminders[id]![s] != t) Future.microtask(() => st.setReminder(id, s, t)); // closed with the wheels open
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: st,
        builder: (context, _) {
          final no = switch (st.push) {
            'denied' when hasPushSettings => 'Утасныхаа тохиргоонд Zoomies-ийн мэдэгдлийг зөвшөөрсний дараа сануулга ирнэ.',
            'denied' => 'Утас, хөтчийнхөө тохиргооноос Zoomies-ийн мэдэгдлийг зөвшөөрсний дараа сануулга ирнэ.',
            'install' => 'iPhone дээр Safari-ийн Share → «Add to Home Screen»-ээр суулгаад, тэндээс нээж сануулгаа асаана.',
            _ => '',
          };
          final quiet = no.isEmpty && st.push == 'off' && slots.any(on);
          return SheetBody(title: '${widget.pet.name} · сануулга', children: [
            if (no.isNotEmpty) _note(no),
            if (st.push == 'denied' && hasPushSettings) ...[const SizedBox(height: 8), ZButton('Тохиргоо нээх', icon: 'bell', onTap: openPushSettings), const SizedBox(height: 6)],
            if (quiet) ...[
              _note('Сануулга тохируулсан ч энэ утсанд мэдэгдэл унтраалттай байна.'),
              const SizedBox(height: 8),
              ZButton('Мэдэгдэл асаах', icon: 'bell', onTap: busy ? null : () async {
                setState(() => busy = true);
                final said = await st.setPush(true);
                if (mounted) setState(() => busy = false);
                toast(said);
              }),
              const SizedBox(height: 6),
            ],
            for (final s in slots) _slot(s, no.isNotEmpty),
            const SizedBox(height: 14),
            Text('Сүүлийн 2 цагт бүртгэсэн бол сануулахгүй. Шөнө ${pad2(remindTo + 1)}:00–${pad2(remindFrom)}:00 цагт сануулга явуулахгүй.', style: Z.ui(size: 12.5, color: Z.muted, height: 1.5)),
          ]);
        },
      );

  Widget _note(String t) => Container(
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Z.blueSoft, borderRadius: BorderRadius.circular(18)),
        child: Text(t, style: Z.ui(size: 13, weight: FontWeight.w600, color: Z.pine, height: 1.45)),
      );

  Widget _slot(String s, bool off) {
    final k = s.substring(0, 4), yes = on(s), t = times[s]!, h = int.parse(t.substring(0, 2)), m = int.parse(t.substring(3));
    void pick(int hh, int mm) => setState(() => times[s] = '${pad2(hh)}:${pad2(mm)}');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
        decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(22)),
        child: Row(children: [
          HealthGlass(k, size: 40, on: Z.card),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(remindSlots[s]!.$1, style: Z.ui(size: 13.5, weight: FontWeight.w700, color: Z.pine, height: 1.25)),
              const SizedBox(height: 5),
              Semantics(
                button: true,
                label: 'Цаг $t, солих',
                excludeSemantics: true,
                child: Press(
                  onTap: () => toggleWheels(s),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(11, 6, 8, 6),
                    decoration: BoxDecoration(color: Z.mint, borderRadius: BorderRadius.circular(13)),
                    child: FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(t, style: Z.ui(size: 16, weight: FontWeight.w800, color: yes ? Z.ink : Z.muted, height: 1.2)),
                      const SizedBox(width: 5),
                      AnimatedRotation(turns: open == s ? .5 : 0, duration: const Duration(milliseconds: 380), curve: Z.spring, child: Ico('chev', size: 15, color: Z.muted)),
                    ])),
                  ),
                ),
              ),
            ]),
          ),
          const SizedBox(width: 8),
          Semantics(label: remindSlots[s]!.$1, child: ZSwitch(value: yes, onChanged: busy || (off && !yes) ? null : (v) => flip(s, v))),
        ]),
      ),
      WheelPanel(
        open: open == s,
        sep: ':',
        wheels: [
          WheelSpec(count: remindTo - remindFrom + 1, index: h - remindFrom, loop: false, label: (i) => pad2(i + remindFrom), onPick: (i) => pick(i + remindFrom, int.parse(times[s]!.substring(3)))),
          WheelSpec(count: 12, index: (m ~/ 5).clamp(0, 11), label: (i) => pad2(i * 5), onPick: (i) => pick(int.parse(times[s]!.substring(0, 2)), i * 5)),
        ],
        onDone: () => toggleWheels(s),
      ),
    ]);
  }
}
