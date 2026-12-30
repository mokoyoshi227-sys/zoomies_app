import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../call.dart';
import '../icons.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'chat.dart';
import 'share.dart';
import 'status.dart';

/* ---------- every chat: friends, groups and contacts (opened with the button next to dark mode) ---------- */

/// a page of the messenger slides in from the right, over the app
Route<T> chatRoute<T>(Widget child) => PageRouteBuilder<T>(
      transitionDuration: const Duration(milliseconds: 420),
      reverseTransitionDuration: const Duration(milliseconds: 280),
      pageBuilder: (_, _, _) => child,
      transitionsBuilder: (_, a, _, child) {
        final c = CurvedAnimation(parent: a, curve: Z.ease, reverseCurve: Curves.easeIn);
        return FadeTransition(opacity: c, child: SlideTransition(position: Tween(begin: const Offset(.18, 0), end: Offset.zero).animate(c), child: child));
      },
    );

void openChats() {
  if (st.chatList) return;
  navKey.currentState?.push(chatRoute(const ChatsPage()));
}

/// "09:38", "Өчигдөр", "5 сарын 26", "2025.05.26"
String chatTime(int t) {
  final d = DateTime.fromMillisecondsSinceEpoch(t), day = ymd(d);
  if (day == todayStr()) return '${pad2(d.hour)}:${pad2(d.minute)}';
  if (day == addDays(todayStr(), -1)) return 'Өчигдөр';
  return d.year == DateTime.now().year ? '${d.month} сарын ${d.day}' : prettyDate(day);
}

/// "Онлайн" or when they were last here
String seenText(String id) {
  if (st.isOnline(id)) return 'Онлайн';
  final t = st.seenAt(id);
  return t == 0 ? '' : ago(t);
}

/// the picture of a chat: the pet, or two pets of the group
class ConvoPic extends StatelessWidget {
  const ConvoPic(this.c, {super.key, this.size = 56});
  final Convo c;
  final double size;
  @override
  Widget build(BuildContext context) {
    if (!c.group) return Container(decoration: BoxDecoration(color: Z.blueSoft, shape: BoxShape.circle), child: PetPic(photo: c.other!.ph, k: c.other!.k, size: size));
    final others = c.grp!.now.where((p) => !p.me).map((p) => p.card).take(2).toList();
    if (others.length < 2) {
      return Container(width: size, height: size, decoration: BoxDecoration(color: Z.blueSoft, shape: BoxShape.circle), alignment: Alignment.center, child: Ico('users', size: size * .48, color: Z.chatInk));
    }
    final s = size * .68;
    Widget one(PetCard p) => Container(decoration: BoxDecoration(color: Z.blueSoft, shape: BoxShape.circle, border: Border.all(color: Z.dark ? Z.mint : Colors.white, width: 2)), child: PetPic(photo: p.ph, k: p.k, size: s - 4));
    return SizedBox(width: size, height: size, child: Stack(children: [Positioned(right: 0, top: 0, child: one(others[0])), Positioned(left: 0, bottom: 0, child: one(others[1]))]));
  }
}

/// a round button drawn as a thin outline
class LineBtn extends StatelessWidget {
  const LineBtn({super.key, required this.icon, required this.label, required this.onTap, this.size = 46});
  final String icon, label;
  final VoidCallback onTap;
  final double size;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: Press(
          onTap: onTap,
          scale: .9,
          child: Container(
            width: size, height: size,
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Z.dark ? Z.pine.withValues(alpha: .45) : Z.navy, width: 1.2)),
            alignment: Alignment.center,
            child: Ico(icon, size: size * .46, color: Z.chatInk),
          ),
        ),
      );
}

PopupMenuItem<String> menuItem(String v, String icon, String text, [Color? c]) => PopupMenuItem(value: v, height: 48, child: Row(children: [Ico(icon, size: 19, color: c ?? Z.pine), const SizedBox(width: 12), Flexible(child: Text(text, style: Z.ui(size: 14, weight: FontWeight.w700, color: c ?? Z.pine)))]));

Future<String?> chatMenu(BuildContext context, Offset at, List<PopupMenuEntry<String>> items) {
  final s = MediaQuery.sizeOf(context);
  return showMenu<String>(
    context: context,
    position: RelativeRect.fromLTRB(at.dx, at.dy, s.width - at.dx, s.height - at.dy),
    color: Z.card,
    elevation: 10,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    items: items,
  );
}

class ChatsPage extends StatefulWidget {
  const ChatsPage({super.key});
  @override
  State<ChatsPage> createState() => _ChatsPageState();
}

class _ChatsPageState extends State<ChatsPage> {
  String tab = 'all';
  bool searching = false;
  final q = TextEditingController(), qf = FocusNode();
  final dots = GlobalKey();
  Timer? clock;

  @override
  void initState() {
    super.initState();
    st.chatList = true;
    st.loadChats();
    clock = Timer.periodic(const Duration(seconds: 30), (_) => mounted ? setState(() {}) : null); // "online" fades by itself
  }

  @override
  void dispose() {
    st.chatList = false;
    clock?.cancel();
    q.dispose();
    qf.dispose();
    super.dispose();
  }

  void find(bool on) {
    setState(() {
      searching = on;
      q.clear();
    });
    if (on) qf.requestFocus();
  }

  Future<void> more() async {
    final box = dots.currentContext!.findRenderObject() as RenderBox, at = box.localToGlobal(Offset(box.size.width, box.size.height + 6));
    final v = await chatMenu(context, at, [
      if (st.hasPlus) menuItem('group', 'users', 'Шинэ бүлэг'),
      if (st.hasPlus) menuItem('status', 'ring', 'Төлөв'),
      menuItem('read', 'check', 'Бүгдийг уншсан болгох'),
      menuItem('friend', 'plus', 'Найз нэмэх'),
      menuItem('blocks', 'block', 'Блоклосон хүмүүс'),
    ]);
    switch (v) {
      case 'group':
        openNewGroup();
      case 'status':
        openStatuses();
      case 'read':
        st.markAllRead();
      case 'friend':
        addFriend();
      case 'blocks':
        openBlocks();
    }
  }

  void addFriend() {
    final p = st.curPet;
    if (p != null) openShare(p);
  }

  Future<void> hold(Convo c, Offset at) async {
    HapticFeedback.selectionClick();
    final pin = st.isPinned(c.id), mute = st.isMuted(c.id);
    final v = await chatMenu(context, at, [
      if (st.hasPlus) menuItem('pin', 'thumbtack', pin ? 'Дээд талаас болих' : 'Дээд талд тогтоох'),
      if (st.hasPlus) menuItem('mute', mute ? 'bell' : 'mute', mute ? 'Дууг нь нээх' : 'Дууг нь хаах'),
      if (st.chatUnread.containsKey(c.id)) menuItem('read', 'check', 'Уншсан болгох'),
      menuItem('info', c.group ? 'users' : 'user', c.group ? 'Бүлгийн мэдээлэл' : 'Найзын карт'),
    ]);
    switch (v) {
      case 'pin':
        st.setPref(c.id, pinned: !pin);
      case 'mute':
        await st.setPref(c.id, muted: !mute);
      case 'read':
        st.markChatRead(c.id);
      case 'info':
        c.group ? openGroup(c.id) : openFriendCloud(c.id);
    }
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: (Z.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(statusBarColor: Colors.transparent),
        child: Scaffold(
          backgroundColor: Z.dark ? Z.mint : Colors.white,
          resizeToAvoidBottomInset: false,
          body: ListenableBuilder(
            listenable: st,
            builder: (context, _) => Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: page(context))),
          ),
        ),
      );

  Widget page(BuildContext context) {
    final pad = MediaQuery.paddingOf(context), all = st.convoList();
    final word = q.text.trim().toLowerCase();
    bool hit(Convo c) => [c.name, c.myName, c.other?.o ?? '', for (final p in c.grp?.people ?? const []) p.card.n, (st.convos[c.id]?['last_body'] ?? '').toString()].any((s) => s.toLowerCase().contains(word));
    final list = searching
        ? (word.isEmpty ? all : all.where(hit).toList())
        : switch (tab) {
            'groups' => all.where((c) => c.group).toList(),
            'people' => all.where((c) => !c.group).toList()..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
            // a friend nobody has written to yet waits in the contacts
            _ => all.where((c) => c.group || st.lastAt(c.id) > 0 || (st.chatMsgs[c.id] ?? []).isNotEmpty).toList(),
          };
    final people = tab == 'people' && !searching;
    return Stack(children: [
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: EdgeInsets.fromLTRB(10, pad.top + 14, 22, 0),
          child: SizedBox(
            height: 58,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              child: searching
                  ? Row(key: const ValueKey('find'), children: [
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: q,
                          focusNode: qf,
                          onChanged: (_) => setState(() {}),
                          style: Z.ui(size: 15.5, weight: FontWeight.w600),
                          decoration: InputDecoration(
                            hintText: 'Нэр эсвэл мессеж хайх',
                            hintStyle: Z.ui(size: 15, color: Z.muted),
                            filled: true,
                            fillColor: track,
                            isDense: true,
                            prefixIcon: Padding(padding: const EdgeInsets.only(left: 16, right: 8), child: Ico('search', size: 20, color: Z.chatInk)),
                            prefixIconConstraints: const BoxConstraints(minHeight: 46),
                            contentPadding: const EdgeInsets.symmetric(vertical: 14),
                            visualDensity: VisualDensity.standard,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      LineBtn(icon: 'close', label: 'Хайлтыг хаах', onTap: () => find(false)),
                    ])
                  : Row(key: const ValueKey('head'), children: [
                      Semantics(
                        button: true,
                        label: 'Буцах',
                        child: Press(onTap: () => Navigator.of(context).maybePop(), child: SizedBox(width: 40, height: 46, child: Center(child: Ico('left', size: 23, color: Z.pine)))),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Сайн уу,', style: Z.ui(size: 13.5, weight: FontWeight.w600, color: Z.muted)),
                          Text((st.user?.name ?? '').split(' ').first, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 23, weight: FontWeight.w800, spacing: -.6, height: 1.2)),
                        ]),
                      ),
                      LineBtn(icon: 'search', label: 'Хайх', onTap: () => find(true)),
                      const SizedBox(width: 8),
                      LineBtn(key: dots, icon: 'dots', label: 'Цэс', onTap: more),
                    ]),
            ),
          ),
        ),
        if (!searching) Padding(padding: const EdgeInsets.fromLTRB(22, 22, 22, 0), child: tabs()),
        const SizedBox(height: 14),
        Expanded(
          child: RefreshIndicator(
            color: Z.chatInk,
            onRefresh: () async {
              await st.loadFriends().catchError((_) => false);
              await st.loadChats();
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.fromLTRB(0, 0, 0, 110 + pad.bottom + MediaQuery.viewInsetsOf(context).bottom),
              children: [
                if (list.isEmpty) empty(),
                for (final c in list) KeyedSubtree(key: ValueKey(c.id), child: people ? person(c) : row(c)),
                if (people && list.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(22, 18, 22, 0), child: ZButton('Найз нэмэх', icon: 'plus', kind: BtnKind.ghost, onTap: addFriend)),
                if (tab == 'groups' && !searching && list.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(22, 18, 22, 0), child: ZButton('Шинэ бүлэг', icon: 'users', kind: BtnKind.ghost, onTap: openNewGroup)),
              ],
            ),
          ),
        ),
      ]),
      if (st.hasPlus && !searching)
        Positioned(
          right: 22, bottom: 22 + pad.bottom,
          child: Semantics(
            button: true,
            label: 'Төлөв',
            child: Press(
              onTap: openStatuses,
              scale: .9,
              child: Stack(clipBehavior: Clip.none, children: [
                Container(
                  width: 62, height: 62,
                  decoration: BoxDecoration(color: Z.chatFill, shape: BoxShape.circle, boxShadow: [BoxShadow(color: Z.chatFill.withValues(alpha: .35), blurRadius: 18, offset: const Offset(0, 8))]),
                  alignment: Alignment.center,
                  child: const Ico('ring', size: 31, color: Colors.white),
                ),
                if (st.statuses.any((s) => !s.seen)) Positioned(right: 3, top: 3, child: Container(width: 14, height: 14, decoration: BoxDecoration(color: Z.lime, shape: BoxShape.circle, border: Border.all(color: Z.dark ? Z.mint : Colors.white, width: 2)))),
              ]),
            ),
          ),
        ),
    ]);
  }

  Color get track => Z.dark ? Z.card : const Color(0xFFF1F1F4);

  Widget tabs() {
    final items = [('all', 'Бүх чат'), if (st.hasPlus) ('groups', 'Бүлэг'), ('people', 'Найзууд')];
    final i = max(0, items.indexWhere((e) => e.$1 == tab));
    return Container(
      height: 48,
      decoration: BoxDecoration(color: track, borderRadius: BorderRadius.circular(24)),
      child: LayoutBuilder(builder: (_, c) {
        final w = c.maxWidth / items.length;
        return Stack(children: [
          AnimatedPositioned(duration: const Duration(milliseconds: 420), curve: Z.ease, left: i * w, top: 0, bottom: 0, width: w, child: Container(decoration: BoxDecoration(color: Z.chatFill, borderRadius: BorderRadius.circular(24)))),
          Row(children: [
            for (final (k, (v, t)) in items.indexed)
              SizedBox(
                width: w,
                child: Semantics(
                  button: true,
                  selected: k == i,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => tab = v),
                    child: Center(child: AnimatedDefaultTextStyle(duration: const Duration(milliseconds: 250), style: Z.ui(size: 14, weight: FontWeight.w700, color: k == i ? Colors.white : Z.muted), child: Text(t))),
                  ),
                ),
              ),
          ]),
        ]);
      }),
    );
  }

  Widget empty() {
    final (icon, title, text, btn, go) = searching
        ? ('search', 'Олдсонгүй', 'Өөр үгээр хайж үзээрэй.', '', () {})
        : tab == 'groups'
            ? ('users', 'Бүлэг алга', 'Хэд хэдэн найзаа нэг чатад цуглуулаарай.', 'Шинэ бүлэг', openNewGroup)
            : tab == 'people' || st.convoList().isEmpty
                ? ('chat', 'Найз алга', 'Амьтныхаа кодыг найздаа өгөөд найз болсны дараа чатлаж, дуудлага хийж болно.', 'Найз нэмэх', addFriend)
                : ('chat', 'Чат алга', 'Найзаа сонгоод эхний мессежээ бичээрэй.', 'Найзууд', () => setState(() => tab = 'people'));
    return Padding(
      padding: const EdgeInsets.fromLTRB(36, 48, 36, 0),
      child: Column(children: [
        Container(width: 84, height: 84, decoration: BoxDecoration(color: Z.blueSoft, shape: BoxShape.circle), alignment: Alignment.center, child: Ico(icon, size: 38, color: Z.chatInk)),
        const SizedBox(height: 14),
        Text(title, style: Z.h(size: 18)),
        const SizedBox(height: 4),
        Text(text, textAlign: TextAlign.center, style: Z.ui(size: 13.5, color: Z.muted, height: 1.45)),
        if (btn.isNotEmpty) ...[const SizedBox(height: 18), SizedBox(width: 190, child: ZButton(btn, height: 48, onTap: go))],
      ]),
    );
  }

  Widget row(Convo c) {
    final r = st.convos[c.id], n = st.chatUnread[c.id] ?? 0, at = st.lastAt(c.id), typing = st.typing[c.id];
    return _Hold(
      onTap: () => openChat(c.id),
      onHold: (p) => hold(c, p),
      label: '${c.name}${n > 0 ? ', $n шинэ' : ''}',
      child: Row(children: [
        Stack(clipBehavior: Clip.none, children: [
          ConvoPic(c),
          if (!c.group && st.isOnline(c.id)) Positioned(right: 1, top: 1, child: OnlineDot(border: Z.dark ? Z.mint : Colors.white)),
        ]),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(child: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 15.5, weight: FontWeight.w800))),
              if (st.isPinned(c.id)) ...[const SizedBox(width: 8), Ico('thumbtack', size: 16, color: Z.chatInk)],
              if (st.isMuted(c.id)) ...[const SizedBox(width: 7), Ico('mute', size: 15, color: Z.muted)],
            ]),
            const SizedBox(height: 3),
            typing != null
                ? Text('${c.group ? st.petOf(c, typing.pet)?.n ?? '' : c.name} бичиж байна…', maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 13, weight: FontWeight.w600, color: Z.chatInk))
                : preview(c, r),
          ]),
        ),
        const SizedBox(width: 10),
        n > 0
            ? Container(
                constraints: const BoxConstraints(minWidth: 24),
                height: 24,
                padding: const EdgeInsets.symmetric(horizontal: 7),
                decoration: BoxDecoration(color: st.isMuted(c.id) ? Z.muted : Z.chatFill, borderRadius: BorderRadius.circular(12)),
                alignment: Alignment.center,
                child: Text(n > 99 ? '99+' : '$n', style: Z.ui(size: 11.5, weight: FontWeight.w800, color: Colors.white, height: 1)),
              )
            : Text(at == 0 ? '' : chatTime(at), style: Z.ui(size: 12, weight: FontWeight.w600, color: Z.muted)),
      ]),
    );
  }

  Widget preview(Convo c, Map<String, dynamic>? r) {
    final style = Z.ui(size: 13, weight: FontWeight.w500, color: Z.muted);
    if (r?['last_at'] == null) return Text(c.group ? '${c.grp!.now.length} гишүүн' : 'Мэндлээрэй 👋', maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
    final kind = (r!['last_kind'] ?? 'text').toString(), pet = (r['last_pet'] ?? '').toString(), mine = pet == c.my || st.profiles.any((p) => p.id == pet), body = (r['last_body'] ?? '').toString();
    final gone = r['last_deleted'] == true;
    final who = kind == 'note' ? '${mine ? 'Та' : st.petOf(c, pet)?.n ?? ''} ' : kind == 'call' ? '' : mine ? 'Та: ' : (c.group ? '${st.petOf(c, pet)?.n ?? ''}: ' : '');
    final icon = gone ? null : switch (kind) { 'voice' => 'mic', 'image' => 'image', 'video' => 'video', 'file' => 'file', 'call' => (r['last_media'] as Map?)?['video'] == true ? 'video' : 'call', _ => null };
    final text = gone ? 'Устгасан мессеж' : kind == 'sticker' ? '$body Стикер' : ChatMsg.lineOf(kind, body, r['last_media'] as Map?);
    return Row(children: [
      if (icon != null) ...[Ico(icon, size: 15, color: Z.chatInk), const SizedBox(width: 5)],
      Expanded(child: Text('$who${text.replaceAll('\n', ' ')}', maxLines: 1, overflow: TextOverflow.ellipsis, style: style)),
    ]);
  }

  /// a contact: tap to write, or call at once
  Widget person(Convo c) => _Hold(
        onTap: () => openChat(c.id),
        onHold: (p) => hold(c, p),
        label: c.name,
        child: Row(children: [
          Stack(clipBehavior: Clip.none, children: [ConvoPic(c), if (st.isOnline(c.id)) Positioned(right: 1, top: 1, child: OnlineDot(border: Z.dark ? Z.mint : Colors.white))]),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 15.5, weight: FontWeight.w800)),
              const SizedBox(height: 3),
              Text([if (c.other!.o.isNotEmpty) c.other!.o, '${c.myName}-ийн найз'].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 13, color: Z.muted)),
            ]),
          ),
          if (st.hasPlus)
            for (final (icon, v) in [('call', false), ('video', true)])
              Semantics(
                button: true,
                label: v ? 'Видео дуудлага' : 'Дуудлага',
                child: Press(onTap: () => calls.start(c, withVideo: v), child: SizedBox(width: 44, height: 46, child: Center(child: Ico(icon, size: 22, color: Z.chatInk)))),
              ),
        ]),
      );
}

/// the green dot of somebody who is here now
class OnlineDot extends StatelessWidget {
  const OnlineDot({super.key, required this.border, this.size = 14});
  final Color border;
  final double size;
  @override
  Widget build(BuildContext context) => Container(width: size, height: size, decoration: BoxDecoration(color: Z.online, shape: BoxShape.circle, border: Border.all(color: border, width: 2)));
}

/// a row that is tapped, or held (right-clicked) for more
class _Hold extends StatelessWidget {
  const _Hold({required this.child, required this.onTap, required this.onHold, required this.label});
  final Widget child;
  final VoidCallback onTap;
  final ValueChanged<Offset> onHold;
  final String label;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          onLongPressStart: (d) => onHold(d.globalPosition),
          onSecondaryTapDown: (d) => onHold(d.globalPosition),
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 11), child: child),
        ),
      );
}

/* ---------- groups ---------- */
void openNewGroup() {
  if (st.curPet == null) return;
  openSheet('group-new', (_) => const _PickFriends());
}

/// a new group, or more people for [grp]
class _PickFriends extends StatefulWidget {
  const _PickFriends({this.grp});
  final ChatGroup? grp;
  @override
  State<_PickFriends> createState() => _PickFriendsState();
}

class _PickFriendsState extends State<_PickFriends> {
  final name = TextEditingController();
  final on = <String>{};
  late String pet = st.curPet!.id;
  bool busy = false;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> go() async {
    final g = widget.grp;
    setState(() => busy = true);
    if (g != null) {
      if (await st.changeGroup(g.id, 'add', friends: on.toList())) return openGroup(g.id);
    } else {
      final id = await st.makeGroup(name.text.trim(), pet, on.toList());
      if (id != null) {
        closeSheet();
        return openChat(id);
      }
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.grp, inIt = {for (final p in g?.now ?? const []) p.card.id};
    final friends = st.convoList().where((c) => !c.group && !inIt.contains(c.other!.id)).toList();
    final ok = on.isNotEmpty && (g != null || name.text.trim().isNotEmpty);
    return SheetBody(title: g == null ? 'Шинэ бүлэг' : 'Гишүүн нэмэх', onBack: g == null ? null : () => openGroup(g.id), children: [
      if (friends.isEmpty)
        EmptyNote(icon: 'users', title: 'Нэмэх найз алга', text: g == null ? 'Эхлээд найз нэмээрэй.' : 'Таны бүх найз энэ бүлэгт байна.')
      else ...[
        if (g == null) ...[
          ZField(label: 'Бүлгийн нэр', controller: name, hint: 'Жишээ: Паркийн найзууд', maxLength: 60, caps: TextCapitalization.sentences, onChanged: (_) => setState(() {})),
          const SizedBox(height: 14),
          if (st.profiles.length > 1) ...[
            Text('Таны талаас', style: Z.lbl()),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [for (final p in st.profiles) Opt(label: p.name, on: pet == p.id, leading: PetPic(photo: p.photo, k: p.k, size: 28), onTap: () => setState(() => pet = p.id))]),
            const SizedBox(height: 16),
          ],
        ],
        Text('Найзууд', style: Z.lbl()),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(20)),
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(children: [
            for (final c in friends)
              Semantics(
                button: true,
                selected: on.contains(c.id),
                label: c.name,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => on.contains(c.id) ? on.remove(c.id) : on.add(c.id)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    child: Row(children: [
                      ConvoPic(c, size: 44),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 14.5, weight: FontWeight.w800)),
                          if (c.other!.o.isNotEmpty) Text(c.other!.o, style: Z.ui(size: 12.5, color: Z.muted)),
                        ]),
                      ),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        width: 26, height: 26,
                        decoration: BoxDecoration(color: on.contains(c.id) ? Z.chatFill : Colors.transparent, shape: BoxShape.circle, border: Border.all(color: on.contains(c.id) ? Z.chatFill : Z.muted, width: 1.6)),
                        alignment: Alignment.center,
                        child: on.contains(c.id) ? const Ico('check', size: 15, color: Colors.white) : null,
                      ),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 10),
        Text('Бүлгийн гишүүд бие биенийхээ амьтны нэр, зураг, эзний нэрийг харна.', style: Z.ui(size: 12.5, color: Z.muted, height: 1.45)),
        const SizedBox(height: 14),
        ZButton(g == null ? 'Үүсгэх' : 'Нэмэх', busy: busy, onTap: ok ? go : null),
      ],
    ]);
  }
}

void openGroup(String id) => openSheet('group', (_) => ListenableBuilder(listenable: st, builder: (_, _) => _GroupInfo(id)));

class _GroupInfo extends StatelessWidget {
  const _GroupInfo(this.id);
  final String id;
  @override
  Widget build(BuildContext context) {
    final g = st.groups.where((g) => g.id == id).firstOrNull;
    if (g == null) return const SheetBody(title: 'Бүлэг', children: [EmptyNote(icon: 'users', title: 'Энэ бүлэг алга болсон', text: 'Бүлгийг устгасан эсвэл та гарсан байна.')]);
    final mute = st.isMuted(id);
    return SheetBody(title: g.name, children: [
      Row(children: [
        if (g.admin) Expanded(child: ZButton('Нэмэх', icon: 'plus', height: 48, onTap: () => openSheet('group-add', (_) => _PickFriends(grp: g)))),
        if (g.admin) const SizedBox(width: 10),
        Expanded(child: ZButton(mute ? 'Дуу нээх' : 'Дуу хаах', icon: mute ? 'bell' : 'mute', height: 48, kind: BtnKind.ghost, onTap: () => st.setPref(id, muted: !mute))),
      ]),
      const SizedBox(height: 16),
      Text('${g.now.length} гишүүн', style: Z.lbl()),
      const SizedBox(height: 8),
      Container(
        decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(20)),
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(children: [
          for (final p in g.now)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 7, 6, 7),
              child: Row(children: [
                Container(decoration: BoxDecoration(color: Z.blueSoft, shape: BoxShape.circle), child: PetPic(photo: p.card.ph, k: p.card.k, size: 44)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p.card.n, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 14.5, weight: FontWeight.w800)),
                    Text([p.me ? 'Та' : p.card.o, if (p.admin) 'админ'].join(' · '), style: Z.ui(size: 12.5, color: Z.muted)),
                  ]),
                ),
                if (!p.me)
                  Builder(
                    builder: (ctx) => Semantics(
                      button: true,
                      label: '${p.card.n}: цэс',
                      child: Press(
                        onTap: () async {
                          final box = ctx.findRenderObject() as RenderBox;
                          final v = await chatMenu(ctx, box.localToGlobal(Offset(box.size.width, box.size.height)), [
                            menuItem('report', 'flag', 'Гомдол мэдүүлэх'),
                            menuItem('block', 'block', 'Блоклох'),
                            if (g.admin) menuItem('remove', 'close', 'Бүлгээс хасах', Z.danger),
                          ]);
                          if (v == 'report') openReport(id, pet: p.card.id);
                          if (v == 'block') openBlock(id, pet: p.card.id);
                          if (v == 'remove' && await st.changeGroup(id, 'remove', pet: p.card.id)) toast('${p.card.n}-г хаслаа.');
                        },
                        child: SizedBox(width: 44, height: 44, child: Center(child: Ico('dots', size: 20, color: Z.muted))),
                      ),
                    ),
                  ),
              ]),
            ),
        ]),
      ),
      const SizedBox(height: 14),
      if (g.admin) ...[
        ZButton('Нэрийг солих', icon: 'edit', kind: BtnKind.ghost, onTap: () => openSheet('group-name', (_) => _Rename(g))),
        const SizedBox(height: 10),
      ],
      SureButton(
        text: 'Бүлгээс гарах',
        sureText: 'Дахин дарж гарна',
        onSure: () async {
          if (await st.changeGroup(id, 'leave')) {
            closeSheet();
            closeChat(id);
            toast('Бүлгээс гарлаа.');
          }
        },
      ),
      if (g.admin) ...[
        const SizedBox(height: 10),
        SureButton(
          text: 'Бүлгийг устгах',
          sureText: 'Дахин дарж устгана',
          note: 'Бүх мессеж, файл бүх гишүүнээс бүрмөсөн устна.',
          onSure: () async {
            if (await st.changeGroup(id, 'delete')) {
              closeSheet();
              closeChat(id);
              toast('Бүлгийг устгалаа.');
            }
          },
        ),
      ],
    ]);
  }
}

class _Rename extends StatefulWidget {
  const _Rename(this.g);
  final ChatGroup g;
  @override
  State<_Rename> createState() => _RenameState();
}

class _RenameState extends State<_Rename> {
  late final name = TextEditingController(text: widget.g.name);
  bool busy = false;
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SheetBody(title: 'Бүлгийн нэр', onBack: () => openGroup(widget.g.id), children: [
        ZField(label: 'Нэр', controller: name, maxLength: 60, caps: TextCapitalization.sentences, onChanged: (_) => setState(() {})),
        const SizedBox(height: 16),
        ZButton('Хадгалах', busy: busy, onTap: name.text.trim().isEmpty ? null : () async {
          setState(() => busy = true);
          if (await st.changeGroup(widget.g.id, 'rename', name: name.text.trim())) return openGroup(widget.g.id);
          if (mounted) setState(() => busy = false);
        }),
      ]);
}
