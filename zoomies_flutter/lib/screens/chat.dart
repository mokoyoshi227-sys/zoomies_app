import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../call.dart';
import '../chat_media.dart';
import '../feed.dart';
import '../icons.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import '../widgets/hold_button.dart';
import 'chats.dart';
import 'home.dart' show openViewer;
import 'share.dart';

/* ---------- one chat: with a friend or a group (supabase/chat.sql and chat_plus.sql) ---------- */
Route<void>? _room;

void openChat(String id) {
  if (_room?.isActive == true && st.chatOpen == id) return closeSheet(); // already there, under a sheet
  if (st.convo(id) == null) return toast('Энэ чат хаагдсан байна.');
  closeSheet();
  final nav = navKey.currentState;
  if (nav == null) return;
  if (_room?.isActive == true) nav.removeRoute(_room!); // one chat at a time
  nav.push(_room = chatRoute<void>(ChatPage(id)));
}

/// the chat ended (left, blocked, deleted): its page goes away
void closeChat(String id) {
  if (_room?.isActive == true && st.chatOpen == id) navKey.currentState?.removeRoute(_room!);
}

/// from a notification: the friendship or group may be newer than what this phone knows
Future<void> showChat(String id) async {
  st.pendingChat = null;
  if (st.convo(id) == null) {
    await st.loadFriends().catchError((_) => false);
    await st.loadChats();
  }
  final c = st.convo(id);
  if (c != null) st.cur = c.my;
  openChat(id);
}

const _hellos = ['Сайн уу! 🐾', 'Салхинд гарах уу? 🌳', 'Хамт тоглох уу? 🎾', 'Юу хийж байна? 👀', 'Чамайг санаж байна 💙', 'Баярлалаа! 🤗'];
const _stickers = ['🐶', '🐕', '🐩', '🐱', '🐈', '🐰', '🐹', '🐢', '🐦', '🐠', '🐾', '🦴', '🎾', '🦮', '🙏', '👍', '👋', '👏', '💪', '🤗', '😀', '😂', '🥰', '😍', '😘', '😎', '🤔', '😴', '😢', '😭', '😡', '😱', '🥳', '🎉', '🎂', '🎁', '💙', '❤️', '💔', '🔥', '⭐', '🌈', '☀️', '🌙', '❄️', '🌳', '🌸', '🍖', '🥕', '🍕', '☕', '🏆', '🚗', '🏠', '💊', '💉', '👀', '💤', '✅', '❌'];

/// the colours of the chat screen
Color get _mineBg => Z.dark ? const Color(0xFFE7E5FF) : Colors.white;
const _mineInk = Color(0xFF3B3399);
const _pale = Color(0xBFFFFFFF);

class ChatPage extends StatefulWidget {
  const ChatPage(this.id, {super.key});
  final String id;
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final ctl = TextEditingController(), focus = FocusNode(), rec = VoiceRecorder();
  bool failed = false, older = false;
  String panel = ''; // what is open above the message box: attach, stickers or hellos
  bool? hellos; // the ready-made greetings open by themselves in an empty chat
  Timer? clock;

  @override
  void initState() {
    super.initState();
    st.chatOpen = widget.id;
    // on a computer Enter sends and Shift+Enter starts a new line; on a phone Enter is a new line
    focus.onKeyEvent = (_, e) {
      final phone = defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;
      if (phone || e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.enter || HardwareKeyboard.instance.isShiftPressed || ctl.value.composing.isValid) return KeyEventResult.ignored;
      send();
      return KeyEventResult.handled;
    };
    focus.addListener(() {
      if (focus.hasFocus && panel.isNotEmpty) setState(() => panel = '');
    });
    rec.addListener(() {
      if (rec.on && rec.seconds >= VoiceRecorder.maxSeconds) sendVoice();
    });
    clock = Timer.periodic(const Duration(seconds: 30), (_) => mounted ? setState(() {}) : null);
    WidgetsBinding.instance.addPostFrameCallback((_) => load());
  }

  @override
  void dispose() {
    if (st.chatOpen == widget.id) st.chatOpen = null;
    voices.stop();
    clock?.cancel();
    rec.dispose();
    ctl.dispose();
    focus.dispose();
    super.dispose();
  }

  Convo? get c => st.convo(widget.id);

  Future<void> load() async {
    if (failed) setState(() => failed = false);
    final ok = await st.loadChat(widget.id);
    if (mounted && !ok) setState(() => failed = true);
  }

  Future<void> loadOlder() async {
    if (older || st.chatDone.contains(widget.id)) return;
    older = true;
    await st.loadChat(widget.id, older: true);
    older = false;
  }

  void send([String? text]) {
    final t = (text ?? ctl.text).trim(), conv = c;
    if (t.isEmpty || conv == null) return;
    if (text == null) ctl.clear();
    setState(() {
      hellos = false;
      if (panel == 'hellos') panel = '';
    });
    st.sendText(conv, t);
  }

  Future<void> sendVoice() async {
    final conv = c, f = await rec.finish();
    if (f != null && conv != null) st.sendFile(conv, f);
  }

  void show(String p) {
    setState(() => panel = panel == p ? '' : p);
    if (panel.isNotEmpty) focus.unfocus();
  }

  Future<void> attach(Future<ChatFile?> Function() pick) async {
    final f = await pick();
    if (!mounted || f == null) return;
    setState(() => panel = '');
    openSheet('send', (_) => _SendFile(f, onSend: (text) {
          final conv = c;
          if (conv != null) st.sendFile(conv, f, text: text);
        }));
  }

  void info() {
    focus.unfocus();
    final conv = c;
    if (conv == null) return;
    conv.group ? openGroup(conv.id) : openFriendCloud(conv.id);
  }

  void call(bool video) {
    final conv = c;
    if (conv == null) return;
    focus.unfocus();
    calls.start(conv, withVideo: video);
  }

  static const barH = 74.0, notch = 128.0;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: (Z.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(statusBarColor: Colors.transparent),
        child: Scaffold(
          backgroundColor: Z.dark ? Z.mint : Colors.white,
          body: ListenableBuilder(
            listenable: st,
            builder: (context, _) => Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: page(context))),
          ),
        ),
      );

  Widget page(BuildContext context) {
    final conv = c, top = MediaQuery.paddingOf(context).top + 10;
    // the picture: a violet page with a raised tab at the left (who) and a white notch at the right (calls)
    return CustomPaint(
      painter: _Surface(top: top, bar: barH, notch: conv == null ? 0 : notch, color: Z.chat),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(height: top),
        SizedBox(height: barH, child: head(conv)),
        Expanded(child: conv == null ? closed() : body(conv)),
        if (conv != null) ...[
          AnimatedSize(duration: const Duration(milliseconds: 280), curve: Z.ease, alignment: Alignment.bottomCenter, child: panelBox()),
          input(conv),
        ],
      ]),
    );
  }

  Widget head(Convo? conv) {
    final typing = conv == null ? null : st.typing[conv.id];
    final sub = conv == null
        ? ''
        : typing != null
            ? (conv.group ? '${st.petOf(conv, typing.pet)?.n ?? ''} бичиж байна…' : 'бичиж байна…')
            : conv.group
                ? '${conv.grp!.now.length} гишүүн'
                : [seenText(conv.id), if (seenText(conv.id).isEmpty) conv.other!.o].join();
    return Row(children: [
      Semantics(
        button: true,
        label: 'Буцах',
        child: Press(onTap: () => Navigator.of(context).maybePop(), child: const SizedBox(width: 52, height: 60, child: Center(child: Ico('left', size: 22, color: Colors.white)))),
      ),
      Expanded(
        child: conv == null
            ? Text('Чат', style: Z.ui(size: 16, weight: FontWeight.w800, color: Colors.white))
            : Semantics(
                button: true,
                label: conv.group ? 'Бүлгийн мэдээлэл' : '${conv.name}-ийн карт',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: info,
                  child: Row(children: [
                    Stack(clipBehavior: Clip.none, children: [
                      ConvoPic(conv, size: 44),
                      if (!conv.group && st.isOnline(conv.id)) Positioned(right: 0, top: 0, child: OnlineDot(border: Z.chat, size: 13)),
                    ]),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(conv.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 15.5, weight: FontWeight.w800, color: Colors.white)),
                        if (sub.isNotEmpty) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 11.5, weight: FontWeight.w600, color: _pale)),
                      ]),
                    ),
                    const SizedBox(width: 8),
                  ]),
                ),
              ),
      ),
      if (conv != null)
        SizedBox(
          width: notch,
          child: Padding(
            padding: const EdgeInsets.only(left: 14, right: 16, bottom: 8),
            child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              if (conv.group) ...[
                LineBtn(icon: st.isMuted(conv.id) ? 'mute' : 'bell', size: 44, label: st.isMuted(conv.id) ? 'Дууг нь нээх' : 'Дууг нь хаах', onTap: () => st.setPref(conv.id, muted: !st.isMuted(conv.id))),
                const SizedBox(width: 8),
                LineBtn(icon: 'users', size: 44, label: 'Гишүүд', onTap: info),
              ] else if (st.hasPlus) ...[
                LineBtn(icon: 'video', size: 44, label: 'Видео дуудлага', onTap: () => call(true)),
                const SizedBox(width: 8),
                LineBtn(icon: 'call', size: 44, label: 'Дуудлага', onTap: () => call(false)),
              ] else
                LineBtn(icon: 'dots', size: 44, label: 'Найзын цэс', onTap: info),
            ]),
          ),
        ),
    ]);
  }

  Widget closed() => Center(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Ico('chat', size: 44, color: _pale),
            const SizedBox(height: 12),
            Text('Энэ чат хаагдсан', style: Z.h(size: 18, color: Colors.white)),
            const SizedBox(height: 4),
            Text('Та хоёр найз биш болсон, эсвэл бүлэг устсан байна.', textAlign: TextAlign.center, style: Z.ui(size: 13.5, color: _pale, height: 1.45)),
          ]),
        ),
      );

  Widget body(Convo conv) {
    final msgs = st.chatMsgs[widget.id];
    if (msgs == null) {
      return Center(
        child: failed
            ? Column(mainAxisSize: MainAxisSize.min, children: [
                Text('Мессежийг ачаалж чадсангүй.', style: Z.ui(size: 14, color: _pale)),
                const SizedBox(height: 12),
                SizedBox(width: 200, child: ZButton('Дахин оролдох', height: 46, onTap: load)),
              ])
            : const Spinner(color: Colors.white, size: 28),
      );
    }
    if (msgs.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 36),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(padding: const EdgeInsets.all(5), decoration: const BoxDecoration(color: Color(0x33FFFFFF), shape: BoxShape.circle), child: ConvoPic(conv, size: 84)),
            const SizedBox(height: 14),
            Text(conv.group ? conv.name : '${conv.myName} ба ${conv.name}', textAlign: TextAlign.center, style: Z.h(size: 18, color: Colors.white)),
            const SizedBox(height: 4),
            Text(conv.group ? 'Энд бичсэнийг зөвхөн бүлгийн гишүүд харна.' : 'Эхний мессежээ бичээрэй. Чат бусад хэрэглэгчдэд харагдахгүй.', textAlign: TextAlign.center, style: Z.ui(size: 13.5, color: _pale, height: 1.45)),
          ]),
        ),
      );
    }
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.pixels > n.metrics.maxScrollExtent - 240) loadOlder();
        return false;
      },
      child: ListView.builder(
        reverse: true,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
        itemCount: msgs.length,
        itemBuilder: (_, i) => row(conv, msgs, i),
      ),
    );
  }

  /* ---------- one message ([msgs] runs from the newest), with the day above the first one of each day ---------- */
  Widget row(Convo conv, List<ChatMsg> msgs, int i) {
    final m = msgs[i], prev = i + 1 < msgs.length ? msgs[i + 1] : null, next = i > 0 ? msgs[i - 1] : null;
    final at = DateTime.fromMillisecondsSinceEpoch(m.time), day = ymd(at);
    bool sameDay(ChatMsg x) => ymd(DateTime.fromMillisecondsSinceEpoch(x.time)) == day;
    final newDay = prev == null ? st.chatDone.contains(widget.id) : !sameDay(prev);
    final first = prev == null || prev.pet != m.pet || prev.kind == 'note' || newDay; // of a run by the same pet
    final last = next == null || next.pet != m.pet || next.kind == 'note' || next.time - m.time > 10 * 60000 || !sameDay(next);
    final mine = m.pet == conv.my || st.profiles.any((p) => p.id == m.pet);
    final time = '${pad2(at.hour)}:${pad2(at.minute)}';
    final newestMine = mine && !conv.group && !m.deleted && !msgs.take(i).any((x) => x.pet == m.pet && !x.deleted && x.state == 'ok');
    final foot = switch (m.state) {
      'sending' => m.bytes != null ? 'Илгээж байна… ${sizeText(m.bytes!.length)}' : 'Илгээж байна…',
      'failed' => 'Илгээгдээгүй · Дарж дахин илгээх',
      _ => newestMine && m.read ? '$time · Уншсан' : time,
    };
    final who = st.petOf(conv, m.pet);
    return Column(key: ValueKey(m.id), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (newDay)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(day == todayStr() ? 'Өнөөдөр' : day == addDays(todayStr(), -1) ? 'Өчигдөр' : prettyDate(day), textAlign: TextAlign.center, style: Z.ui(size: 11.5, weight: FontWeight.w700, color: _pale)),
        ),
      if (m.kind == 'note')
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text('${mine ? 'Та' : who?.n ?? ''} ${m.text}', textAlign: TextAlign.center, style: Z.ui(size: 12, weight: FontWeight.w600, color: _pale, height: 1.4)),
        )
      else
        Align(
          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: min(440.0, MediaQuery.sizeOf(context).width * .76)),
            child: Column(crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
              if (conv.group && !mine && first)
                Padding(
                  padding: const EdgeInsets.only(bottom: 5, top: 2),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (who != null) ...[Container(decoration: const BoxDecoration(color: Color(0x33FFFFFF), shape: BoxShape.circle), child: PetPic(photo: who.ph, k: who.k, size: 22)), const SizedBox(width: 7)],
                    Flexible(child: Text(who?.n ?? 'Гишүүн', maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 12, weight: FontWeight.w700, color: Colors.white))),
                  ]),
                ),
              GestureDetector(
                onTap: m.state == 'failed' ? () => st.resend(m) : null,
                onLongPressStart: m.deleted ? null : (d) => menu(m, mine, d.globalPosition),
                onSecondaryTapDown: m.deleted ? null : (d) => menu(m, mine, d.globalPosition),
                child: AnimatedOpacity(duration: const Duration(milliseconds: 200), opacity: m.state == 'sending' ? .65 : 1, child: bubble(conv, m, mine)),
              ),
              if (last || m.state != 'ok')
                Padding(padding: const EdgeInsets.fromLTRB(4, 4, 4, 0), child: Text(foot, style: Z.ui(size: 11, weight: m.state == 'failed' ? FontWeight.w800 : FontWeight.w600, color: m.state == 'failed' ? const Color(0xFFFFD0C7) : _pale))),
              SizedBox(height: last ? 14 : 7),
            ]),
          ),
        ),
    ]);
  }

  Widget bubble(Convo conv, ChatMsg m, bool mine) {
    final ink = mine ? _mineInk : Colors.white;
    // the corner next to its writer is square
    final shape = BorderRadius.circular(18).copyWith(topLeft: mine ? null : Radius.zero, topRight: mine ? Radius.zero : null);
    Widget box(Widget child, {EdgeInsets pad = const EdgeInsets.symmetric(horizontal: 15, vertical: 10)}) => Container(
          padding: pad,
          decoration: BoxDecoration(color: mine ? _mineBg : Z.chatSoft, borderRadius: shape, border: m.state == 'failed' ? Border.all(color: const Color(0xFFFFB4A6), width: 2) : null),
          child: child,
        );
    if (m.deleted) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(borderRadius: shape, border: Border.all(color: const Color(0x59FFFFFF))),
        child: Text('Устгасан мессеж', style: Z.ui(size: 13.5, color: _pale)),
      );
    }
    Widget words(String t) => Text(t, style: Z.ui(size: 15, weight: FontWeight.w500, color: ink, height: 1.35));
    switch (m.kind) {
      case 'sticker':
        return Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text(m.text, style: Z.ui(size: 66, height: 1.15)));
      case 'image' || 'video':
        final w0 = (m.media?['w'] as num?)?.toDouble() ?? 4, h0 = (m.media?['h'] as num?)?.toDouble() ?? 3;
        final k = min(248 / w0, 300 / h0), w = max(130.0, w0 * k), h = max(96.0, h0 * k);
        final pic = ClipRRect(
          borderRadius: m.text.isEmpty ? shape : BorderRadius.circular(13).copyWith(topLeft: mine ? null : Radius.zero, topRight: mine ? Radius.zero : null),
          child: SizedBox(width: w, height: h, child: ChatPic(m)),
        );
        final tap = GestureDetector(onTap: m.state == 'failed' ? null : () => openMedia(m, mine ? conv.myName : st.petOf(conv, m.pet)?.n ?? ''), child: pic);
        if (m.text.isEmpty) return tap;
        return box(SizedBox(width: w, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [tap, Padding(padding: const EdgeInsets.fromLTRB(9, 8, 9, 6), child: words(m.text))])), pad: const EdgeInsets.all(5));
      case 'voice':
        return box(_Voice(m, ink: ink, mine: mine), pad: const EdgeInsets.fromLTRB(9, 8, 14, 8));
      case 'file':
        return box(
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              Ico('file', size: 25, color: ink),
              const SizedBox(width: 12),
              Flexible(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(m.name.isEmpty ? 'Файл' : m.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: Z.ui(size: 14.5, weight: FontWeight.w700, color: ink, height: 1.25)),
                  Text(sizeText(m.media?['size'] as num?), style: Z.ui(size: 11.5, weight: FontWeight.w600, color: ink.withValues(alpha: .7))),
                ]),
              ),
              const SizedBox(width: 16),
              Semantics(
                button: true,
                label: 'Татах',
                child: Press(
                  onTap: m.state == 'ok' ? () => save(m) : null,
                  scale: .9,
                  child: Container(width: 44, height: 44, decoration: BoxDecoration(color: mine ? const Color(0x1F564CD6) : const Color(0x33FFFFFF), shape: BoxShape.circle), alignment: Alignment.center, child: m.state == 'sending' ? Spinner(color: ink, size: 18) : Ico('download', size: 21, color: ink)),
                ),
              ),
            ]),
            if (m.text.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(2, 6, 4, 4), child: words(m.text)),
          ]),
          pad: const EdgeInsets.fromLTRB(14, 6, 6, 6),
        );
      case 'call':
        final missed = !const ['done', 'declined'].contains(m.media?['out']);
        return Semantics(
          button: true,
          child: GestureDetector(
            onTap: () => call(m.media?['video'] == true),
            child: box(Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 36, height: 36, decoration: BoxDecoration(color: missed && !mine ? Z.danger : (mine ? const Color(0x1F564CD6) : const Color(0x33FFFFFF)), shape: BoxShape.circle), alignment: Alignment.center, child: Ico(m.media?['video'] == true ? 'video' : 'call', size: 18, color: missed && !mine ? Colors.white : ink)),
              const SizedBox(width: 11),
              Flexible(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(missed && mine ? 'Хариулсангүй' : ChatMsg.callLine(m.media), style: Z.ui(size: 14, weight: FontWeight.w700, color: ink)),
                  Text('Дарж залгах', style: Z.ui(size: 11.5, weight: FontWeight.w600, color: ink.withValues(alpha: .7))),
                ]),
              ),
            ]), pad: const EdgeInsets.fromLTRB(9, 8, 16, 8)),
          ),
        );
      default:
        return box(words(m.text));
    }
  }

  Future<void> save(ChatMsg m) async {
    final name = m.name.isEmpty ? 'zoomies.${m.path.split('.').last}' : m.name, url = await st.fileUrl(m.path, saveAs: name);
    if (url == null) return toast('Файлыг нээж чадсангүй. Интернэтээ шалгана уу.');
    openUrl(url);
  }

  /// long press (or right click) on a message
  Future<void> menu(ChatMsg m, bool mine, Offset at) async {
    HapticFeedback.selectionClick();
    final v = await chatMenu(context, at, [
      if (m.text.isNotEmpty) menuItem('copy', 'copy', 'Хуулах'),
      if (m.path.isNotEmpty && m.state == 'ok') menuItem('save', 'download', 'Татах'),
      if (m.state == 'failed') menuItem('again', 'send', 'Дахин илгээх'),
      if (mine && m.kind != 'call') HoldMenuItem('drop', 'trash', m.state == 'ok' ? 'Бүгдээс устгах' : 'Устгах'),
      if (!mine) menuItem('report', 'flag', 'Гомдол мэдүүлэх'),
    ]);
    if (v == 'copy') toast(await copyText(m.text) ? 'Хуулагдлаа.' : 'Хуулж чадсангүй.');
    if (v == 'save') save(m);
    if (v == 'again') st.resend(m);
    if (v == 'drop') st.dropChatMsg(m);
    if (v == 'report') openReport(m.thread, pet: c?.group == true ? m.pet : null);
  }

  /* ---------- above the message box ---------- */
  Widget panelBox() {
    final msgs = st.chatMsgs[widget.id], p = panel.isEmpty && (hellos ?? (msgs != null && msgs.isEmpty)) ? 'hellos' : panel;
    if (p == 'hellos') {
      return SizedBox(
        height: 50,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 6),
          itemCount: _hellos.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (_, i) => Press(
            onTap: () => send(_hellos[i]),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: Z.chatSoft, borderRadius: BorderRadius.circular(20)),
              child: Text(_hellos[i], style: Z.ui(size: 13.5, weight: FontWeight.w700, color: Colors.white)),
            ),
          ),
        ),
      );
    }
    if (p == 'attach') {
      final items = <(String, String, VoidCallback)>[
        ('image', 'Зураг', () => attach(pickPhoto)),
        ('camera', 'Камер', () => attach(() => pickPhoto(camera: true))),
        ('video', 'Бичлэг', () => attach(pickVideo)),
        ('file', 'Файл', () => attach(pickFile)),
        ('smile', 'Стикер', () => show('stickers')),
        ('pawF', 'Мэндчилгээ', () => show('hellos')),
      ];
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 6),
          decoration: BoxDecoration(color: Z.chatSoft, borderRadius: BorderRadius.circular(26)),
          child: LayoutBuilder(
            builder: (_, b) => Wrap(runSpacing: 14, children: [
              for (final (icon, text, go) in items)
                SizedBox(
                  width: b.maxWidth / (b.maxWidth > 460 ? 6 : 3),
                  child: Semantics(
                    button: true,
                    child: Press(
                      onTap: go,
                      child: Column(children: [
                        Container(width: 50, height: 50, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle), alignment: Alignment.center, child: Ico(icon, size: 23, color: Z.chatFill)),
                        const SizedBox(height: 6),
                        Text(text, style: Z.ui(size: 12.5, weight: FontWeight.w700, color: Colors.white)),
                      ]),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      );
    }
    if (p == 'stickers') {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
        child: Container(
          height: 226,
          decoration: BoxDecoration(color: Z.chatSoft, borderRadius: BorderRadius.circular(26)),
          child: GridView.builder(
            padding: const EdgeInsets.all(12),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 62),
            itemCount: _stickers.length,
            itemBuilder: (_, i) => Press(
              onTap: () {
                final conv = c;
                if (conv != null) st.sendText(conv, _stickers[i], kind: 'sticker');
              },
              child: Center(child: Text(_stickers[i], style: Z.ui(size: 34, height: 1.2))),
            ),
          ),
        ),
      );
    }
    return const SizedBox(width: double.infinity);
  }

  /* ---------- the message box: microphone | text | paper clip, and the round send button ---------- */
  Widget input(Convo conv) {
    final field = Z.dark ? const Color(0xFF17143A) : Colors.white, ink = Z.dark ? const Color(0xFFEEF1FF) : Z.navy, dim = Z.dark ? const Color(0xFFA9A2FF) : Z.chatFill;
    Widget tool(String icon, String label, VoidCallback go, {double size = 21}) => Semantics(
          button: true,
          label: label,
          child: Press(onTap: go, scale: .85, child: SizedBox(width: 46, height: 50, child: Center(child: Ico(icon, size: size, color: dim)))),
        );
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 6, 20, 14 + (MediaQuery.viewInsetsOf(context).bottom > 0 ? 0 : MediaQuery.paddingOf(context).bottom)),
      child: ListenableBuilder(
        listenable: rec,
        builder: (_, _) => Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Container(
              constraints: const BoxConstraints(minHeight: 50),
              decoration: BoxDecoration(color: field, borderRadius: BorderRadius.circular(25)),
              child: rec.on || rec.starting
                  ? Row(children: [
                      tool('trash', 'Болих', rec.cancel),
                      const _Blink(),
                      const SizedBox(width: 8),
                      Text(durText(rec.seconds), style: Z.ui(size: 14.5, weight: FontWeight.w700, color: ink)),
                      const SizedBox(width: 12),
                      Expanded(child: SizedBox(height: 26, child: CustomPaint(painter: _LiveWave(rec.levels.toList(), dim)))),
                      const SizedBox(width: 18),
                    ])
                  : Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      if (st.hasPlus) ...[
                        tool('mic', 'Дуут мессеж бичих', () {
                          setState(() => panel = '');
                          focus.unfocus();
                          voices.stop();
                          rec.start();
                        }),
                        Container(width: 1.2, height: 22, margin: const EdgeInsets.only(bottom: 14), color: dim.withValues(alpha: .35)),
                      ],
                      Expanded(
                        child: TextField(
                          controller: ctl,
                          focusNode: focus,
                          minLines: 1,
                          maxLines: 5,
                          maxLength: 1000,
                          onChanged: (_) => st.typed(conv),
                          buildCounter: (_, {required currentLength, required isFocused, maxLength}) => currentLength < 900 ? null : Text('$currentLength/1000', style: Z.ui(size: 11, color: dim)),
                          keyboardType: TextInputType.multiline,
                          textInputAction: TextInputAction.newline,
                          textCapitalization: TextCapitalization.sentences,
                          cursorColor: dim,
                          style: Z.ui(size: 15, color: ink, height: 1.35),
                          decoration: InputDecoration(
                            hintText: MediaQuery.sizeOf(context).width < 360 ? 'Мессеж…' : 'Мессеж бичих…',
                            hintMaxLines: 1,
                            hintStyle: Z.ui(size: 15, color: ink.withValues(alpha: .5)),
                            isDense: true,
                            visualDensity: VisualDensity.standard, // as tall as its buttons on computers too
                            contentPadding: EdgeInsets.fromLTRB(st.hasPlus ? 12 : 20, 15, 4, 15),
                            border: InputBorder.none,
                          ),
                        ),
                      ),
                      if (st.hasPlus) tool('clip', 'Хавсаргах', () => show('attach')) else tool('pawF', 'Бэлэн мэндчилгээ', () => show('hellos')),
                    ]),
            ),
          ),
          const SizedBox(width: 8),
          ValueListenableBuilder(
            valueListenable: ctl,
            builder: (_, v, _) {
              final on = rec.on || v.text.trim().isNotEmpty;
              return Semantics(
                button: true,
                enabled: on,
                label: 'Илгээх',
                child: Press(
                  onTap: rec.on ? sendVoice : (on ? send : null),
                  scale: .9,
                  child: Container(
                    width: 50, height: 50,
                    decoration: BoxDecoration(color: field, shape: BoxShape.circle),
                    alignment: Alignment.center,
                    child: AnimatedOpacity(duration: const Duration(milliseconds: 180), opacity: on ? 1 : .55, child: Ico('fly', size: 24, color: dim)),
                  ),
                ),
              );
            },
          ),
        ]),
      ),
    );
  }
}

/// the violet page: raised at the left, with a notch at the right for the two buttons
class _Surface extends CustomPainter {
  _Surface({required this.top, required this.bar, required this.notch, required this.color});
  final double top, bar, notch;
  final Color color;
  @override
  void paint(Canvas canvas, Size s) {
    final p = Path();
    if (notch == 0) {
      p.addRRect(RRect.fromRectAndCorners(Rect.fromLTRB(0, top, s.width, s.height), topLeft: const Radius.circular(34), topRight: const Radius.circular(34)));
    } else {
      final x = s.width - notch, shelf = top + bar - 6;
      const r = 34.0, q = 32.0, e = 32.0;
      p
        ..moveTo(0, s.height)
        ..lineTo(0, top + r)
        ..arcToPoint(Offset(r, top), radius: const Radius.circular(r))
        ..lineTo(x - r, top)
        ..arcToPoint(Offset(x, top + r), radius: const Radius.circular(r))
        ..lineTo(x, shelf - q)
        ..arcToPoint(Offset(x + q, shelf), radius: const Radius.circular(q), clockwise: false)
        ..lineTo(s.width - e, shelf)
        ..arcToPoint(Offset(s.width, shelf + e), radius: const Radius.circular(e))
        ..lineTo(s.width, s.height)
        ..close();
    }
    canvas.drawPath(p, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_Surface o) => o.top != top || o.notch != notch || o.color != color;
}

/// the red dot of a recording
class _Blink extends StatefulWidget {
  const _Blink();
  @override
  State<_Blink> createState() => _BlinkState();
}

class _BlinkState extends State<_Blink> with SingleTickerProviderStateMixin {
  late final a = AnimationController(vsync: this, duration: const Duration(milliseconds: 700))..repeat(reverse: true);
  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(opacity: Tween(begin: .25, end: 1.0).animate(a), child: Container(width: 10, height: 10, decoration: const BoxDecoration(color: Color(0xFFFF4D3D), shape: BoxShape.circle)));
}

/// how loud the voice is right now, running to the left
class _LiveWave extends CustomPainter {
  _LiveWave(this.levels, this.color);
  final List<double> levels;
  final Color color;
  @override
  void paint(Canvas canvas, Size s) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < s.width / 6; i++) {
      final k = levels.length - 1 - i;
      final h = max(3.0, (k < 0 ? 0 : levels[k]) * s.height), x = s.width - 2 - i * 6;
      canvas.drawLine(Offset(x, (s.height - h) / 2), Offset(x, (s.height + h) / 2), paint);
    }
  }

  @override
  bool shouldRepaint(_LiveWave o) => true;
}

/* ---------- photos and videos ---------- */

/// a photo or the first picture of a video: a blurred tiny copy at once, then the photo itself
class ChatPic extends StatefulWidget {
  const ChatPic(this.m, {super.key});
  final ChatMsg m;
  @override
  State<ChatPic> createState() => _ChatPicState();
}

class _ChatPicState extends State<ChatPic> {
  String? url;
  bool gone = false;
  ChatMsg get m => widget.m;
  late Uint8List? thumb = () {
    try {
      final t = m.media?['thumb'];
      return t == null ? null : base64Decode(t as String);
    } catch (_) {
      return null;
    }
  }();

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (m.path.isEmpty || m.bytes != null) return;
    url = st.urlNow(m.path);
    if (url != null || m.kind == 'video') return;
    final u = await st.fileUrl(m.path);
    if (mounted) {
      setState(() {
        url = u;
        gone = u == null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final video = m.kind == 'video';
    final full = video
        ? null
        : m.bytes != null
            ? Image.memory(m.bytes!, fit: BoxFit.cover, gaplessPlayback: true)
            : url == null
                ? null
                : Image.network(url!, fit: BoxFit.cover, gaplessPlayback: true, errorBuilder: (_, _, _) => const SizedBox(), frameBuilder: (_, child, f, sync) => sync ? child : AnimatedOpacity(opacity: f == null ? 0 : 1, duration: const Duration(milliseconds: 250), child: child));
    return Semantics(
      image: true,
      button: true,
      label: video ? 'Бичлэг' : 'Зураг',
      child: Stack(fit: StackFit.expand, children: [
        Container(color: const Color(0xFF3A3398)),
        if (thumb != null) video ? Image.memory(thumb!, fit: BoxFit.cover, gaplessPlayback: true) : ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: 9, sigmaY: 9, tileMode: TileMode.clamp), child: Image.memory(thumb!, fit: BoxFit.cover, gaplessPlayback: true)),
        ?full,
        if (gone) const Center(child: Ico('image', size: 34, color: _pale)),
        if (video) ...[
          Center(child: Container(width: 54, height: 54, decoration: const BoxDecoration(color: Color(0x8C070F36), shape: BoxShape.circle), alignment: Alignment.center, child: m.state == 'sending' ? const Spinner(color: Colors.white, size: 22) : const Ico('play', size: 26, color: Colors.white))),
          if (m.dur > 0)
            Positioned(
              left: 8, bottom: 8,
              child: Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: const Color(0x8C070F36), borderRadius: BorderRadius.circular(10)), child: Text(durText(m.dur), style: Z.ui(size: 11.5, weight: FontWeight.w700, color: Colors.white))),
            ),
        ] else if (m.state == 'sending')
          const Center(child: Spinner(color: Colors.white, size: 26)),
      ]),
    );
  }
}

Future<void> openMedia(ChatMsg m, String who) async {
  if (m.state == 'sending') return;
  final u = await st.fileUrl(m.path);
  if (u == null) return toast('Нээж чадсангүй. Интернэтээ шалгана уу.');
  if (m.kind == 'video') {
    voices.stop();
    navKey.currentState?.push(chatRoute(VideoPage(u, onSave: () async {
      final d = await st.fileUrl(m.path, saveAs: m.name.isEmpty ? 'zoomies.mp4' : m.name);
      if (d != null) openUrl(d);
    })));
  } else {
    openViewer(u, who);
  }
}

/// a video on the whole screen: tap to pause, a bar to move along
class VideoPage extends StatefulWidget {
  const VideoPage(this.url, {super.key, this.onSave});
  final String url;
  final VoidCallback? onSave;
  @override
  State<VideoPage> createState() => _VideoPageState();
}

class _VideoPageState extends State<VideoPage> {
  late final v = VideoPlayerController.networkUrl(Uri.parse(widget.url));
  bool bad = false;

  @override
  void initState() {
    super.initState();
    v.initialize().then((_) async {
      if (!mounted) return;
      setState(() {});
      await v.play().catchError((_) {}); // where the phone wants a tap first, the play button is there
    }, onError: (_) {
      if (mounted) setState(() => bad = true);
    });
    v.addListener(() {
      if (mounted) setState(() => bad = bad || v.value.hasError);
    });
  }

  @override
  void dispose() {
    v.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final x = v.value, pad = MediaQuery.paddingOf(context), len = x.duration.inMilliseconds;
    Widget round(String icon, String label, VoidCallback go) => Semantics(button: true, label: label, child: Press(onTap: go, child: Container(width: 46, height: 46, decoration: const BoxDecoration(color: Color(0x33FFFFFF), shape: BoxShape.circle), alignment: Alignment.center, child: Ico(icon, size: 21, color: Colors.white))));
    return Material(
      color: Colors.black,
      child: Stack(children: [
        Positioned.fill(
          child: bad
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('Энэ утас уг бичлэгийг тоглуулж чадахгүй байна.', textAlign: TextAlign.center, style: Z.ui(size: 14.5, color: Colors.white)),
                    if (widget.onSave != null) ...[const SizedBox(height: 14), SizedBox(width: 180, child: ZButton('Татаж үзэх', icon: 'download', height: 48, onTap: widget.onSave))],
                  ]),
                )
              : !x.isInitialized
                  ? const Center(child: Spinner(color: Colors.white, size: 32))
                  : GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => x.isPlaying ? v.pause() : v.play(),
                      child: Stack(alignment: Alignment.center, children: [
                        AspectRatio(aspectRatio: x.aspectRatio, child: VideoPlayer(v)),
                        if (!x.isPlaying && !x.isBuffering) Container(width: 74, height: 74, decoration: const BoxDecoration(color: Color(0x8C070F36), shape: BoxShape.circle), alignment: Alignment.center, child: const Ico('play', size: 34, color: Colors.white)),
                      ]),
                    ),
        ),
        Positioned(
          left: 16, right: 16, top: pad.top + 12,
          child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            if (widget.onSave != null) ...[round('download', 'Татах', widget.onSave!), const SizedBox(width: 10)],
            round('close', 'Хаах', () => Navigator.of(context).maybePop()),
          ]),
        ),
        if (x.isInitialized && !bad)
          Positioned(
            left: 18, right: 18, bottom: pad.bottom + 16,
            child: Row(children: [
              Text(durText(x.position.inMilliseconds / 1000), style: Z.ui(size: 12.5, weight: FontWeight.w700, color: Colors.white)),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(activeTrackColor: Colors.white, inactiveTrackColor: const Color(0x4DFFFFFF), thumbColor: Colors.white, overlayColor: const Color(0x22FFFFFF), trackHeight: 3, thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7)),
                  child: Slider(value: len <= 0 ? 0 : (x.position.inMilliseconds / len).clamp(0.0, 1.0), onChanged: len <= 0 ? null : (t) => v.seekTo(Duration(milliseconds: (t * len).round()))),
                ),
              ),
              Text(len <= 0 ? '' : durText(len / 1000), style: Z.ui(size: 12.5, weight: FontWeight.w700, color: Colors.white)),
            ]),
          ),
      ]),
    );
  }
}

/// what was chosen, before it goes: with a few words if they like
class _SendFile extends StatefulWidget {
  const _SendFile(this.f, {required this.onSend});
  final ChatFile f;
  final ValueChanged<String> onSend;
  @override
  State<_SendFile> createState() => _SendFileState();
}

class _SendFileState extends State<_SendFile> {
  final ctl = TextEditingController();
  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  void go() {
    closeSheet();
    widget.onSend(ctl.text);
  }

  @override
  Widget build(BuildContext context) => SheetBody(title: switch (widget.f.kind) { 'image' => 'Зураг илгээх', 'video' => 'Бичлэг илгээх', _ => 'Файл илгээх' }, children: [
        FilePreview(widget.f),
        const SizedBox(height: 14),
        ZField(label: 'Тайлбар (заавал биш)', controller: ctl, maxLength: 1000, caps: TextCapitalization.sentences, action: TextInputAction.send, onSubmit: (_) => go()),
        const SizedBox(height: 16),
        ZButton('Илгээх', icon: 'send', onTap: go),
      ]);
}

/// a chosen file: the photo, a picture from the video, or its name; and its size
class FilePreview extends StatelessWidget {
  const FilePreview(this.f, {super.key});
  final ChatFile f;
  @override
  Widget build(BuildContext context) {
    final thumb = f.info['thumb'] as String?;
    if (f.kind == 'image' || (f.kind == 'video' && thumb != null)) {
      return Center(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Stack(alignment: Alignment.center, children: [
            ConstrainedBox(constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .36), child: Image.memory(f.kind == 'image' ? f.bytes : base64Decode(thumb!), fit: BoxFit.contain)),
            if (f.kind == 'video') Container(width: 54, height: 54, decoration: const BoxDecoration(color: Color(0x8C070F36), shape: BoxShape.circle), alignment: Alignment.center, child: const Ico('play', size: 26, color: Colors.white)),
          ]),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(20)),
      child: Row(children: [
        Ico(f.kind == 'video' ? 'video' : 'file', size: 30, color: Z.chatInk),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(f.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: Z.ui(size: 14.5, weight: FontWeight.w800)),
            Text([sizeText(f.bytes.length), if (f.info['dur'] is num) durText((f.info['dur'] as num).toDouble())].join(' · '), style: Z.ui(size: 12.5, color: Z.muted)),
          ]),
        ),
      ]),
    );
  }
}

/* ---------- a voice message: play, its wave (tap to move along), time, speed ---------- */
class _Voice extends StatefulWidget {
  const _Voice(this.m, {required this.ink, required this.mine});
  final ChatMsg m;
  final Color ink;
  final bool mine;
  @override
  State<_Voice> createState() => _VoiceState();
}

class _VoiceState extends State<_Voice> {
  String? url;
  ChatMsg get m => widget.m;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(_Voice o) {
    super.didUpdateWidget(o);
    if (url == null) load();
  }

  Future<void> load() async {
    if (m.path.isEmpty) return;
    url = st.urlNow(m.path) ?? await st.fileUrl(m.path);
  }

  Future<void> tap() async {
    if (m.path.isEmpty || m.state != 'ok') return;
    final u = st.urlNow(m.path) ?? url ?? await st.fileUrl(m.path);
    if (u == null) return toast('Нээж чадсангүй. Интернэтээ шалгана уу.');
    voices.toggle(m.id, u);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: voices,
        builder: (_, _) {
          final on = voices.id == m.id, dur = max(.1, m.dur), k = on ? (voices.at / dur).clamp(0.0, 1.0) : 0.0;
          final wave = [for (final ch in (m.media?['wave'] ?? '4' * 36).toString().split('')) (int.tryParse(ch, radix: 16) ?? 0) / 15];
          return Row(mainAxisSize: MainAxisSize.min, children: [
            Semantics(
              button: true,
              label: on && voices.playing ? 'Зогсоох' : 'Сонсох',
              child: Press(
                onTap: tap,
                scale: .9,
                child: Container(width: 42, height: 42, decoration: BoxDecoration(color: widget.mine ? Z.chatFill : Colors.white, shape: BoxShape.circle), alignment: Alignment.center, child: m.state == 'sending' ? Spinner(color: widget.mine ? Colors.white : Z.chatFill, size: 18) : Ico(on && voices.playing ? 'pause' : 'play', size: 20, color: widget.mine ? Colors.white : Z.chatFill)),
              ),
            ),
            const SizedBox(width: 11),
            Flexible(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                LayoutBuilder(builder: (_, b) {
                  final w = min(158.0, b.maxWidth);
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (d) => on ? voices.seek((d.localPosition.dx / w).clamp(0.0, 1.0) * dur) : tap(),
                    child: SizedBox(width: w, height: 26, child: CustomPaint(painter: _Wave(wave, k, widget.ink))),
                  );
                }),
                const SizedBox(height: 2),
                Text(durText(on ? voices.at : m.dur), style: Z.ui(size: 11.5, weight: FontWeight.w600, color: widget.ink.withValues(alpha: .75))),
              ]),
            ),
            if (on) ...[
              const SizedBox(width: 8),
              Semantics(
                button: true,
                label: 'Хурд',
                child: Press(
                  onTap: voices.nextSpeed,
                  child: Container(width: 40, height: 28, decoration: BoxDecoration(color: widget.mine ? const Color(0x1F564CD6) : const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(14)), alignment: Alignment.center, child: Text('${voices.speed == 1.5 ? '1.5' : voices.speed.round()}×', style: Z.ui(size: 12, weight: FontWeight.w800, color: widget.ink))),
                ),
              ),
            ],
          ]);
        },
      );
}

class _Wave extends CustomPainter {
  _Wave(this.wave, this.k, this.color);
  final List<double> wave;
  final double k;
  final Color color;
  @override
  void paint(Canvas canvas, Size s) {
    final step = s.width / wave.length, done = Paint()
      ..color = color
      ..strokeWidth = min(2.6, step * .6)
      ..strokeCap = StrokeCap.round;
    final rest = Paint()
      ..color = color.withValues(alpha: .38)
      ..strokeWidth = done.strokeWidth
      ..strokeCap = StrokeCap.round;
    for (final (i, v) in wave.indexed) {
      final h = max(3.0, v * (s.height - 2)), x = step * (i + .5);
      canvas.drawLine(Offset(x, (s.height - h) / 2), Offset(x, (s.height + h) / 2), k == 0 || (i + .5) / wave.length <= k ? done : rest);
    }
  }

  @override
  bool shouldRepaint(_Wave o) => o.k != k || o.color != color || o.wave.length != wave.length;
}

/* ---------- block ---------- */
VoidCallback? _backFrom(String thread, String? pet) => pet != null ? () => openGroup(thread) : feed.ready == false ? () => openFriendCloud(thread) : null;

void openBlock(String thread, {String? pet}) {
  final c = st.convo(thread), p = c == null ? null : (pet == null ? c.other : st.petOf(c, pet));
  if (p == null) return;
  final who = p.o.isEmpty ? '${p.n}-ийн эзэн' : '${p.o} (${p.n})';
  openSheet('block', (_) => SheetBody(title: 'Блоклох', onBack: _backFrom(thread, pet), children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(20)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(who, style: Z.ui(size: 15, weight: FontWeight.w800, color: Z.pine)),
            const SizedBox(height: 6),
            for (final t in ['Та хоёрын бүх амьтад найзаас хасагдана', 'Та хоёрын чат хоёр талаасаа бүрмөсөн устна', 'Танд найзын хүсэлт илгээж, залгаж чадахгүй', if (pet != null) 'Бүлэгт бичсэн нь танд харагдахгүй болно', 'Блоклосныг тань түүнд мэдэгдэхгүй'])
              Padding(padding: const EdgeInsets.only(top: 4), child: Text('•  $t', style: Z.ui(size: 13.5, color: Z.ink, height: 1.4))),
          ]),
        ),
        const SizedBox(height: 12),
        Text('Зохисгүй зүйл бичсэн бол эхлээд гомдол мэдүүлээрэй. Блоклосны дараа чат устдаг.', style: Z.ui(size: 12.5, color: Z.muted, height: 1.45)),
        const SizedBox(height: 14),
        HoldButton(
          'Блоклох',
          onHold: () async {
            if (await st.blockFriend(thread, pet: pet)) {
              closeSheet();
              if (pet == null) closeChat(thread);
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
                    if ((r['owner_name'] ?? '').toString().isNotEmpty) Text(r['owner_name'].toString(), style: Z.ui(size: 14.5, weight: FontWeight.w800, color: Z.pine)),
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
void openReport(String thread, {String? pet}) {
  if (st.convo(thread) != null) openSheet('report', (_) => _Report(thread, pet));
}

class _Report extends StatefulWidget {
  const _Report(this.thread, this.pet);
  final String thread;
  final String? pet;
  @override
  State<_Report> createState() => _ReportState();
}

class _ReportState extends State<_Report> {
  static const reasons = [('rude', 'Доромжлол, заналхийлэл'), ('spam', 'Спам, сурталчилгаа'), ('fraud', 'Луйвар'), ('sexual', 'Бэлгийн агуулга'), ('other', 'Бусад')];
  final note = TextEditingController();
  late final PetCard? who = () {
    final c = st.convo(widget.thread);
    return c == null ? null : (widget.pet == null ? c.other : st.petOf(c, widget.pet!));
  }();
  String reason = '';
  bool block = true, busy = false;

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SheetBody(title: 'Гомдол мэдүүлэх', onBack: _backFrom(widget.thread, widget.pet), children: [
        Text('${who?.n ?? ''}-ийн эзэн юу хийсэн бэ?', style: Z.ui(size: 14, weight: FontWeight.w600, color: Z.muted)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final (k, t) in reasons) Opt(label: t, on: reason == k, onTap: () => setState(() => reason = k))]),
        const SizedBox(height: 16),
        ZField(label: 'Нэмэлт тайлбар (заавал биш)', controller: note, lines: 3, maxLength: 500, caps: TextCapitalization.sentences),
        const SizedBox(height: 12),
        SwitchRow(icon: const Ico('block', size: 20), title: 'Мөн блоклох', sub: block ? (widget.pet == null ? 'Найзаас хасаж, чатыг устгана' : 'Бичсэн зүйл нь танд харагдахгүй болно') : 'Юу ч өөрчлөгдөхгүй', value: block, onChanged: (v) => setState(() => block = v)),
        const SizedBox(height: 12),
        Text('Гомдолтой хамт энэ чатын сүүлийн 30 мессеж, файл болон тухайн хүний төлөвийг Zoomies-ийн админ үзнэ. Гомдол гаргасныг тань нөгөө талд мэдэгдэхгүй.', style: Z.ui(size: 12.5, color: Z.muted, height: 1.45)),
        const SizedBox(height: 16),
        ZButton('Илгээх', icon: 'flag', busy: busy, onTap: reason.isEmpty ? null : () async {
          setState(() => busy = true);
          if (await st.reportFriend(widget.thread, reason, note.text.trim(), block, pet: widget.pet)) {
            closeSheet();
            if (block && widget.pet == null) closeChat(widget.thread);
            toast(block ? 'Гомдлыг илгээж, блоклолоо. Бид шалгана.' : 'Гомдлыг илгээлээ. Бид шалгана.');
          } else if (mounted) {
            setState(() => busy = false);
          }
        }),
      ]);
}
