import 'dart:math';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../icons.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'share.dart';

/* ---------- a chat between two friends' pets (supabase/chat.sql) ---------- */
void openChat(String thread) {
  if (sheetMode == 'chat' && st.chatOpen == thread) return; // already in front (its notification was tapped)
  if (st.chatPair(thread) == null) return toast('Энэ чат хаагдсан байна.');
  openSheet('chat', (_) => ListenableBuilder(listenable: st, builder: (_, _) => _Chat(thread)));
}

/// from a notification: the friendship may be newer than what this phone knows
Future<void> showChat(String thread) async {
  st.pendingChat = null;
  if (st.chatPair(thread) == null) await st.loadFriends().catchError((_) => false);
  final p = st.chatPair(thread);
  if (p != null) st.cur = p.my.id;
  openChat(thread);
}

const _hellos = ['Сайн уу! 🐾', 'Салхинд гарах уу? 🌳', 'Хамт тоглох уу? 🎾', 'Юу хийж байна? 👀', 'Чамайг санаж байна 💙', 'Баярлалаа! 🤗'];

class _Chat extends StatefulWidget {
  const _Chat(this.thread);
  final String thread;
  @override
  State<_Chat> createState() => _ChatState();
}

class _ChatState extends State<_Chat> {
  final ctl = TextEditingController(), focus = FocusNode();
  bool failed = false, older = false;
  bool? hellos; // the ready-made greetings: open by themselves in an empty chat

  @override
  void initState() {
    super.initState();
    st.chatOpen = widget.thread;
    // on a computer Enter sends and Shift+Enter starts a new line; on a phone Enter is a new line
    focus.onKeyEvent = (_, e) {
      final phone = defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;
      if (phone || e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.enter || HardwareKeyboard.instance.isShiftPressed || ctl.value.composing.isValid) return KeyEventResult.ignored;
      send();
      return KeyEventResult.handled;
    };
    WidgetsBinding.instance.addPostFrameCallback((_) => load());
  }

  @override
  void dispose() {
    if (st.chatOpen == widget.thread) st.chatOpen = null;
    ctl.dispose();
    focus.dispose();
    super.dispose();
  }

  Future<void> load() async {
    if (failed) setState(() => failed = false);
    final ok = await st.loadChat(widget.thread);
    if (mounted && !ok) setState(() => failed = true);
  }

  Future<void> loadOlder() async {
    if (older || st.chatDone.contains(widget.thread)) return;
    older = true;
    await st.loadChat(widget.thread, older: true);
    older = false;
  }

  void send([String? text]) {
    final t = (text ?? ctl.text).trim();
    if (t.isEmpty) return;
    if (text == null) ctl.clear();
    setState(() => hellos = false);
    st.sendChat(widget.thread, t);
  }

  @override
  Widget build(BuildContext context) {
    final p = st.chatPair(widget.thread);
    if (p == null) {
      return const SheetBody(title: 'Чат', children: [EmptyNote(icon: 'chat', title: 'Энэ чат хаагдсан', text: 'Та хоёр найз биш болсон тул мессежүүд устсан.')]);
    }
    final msgs = st.chatMsgs[widget.thread], f = p.other;
    final showHellos = hellos ?? (msgs != null && msgs.isEmpty);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
        child: Row(children: [
          Expanded(
            child: Semantics(
              button: true,
              label: '${f.n}-ийн карт',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => openFriendCloud(widget.thread, onBack: () => openChat(widget.thread)),
                child: Row(children: [
                  Container(
                    decoration: BoxDecoration(color: Z.card, shape: BoxShape.circle, border: Border.all(color: Z.card, width: 2), boxShadow: Z.soft()),
                    child: PetPic(photo: f.ph, k: f.k, size: 44),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(f.n, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.h(size: 18)),
                      Text([if (f.o.isNotEmpty) f.o, '${p.my.name}-ийн найз'].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 12, weight: FontWeight.w600, color: Z.muted)),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
          const SizedBox(width: 8),
          CircleBtn(icon: 'menu', size: 42, label: 'Найзын цэс', onTap: () => openFriendCloud(widget.thread, onBack: () => openChat(widget.thread))),
          const SizedBox(width: 8),
          CircleBtn(icon: 'close', size: 42, label: 'Хаах', onTap: closeSheet),
        ]),
      ),
      Container(height: 1, color: Z.line),
      Expanded(
        child: msgs == null
            ? Center(
                child: failed
                    ? Column(mainAxisSize: MainAxisSize.min, children: [
                        Text('Мессежийг ачаалж чадсангүй.', style: Z.ui(size: 14, color: Z.muted)),
                        const SizedBox(height: 12),
                        SizedBox(width: 200, child: ZButton('Дахин оролдох', kind: BtnKind.ghost, height: 46, onTap: load)),
                      ])
                    : Spinner(color: Z.pine, size: 28),
              )
            : msgs.isEmpty
                ? Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        SizedBox(
                          width: 112, height: 72,
                          child: Stack(children: [
                            Positioned(left: 0, child: _ring(PetPic(photo: p.my.photo, k: p.my.k, size: 64))),
                            Positioned(right: 0, child: _ring(PetPic(photo: f.ph, k: f.k, size: 64))),
                          ]),
                        ),
                        const SizedBox(height: 14),
                        Text('${p.my.name} ба ${f.n}', textAlign: TextAlign.center, style: Z.h(size: 18)),
                        const SizedBox(height: 4),
                        Text('Эхний мессежээ бичээрэй. Чат бусад хэрэглэгчдэд харагдахгүй.', textAlign: TextAlign.center, style: Z.ui(size: 13.5, color: Z.muted, height: 1.45)),
                      ]),
                    ),
                  )
                : NotificationListener<ScrollNotification>(
                    onNotification: (n) {
                      if (n.metrics.pixels > n.metrics.maxScrollExtent - 240) loadOlder();
                      return false;
                    },
                    child: ListView.builder(
                      reverse: true,
                      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                      itemCount: msgs.length,
                      itemBuilder: (_, i) => _row(msgs, i, p.my.id),
                    ),
                  ),
      ),
      AnimatedSize(
        duration: const Duration(milliseconds: 300),
        curve: Z.ease,
        alignment: Alignment.bottomCenter,
        child: showHellos
            ? SizedBox(
                height: 48,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  itemCount: _hellos.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => Press(
                    onTap: () => send(_hellos[i]),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: Z.blueSoft, borderRadius: BorderRadius.circular(20)),
                      child: Text(_hellos[i], style: Z.ui(size: 13.5, weight: FontWeight.w700, color: Z.pine)),
                    ),
                  ),
                ),
              )
            : const SizedBox(width: double.infinity),
      ),
      Padding(
        padding: EdgeInsets.fromLTRB(16, 6, 16, 12 + (MediaQuery.viewInsetsOf(context).bottom > 0 ? 0 : MediaQuery.paddingOf(context).bottom)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          CircleBtn(icon: 'pawF', size: 48, label: 'Бэлэн мэндчилгээ', onTap: () => setState(() => hellos = !showHellos)),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: ctl,
              focusNode: focus,
              minLines: 1,
              maxLines: 5,
              maxLength: 1000,
              buildCounter: (_, {required currentLength, required isFocused, maxLength}) => currentLength < 900 ? null : Text('$currentLength/1000', style: Z.ui(size: 11, color: Z.muted)),
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              textCapitalization: TextCapitalization.sentences,
              style: Z.ui(size: 15, height: 1.35),
              decoration: InputDecoration(
                hintText: 'Мессеж бичих…',
                hintStyle: Z.ui(size: 15, color: Z.muted),
                filled: true,
                fillColor: Z.card,
                isDense: true,
                visualDensity: VisualDensity.standard, // as tall as its buttons on computers too
                contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide(color: Z.line)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide(color: Z.pine, width: 1.5)),
              ),
            ),
          ),
          const SizedBox(width: 8),
          ValueListenableBuilder(
            valueListenable: ctl,
            builder: (_, v, _) {
              final on = v.text.trim().isNotEmpty;
              return Semantics(
                button: true,
                enabled: on,
                label: 'Илгээх',
                child: Press(
                  onTap: on ? send : null,
                  scale: .9,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 48, height: 48,
                    decoration: BoxDecoration(color: on ? Z.lime : Z.pine.withValues(alpha: .08), shape: BoxShape.circle),
                    alignment: Alignment.center,
                    child: Ico('send', size: 22, color: on ? Z.navy : Z.muted),
                  ),
                ),
              );
            },
          ),
        ]),
      ),
    ]);
  }

  Widget _ring(Widget pic) => Container(decoration: BoxDecoration(color: Z.card, shape: BoxShape.circle, border: Border.all(color: Z.card, width: 4), boxShadow: Z.soft(.1)), child: pic);

  /// one message ([msgs] runs from the newest), with the day above the first one of each day
  Widget _row(List<ChatMsg> msgs, int i, String myPet) {
    final m = msgs[i], prev = i + 1 < msgs.length ? msgs[i + 1] : null, next = i > 0 ? msgs[i - 1] : null;
    final at = DateTime.fromMillisecondsSinceEpoch(m.time), day = ymd(at);
    final newDay = prev == null ? st.chatDone.contains(widget.thread) : ymd(DateTime.fromMillisecondsSinceEpoch(prev.time)) != day;
    final last = next == null || next.pet != m.pet || next.time - m.time > 10 * 60000 || ymd(DateTime.fromMillisecondsSinceEpoch(next.time)) != day; // of a run by the same pet
    final mine = m.pet == myPet;
    final time = '${pad2(at.hour)}:${pad2(at.minute)}';
    final newestMine = mine && !msgs.take(i).any((x) => x.pet == myPet && !x.deleted && x.state == 'ok') && !m.deleted;
    final foot = switch (m.state) {
      'sending' => 'Илгээж байна…',
      'failed' => 'Илгээгдээгүй · Дарж дахин илгээх',
      _ => newestMine && m.read ? '$time · Уншсан' : time,
    };
    return Column(key: ValueKey(m.id), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (newDay)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(day == todayStr() ? 'Өнөөдөр' : day == addDays(todayStr(), -1) ? 'Өчигдөр' : prettyDate(day), textAlign: TextAlign.center, style: Z.ui(size: 11.5, weight: FontWeight.w700, color: Z.muted)),
        ),
      Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: min(440.0, MediaQuery.sizeOf(context).width * .76)),
          child: Column(crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
            GestureDetector(
              onTap: m.state == 'failed' ? () => st.sendChat(m.thread, m.text, again: m) : null,
              onLongPressStart: m.deleted ? null : (d) => _menu(m, mine, d.globalPosition),
              onSecondaryTapDown: m.deleted ? null : (d) => _menu(m, mine, d.globalPosition),
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: m.state == 'sending' ? .6 : 1,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  decoration: BoxDecoration(
                    color: m.deleted ? Colors.transparent : (mine ? Z.lime : Z.card),
                    border: m.deleted ? Border.all(color: Z.line) : (m.state == 'failed' ? Border.all(color: Z.danger, width: 1.5) : null),
                    borderRadius: BorderRadius.circular(20).copyWith(bottomRight: mine && last ? const Radius.circular(6) : null, bottomLeft: !mine && last ? const Radius.circular(6) : null),
                  ),
                  child: Text(m.deleted ? 'Устгасан мессеж' : m.text, style: Z.ui(size: m.deleted ? 13.5 : 15, color: m.deleted ? Z.muted : (mine ? Z.navy : Z.ink), height: 1.4)),
                ),
              ),
            ),
            if (last || m.state != 'ok') Padding(padding: const EdgeInsets.fromLTRB(6, 3, 6, 0), child: Text(foot, style: Z.ui(size: 11, weight: FontWeight.w600, color: m.state == 'failed' ? Z.danger : Z.muted))),
            SizedBox(height: last ? 10 : 3),
          ]),
        ),
      ),
    ]);
  }

  /// long press (or right click) on a message
  Future<void> _menu(ChatMsg m, bool mine, Offset at) async {
    HapticFeedback.selectionClick();
    PopupMenuItem<String> item(String v, String icon, String text, Color c) => PopupMenuItem(value: v, height: 46, child: Row(children: [Ico(icon, size: 19, color: c), const SizedBox(width: 12), Text(text, style: Z.ui(size: 14, weight: FontWeight.w700, color: c))]));
    final size = MediaQuery.sizeOf(context);
    final v = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(at.dx, at.dy, size.width - at.dx, size.height - at.dy),
      color: Z.card,
      elevation: 8,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      items: [
        item('copy', 'copy', 'Хуулах', Z.pine),
        if (mine) item('drop', 'close', m.state == 'ok' ? 'Хоёр талаас устгах' : 'Устгах', Z.danger),
      ],
    );
    if (v == 'copy') toast(await copyText(m.text) ? 'Хуулагдлаа.' : 'Хуулж чадсангүй.');
    if (v == 'drop') st.dropChatMsg(m);
  }
}

/* ---------- block ---------- */
void openBlock(String thread) {
  final p = st.chatPair(thread);
  if (p == null) return;
  final who = p.other.o.isEmpty ? '${p.other.n}-ийн эзэн' : '${p.other.o} (${p.other.n})';
  openSheet('block', (_) => SheetBody(title: 'Блоклох', onBack: () => openFriendCloud(thread, onBack: () => openChat(thread)), children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(20)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(who, style: Z.ui(size: 15, weight: FontWeight.w800, color: Z.pine)),
            const SizedBox(height: 6),
            for (final t in ['Та хоёрын бүх амьтад найзаас хасагдана', 'Чат хоёр талаасаа бүрмөсөн устна', 'Танд дахин найзын хүсэлт илгээж чадахгүй', 'Блоклосныг тань түүнд мэдэгдэхгүй'])
              Padding(padding: const EdgeInsets.only(top: 4), child: Text('•  $t', style: Z.ui(size: 13.5, color: Z.ink, height: 1.4))),
          ]),
        ),
        const SizedBox(height: 12),
        Text('Зохисгүй зүйл бичсэн бол эхлээд гомдол мэдүүлээрэй. Блоклосны дараа чат устдаг.', style: Z.ui(size: 12.5, color: Z.muted, height: 1.45)),
        const SizedBox(height: 14),
        SureButton(
          text: 'Блоклох',
          sureText: 'Дахин дарж блоклоно',
          onSure: () async {
            if (await st.blockFriend(thread)) {
              closeSheet();
              toast('Блоклолоо. Профайл → «Блоклосон хүмүүс»-ээс буцааж болно.');
            }
          },
        ),
      ]));
}

void openBlocks() => openSheet('blocks', (_) => const _Blocks());

class _Blocks extends StatefulWidget {
  const _Blocks();
  @override
  State<_Blocks> createState() => _BlocksState();
}

class _BlocksState extends State<_Blocks> {
  List<Map<String, dynamic>>? rows;
  bool failed = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final r = await st.loadBlocks();
    if (mounted) {
      setState(() {
        rows = r;
        failed = r == null;
      });
    }
  }

  @override
  Widget build(BuildContext context) => SheetBody(title: 'Блоклосон хүмүүс', children: [
        if (failed)
          const EmptyNote(icon: 'block', title: 'Ачаалж чадсангүй', text: 'Интернэт холболтоо шалгаад дахин нээнэ үү.')
        else if (rows == null)
          Padding(padding: const EdgeInsets.symmetric(vertical: 30), child: Center(child: Spinner(color: Z.pine, size: 28)))
        else if (rows!.isEmpty)
          const EmptyNote(icon: 'block', title: 'Блоклосон хүн алга', text: 'Найзынхаа картаас «Блоклох»-ыг дарж болно.')
        else
          for (final r in rows!)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
              decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(18)),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text((r['owner_name'] ?? '').toString(), style: Z.ui(size: 14.5, weight: FontWeight.w800, color: Z.pine)),
                    Text('${r['pet_name']}-ийн эзэн', style: Z.ui(size: 12.5, color: Z.muted)),
                  ]),
                ),
                SizedBox(
                  width: 124,
                  child: ZButton('Буцаах', kind: BtnKind.ghost, height: 42, onTap: () async {
                    final ok = await st.unblock(r['id'].toString());
                    toast(ok ? 'Блокоос гаргалаа. Дахин найз болохын тулд хүсэлт илгээнэ үү.' : 'Буцааж чадсангүй. Дахин оролдоно уу.');
                    if (ok) load();
                  }),
                ),
              ]),
            ),
      ]);
}

/* ---------- report ---------- */
void openReport(String thread) {
  if (st.chatPair(thread) != null) openSheet('report', (_) => _Report(thread));
}

class _Report extends StatefulWidget {
  const _Report(this.thread);
  final String thread;
  @override
  State<_Report> createState() => _ReportState();
}

class _ReportState extends State<_Report> {
  static const reasons = [('rude', 'Доромжлол, заналхийлэл'), ('spam', 'Спам, сурталчилгаа'), ('fraud', 'Луйвар'), ('sexual', 'Бэлгийн агуулга'), ('other', 'Бусад')];
  final note = TextEditingController();
  late final pair = st.chatPair(widget.thread);
  String reason = '';
  bool block = true, busy = false;

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SheetBody(title: 'Гомдол мэдүүлэх', onBack: () => openFriendCloud(widget.thread, onBack: () => openChat(widget.thread)), children: [
        Text('${pair?.other.n ?? ''}-ийн эзэн юу хийсэн бэ?', style: Z.ui(size: 14, weight: FontWeight.w600, color: Z.muted)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final (k, t) in reasons) Opt(label: t, on: reason == k, onTap: () => setState(() => reason = k))]),
        const SizedBox(height: 16),
        ZField(label: 'Нэмэлт тайлбар (заавал биш)', controller: note, lines: 3, maxLength: 500, caps: TextCapitalization.sentences),
        const SizedBox(height: 12),
        SwitchRow(icon: const Ico('block', size: 20), title: 'Мөн блоклох', sub: block ? 'Найзаас хасаж, чатыг устгана' : 'Найз хэвээр үлдэнэ', value: block, onChanged: (v) => setState(() => block = v)),
        const SizedBox(height: 12),
        Text('Гомдолтой хамт энэ чатын сүүлийн 30 мессежийг Zoomies-ийн админ үзнэ. Гомдол гаргасныг тань нөгөө талд мэдэгдэхгүй.', style: Z.ui(size: 12.5, color: Z.muted, height: 1.45)),
        const SizedBox(height: 16),
        ZButton('Илгээх', icon: 'flag', busy: busy, onTap: reason.isEmpty ? null : () async {
          setState(() => busy = true);
          if (await st.reportFriend(widget.thread, reason, note.text.trim(), block)) {
            closeSheet();
            toast(block ? 'Гомдлыг илгээж, блоклолоо. Бид шалгана.' : 'Гомдлыг илгээлээ. Бид шалгана.');
          } else if (mounted) {
            setState(() => busy = false);
          }
        }),
      ]);
}
