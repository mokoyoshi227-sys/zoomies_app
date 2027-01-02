import 'package:material_ui/material_ui.dart';

import '../call.dart';
import '../icons.dart';
import '../platform/platform.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/common.dart';

/* ---------- Android: what must still be allowed before a call can fill the screen (Push.kt, callNeeds) ---------- */
const _shown = 'zoomies.callAllow';

void openCallAllow() => openSheet('callAllow', (_) => ListenableBuilder(listenable: st, builder: (_, _) => CallAllow(callNeeds())));

/// once, and only to somebody who can be called: they get calls and have a friend here
void offerCallAllow() {
  if (!st.hasPlus || st.push != 'on' || callNeeds().isEmpty || !st.convoList().any((c) => !c.group)) return;
  if (st.screen != 'app' || sheetOpen || calls.busy || calls.finding || st.prefs.getBool(_shown) == true) return;
  st.prefs.setBool(_shown, true);
  openCallAllow();
}

class CallAllow extends StatelessWidget {
  const CallAllow(this.needs, {super.key});
  final List<String> needs;

  @override
  Widget build(BuildContext context) => SheetBody(title: 'Дуудлагын дэлгэц', children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
          child: Text(
            needs.isEmpty ? 'Бүгд бэлэн. Утас түгжээтэй ч, өөр апп нээлттэй ч дуудлага бүтэн дэлгэцээр гарна.' : 'Утас түгжээтэй эсвэл өөр апп нээлттэй үед дуудлагыг бүтэн дэлгэцээр харуулахын тулд доорхыг зөвшөөрнө үү.',
            style: Z.ui(size: 14, color: Z.muted, height: 1.45),
          ),
        ),
        for (final n in needs)
          switch (n) {
            'full' => _Need(n, 'lock', 'Түгжээтэй дэлгэц дээр', 'Нээгдэх хуудсан дээр бүтэн дэлгэцийн мэдэгдлийг (full screen notifications) асаана.'),
            'over' => _Need(n, 'phone', 'Өөр апп нээлттэй үед', 'Нээгдэх жагсаалтаас Zoomies-ийг сонгоод, бусад аппын дээр харуулахыг (display over other apps) асаана.'),
            _ => _Need(n, 'bell', 'Xiaomi утасны нэмэлт зөвшөөрөл', '«Show on Lock screen» болон «Open new windows while running in the background» гэсэн хоёрыг асаана.'),
          },
        const SizedBox(height: 12),
        ZButton(needs.isEmpty ? 'Болсон' : 'Дараа', onTap: closeSheet),
      ]);
}

class _Need extends StatelessWidget {
  const _Need(this.what, this.icon, this.title, this.sub);
  final String what, icon, title, sub;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Press(
          onTap: () => openCallSettings(what),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(20)),
            child: Row(children: [
              Container(width: 40, height: 40, decoration: BoxDecoration(color: const Color(0x33899DFE), borderRadius: BorderRadius.circular(13)), alignment: Alignment.center, child: Ico(icon, size: 20, color: Z.pine)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: Z.ui(size: 14.5, weight: FontWeight.w700, color: Z.pine)),
                  const SizedBox(height: 2),
                  Text(sub, style: Z.ui(size: 12.5, color: Z.muted, height: 1.4)),
                ]),
              ),
              const SizedBox(width: 10),
              Text('Нээх', style: Z.ui(size: 13.5, weight: FontWeight.w800, color: Z.pine)),
            ]),
          ),
        ),
      );
}
