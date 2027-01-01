import 'package:material_ui/material_ui.dart';

import '../icons.dart';
import '../theme.dart';
import '../util.dart';
import '../week.dart';
import 'common.dart';

/// a time of day on two wheels that open under it; with [closing], 00:00 means the end of the day ('24:00')
class TimePick extends StatelessWidget {
  const TimePick({super.key, required this.label, required this.value, required this.open, required this.onToggle, required this.onChanged, this.closing = false, this.bad = false});
  final String label, value;
  final bool open, closing, bad;
  final VoidCallback onToggle;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) {
    final p = value.split(':'), h = int.parse(p[0]) % 24, m = int.parse(p[1]);
    void set(int h, int m) {
      final v = '${pad2(h)}:${pad2(m)}';
      onChanged(closing && v == '00:00' ? '24:00' : v);
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.only(left: 2, bottom: 6), child: Text(label, style: Z.ui(size: 12, weight: FontWeight.w700, color: Z.muted))),
      PillButton(text: value, open: open, bad: bad, onTap: onToggle),
      WheelPanel(open: open, sep: ':', onDone: onToggle, wheels: [
        WheelSpec(count: 24, index: h, label: pad2, onPick: (i) => set(i, m)),
        WheelSpec(count: 12, index: m ~/ 5, label: (i) => pad2(i * 5), onPick: (i) => set(h, i * 5)),
      ]),
    ]);
  }
}

/// the seven days: each one on or off, and its hours under it when tapped
class WeekEditor extends StatefulWidget {
  const WeekEditor({super.key, required this.week, required this.onChanged});
  final Week week;
  final ValueChanged<Week> onChanged;
  @override
  State<WeekEditor> createState() => _WeekEditorState();
}

class _WeekEditorState extends State<WeekEditor> {
  int day = -1; // whose hours are open
  String wheel = '';
  final last = <int, (String, String)>{}; // each day's hours before it was switched off, given back when it is switched on again

  void put(int i, (String, String)? h) {
    if (widget.week[i] != null) last[i] = widget.week[i]!;
    widget.onChanged([for (var k = 0; k < 7; k++) k == i ? h : widget.week[k]]);
  }

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(24)),
        child: Column(children: [
          for (var i = 0; i < 7; i++) ...[
            if (i > 0) Container(height: 1, color: Z.mint),
            _row(i),
          ],
        ]),
      );

  Widget _row(int i) {
    final h = widget.week[i], open = day == i && h != null, bad = h != null && h.$1.compareTo(h.$2) >= 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: h == null
                ? null
                : () => setState(() {
                      day = open ? -1 : i;
                      wheel = '';
                    }),
            child: SizedBox(
              height: 54,
              child: Row(children: [
                Expanded(child: Text(dayLong[i], maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 14.5, weight: FontWeight.w700, color: h == null ? Z.muted : Z.pine))),
                Text(hoursText(h), style: Z.ui(size: 14, weight: FontWeight.w700, color: bad ? Z.danger : h == null ? Z.muted : Z.pine)),
                if (h != null) ...[
                  const SizedBox(width: 4),
                  AnimatedRotation(turns: open ? .5 : 0, duration: const Duration(milliseconds: 250), child: Ico('chev', size: 15, color: Z.muted)),
                ],
                const SizedBox(width: 12),
              ]),
            ),
          ),
        ),
        Semantics(
          label: dayLong[i],
          child: ZSwitch(value: h != null, onChanged: (on) {
            if (!on && day == i) day = -1;
            put(i, on ? last[i] ?? widget.week.nonNulls.firstOrNull ?? ('09:00', '18:00') : null);
          }),
        ),
      ]),
      AnimatedSize(
        duration: const Duration(milliseconds: 300),
        curve: Z.ease,
        alignment: Alignment.topCenter,
        child: !open
            ? const SizedBox(width: double.infinity)
            : Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Z.mint, borderRadius: BorderRadius.circular(18)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  TimePick(label: 'Нээх цаг', value: h.$1, open: wheel == 'o', bad: bad, onToggle: () => setState(() => wheel = wheel == 'o' ? '' : 'o'), onChanged: (v) => put(i, (v, h.$2))),
                  const SizedBox(height: 10),
                  TimePick(label: 'Хаах цаг (шөнө дунд бол 00:00)', value: h.$2, closing: true, open: wheel == 'c', bad: bad, onToggle: () => setState(() => wheel = wheel == 'c' ? '' : 'c'), onChanged: (v) => put(i, (h.$1, v))),
                  if (bad)
                    Padding(
                      padding: const EdgeInsets.only(top: 6, left: 2),
                      child: Text('Хаах цаг нээх цагаас хойш байх ёстой.', style: Z.ui(size: 12.5, weight: FontWeight.w600, color: Z.danger)),
                    ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextLink('', bold: 'Бүх ажлын өдөрт хэрэглэх', onTap: () {
                      last.clear();
                      widget.onChanged([for (final d in widget.week) d == null ? null : h]);
                      toast('Бүх ажлын өдөр ${hoursText(h)} боллоо.');
                    }),
                  ),
                ]),
              ),
      ),
    ]);
  }
}

/// days in a row to choose from; a closed one is grey and says so
class DayStrip extends StatelessWidget {
  const DayStrip({super.key, required this.days, required this.day, required this.onPick, this.closed});
  final List<String> days;
  final String day;
  final ValueChanged<String> onPick;
  final bool Function(DateTime)? closed;
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 84,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: days.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (_, i) {
            final p = parts(days[i]), x = DateTime(p[0], p[1], p[2]), on = days[i] == day, off = closed?.call(x) ?? false;
            return Press(
              scale: .93,
              onTap: () => off ? toast('${dayLong[x.weekday - 1]} гарагт амарна.') : on ? null : onPick(days[i]),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                width: 66,
                decoration: BoxDecoration(color: on ? Z.pine : off ? Z.card.withValues(alpha: .5) : Z.card, borderRadius: BorderRadius.circular(18)),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(days[i] == todayStr() ? 'Өнөөдөр' : days[i] == addDays(todayStr(), 1) ? 'Маргааш' : dayMn[x.weekday - 1], style: Z.ui(size: 10.5, weight: FontWeight.w700, color: on ? (Z.dark ? Z.navy : Z.lime) : Z.muted)),
                  Text('${x.day}', style: Z.ui(size: 22, weight: FontWeight.w800, color: on ? Z.onPine : off ? Z.muted : Z.pine, height: 1.15)),
                  Text(off ? 'амарна' : '${pad2(x.month)} сар', style: Z.ui(size: 10.5, color: on ? Z.onPine.withValues(alpha: .7) : Z.muted)),
                ]),
              ),
            );
          },
        ),
      );
}
