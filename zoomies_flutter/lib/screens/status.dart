import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' show PointerDeviceKind;

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../chat_media.dart';
import '../icons.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'chat.dart';
import 'chats.dart';

/* ---------- statuses: a photo, a video or a few words that friends see for 24 hours ---------- */

/// statuses by person: mine first, then those with something new
List<List<ChatStatus>> _people() {
  final by = <String, List<ChatStatus>>{};
  for (final s in st.statuses) {
    by.putIfAbsent(s.mine ? '' : s.who, () => []).add(s);
  }
  final l = by.values.toList();
  int rank(List<ChatStatus> x) => x.first.mine ? 0 : x.any((s) => !s.seen) ? 1 : 2;
  l.sort((a, b) => rank(a) != rank(b) ? rank(a) - rank(b) : b.last.time - a.last.time);
  return l;
}

void openAddStatus() => st.curPet == null ? toast('Эхлээд тэжээвэр амьтнаа нэмнэ үү.') : openSheet('status', (_) => const _Pick());

/// the row of round pictures on top of the chats: add mine, then everybody's
class StatusRow extends StatelessWidget {
  const StatusRow({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: st, builder: (context, _) => _row(context));

  Widget _row(BuildContext context) {
    final people = _people();
    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(dragDevices: {...PointerDeviceKind.values}, scrollbars: false), // a mouse can pull it too
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 13),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _one(
            'Төлөв нэмэх',
            openAddStatus,
            Container(
              width: _ring, height: _ring,
              decoration: BoxDecoration(color: Z.dark ? Z.card : const Color(0xFFF1F1F4), shape: BoxShape.circle),
              alignment: Alignment.center,
              child: Ico('plus', size: 22, color: Z.pine),
            ),
          ),
          for (final (i, l) in people.indexed)
            _one(l.first.mine ? 'Миний төлөв' : l.last.card.n, () => navKey.currentState?.push(chatRoute(_Viewer(people, i))), _RingPic(l.last.card, l), fresh: !l.first.mine && l.any((s) => !s.seen)),
        ]),
      ),
    );
  }

  Widget _one(String name, VoidCallback go, Widget pic, {bool fresh = false}) => Semantics(
        button: true,
        label: fresh ? '$name, шинэ төлөв' : name,
        excludeSemantics: true,
        onTap: go,
        child: Press(
          onTap: go,
          scale: .94,
          child: SizedBox(
            width: 84,
            child: Column(children: [
              pic,
              const SizedBox(height: 7),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 2), child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: Z.ui(size: 11.5, weight: fresh ? FontWeight.w800 : FontWeight.w600))),
            ]),
          ),
        ),
      );
}

const _backs = [Color(0xFF564CD6), Color(0xFF070F36), Color(0xFF1F7A8C), Color(0xFF9A3B7C), Color(0xFF2F6B3C), Color(0xFFB4502B)];
Color _backOf(String id) => _backs[id.codeUnits.fold(0, (a, b) => a + b) % _backs.length];

const _ring = 66.0;

/// a picture in a ring: one arc for each status, violet while it is new
class _RingPic extends StatelessWidget {
  const _RingPic(this.card, this.list);
  final PetCard card;
  final List<ChatStatus> list;
  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _Arcs([for (final s in list) s.seen && !s.mine ? Z.muted.withValues(alpha: .4) : Z.chatInk]),
        child: Padding(padding: const EdgeInsets.all(5), child: Container(decoration: BoxDecoration(color: Z.blueSoft, shape: BoxShape.circle), child: PetPic(photo: card.ph, k: card.k, size: _ring - 10))),
      );
}

class _Arcs extends CustomPainter {
  _Arcs(this.colors);
  final List<Color> colors;
  @override
  void paint(Canvas canvas, Size s) {
    final n = colors.length, gap = n < 2 ? 0.0 : min(.28, pi / n * .5), r = Offset.zero & s;
    for (var i = 0; i < n; i++) {
      canvas.drawArc(r.deflate(1.2), -pi / 2 + 2 * pi * i / n + gap / 2, 2 * pi / n - gap, false, Paint()
        ..color = colors[i]
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2.4);
    }
  }

  @override
  bool shouldRepaint(_Arcs o) => true;
}

/// what the new status is made of
class _Pick extends StatelessWidget {
  const _Pick();

  Future<void> add(Future<ChatFile?> Function() pick) async {
    final f = await pick();
    if (f != null) openSheet('status-add', (_) => _Add(file: f));
  }

  @override
  Widget build(BuildContext context) {
    return SheetBody(title: 'Төлөв нэмэх', children: [
      Text('Зураг, бичлэг эсвэл бичвэр. Таны найзууд 24 цагийн турш харна.', style: Z.ui(size: 13.5, color: Z.muted, height: 1.45)),
      const SizedBox(height: 14),
      Row(children: [
          for (final (i, (icon, text, go)) in <(String, String, VoidCallback)>[
            ('image', 'Зураг', () => add(pickPhoto)),
            ('camera', 'Камер', () => add(() => pickPhoto(camera: true))),
            ('video', 'Бичлэг', () => add(pickVideo)),
            ('edit', 'Бичвэр', () => openSheet('status-add', (_) => const _Add())),
          ].indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: Semantics(
                button: true,
                child: Press(
                  onTap: go,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(20)),
                    child: Column(children: [
                      Container(width: 42, height: 42, decoration: const BoxDecoration(color: Z.chatFill, shape: BoxShape.circle), alignment: Alignment.center, child: Ico(icon, size: 20, color: Colors.white)),
                      const SizedBox(height: 7),
                      Text(text, style: Z.ui(size: 12, weight: FontWeight.w700)),
                    ]),
                  ),
                ),
              ),
            ),
          ],
        ]),
    ]);
  }
}

class _Add extends StatefulWidget {
  const _Add({this.file});
  final ChatFile? file;
  @override
  State<_Add> createState() => _AddState();
}

class _AddState extends State<_Add> {
  final ctl = TextEditingController();
  late String pet = st.curPet!.id;
  bool busy = false;

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  Future<void> go() async {
    setState(() => busy = true);
    if (await st.postStatus(pet, text: ctl.text, file: widget.file)) {
      closeSheet();
      toast('Төлөв нэмэгдлээ. Найзууд тань 24 цаг харна.');
    } else if (mounted) {
      setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SheetBody(title: 'Төлөв нэмэх', onBack: openAddStatus, children: [
        if (widget.file != null) ...[FilePreview(widget.file!), const SizedBox(height: 14)],
        ZField(label: widget.file == null ? 'Юу болж байна?' : 'Тайлбар (заавал биш)', controller: ctl, lines: widget.file == null ? 4 : 1, maxLength: 300, caps: TextCapitalization.sentences, onChanged: (_) => setState(() {})),
        if (st.profiles.length > 1) ...[
          const SizedBox(height: 14),
          Text('Хэний нэрээр', style: Z.lbl()),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final p in st.profiles) Opt(label: p.name, on: pet == p.id, leading: PetPic(photo: p.photo, k: p.k, size: 28), onTap: () => setState(() => pet = p.id))]),
        ],
        const SizedBox(height: 16),
        ZButton('Нийтлэх', busy: busy, onTap: widget.file == null && ctl.text.trim().isEmpty ? null : go),
      ]);
}

/// one after another on the whole screen: tap right or left to move, hold to stop
class _Viewer extends StatefulWidget {
  const _Viewer(this.people, this.at);
  final List<List<ChatStatus>> people;
  final int at;
  @override
  State<_Viewer> createState() => _ViewerState();
}

class _ViewerState extends State<_Viewer> with SingleTickerProviderStateMixin {
  late final bar = AnimationController(vsync: this)..addStatusListener((s) => s == AnimationStatus.completed ? step(1) : null);
  late int who = widget.at;
  late int i = max(0, widget.people[widget.at].indexWhere((s) => !s.seen));
  VideoPlayerController? v;
  String? url;
  bool bad = false;
  int run = 0;

  ChatStatus get s => widget.people[who][i];

  @override
  void initState() {
    super.initState();
    open();
  }

  @override
  void dispose() {
    run++;
    v?.dispose();
    bar.dispose();
    super.dispose();
  }

  Future<void> open() async {
    final r = ++run;
    bar
      ..stop()
      ..value = 0;
    v?.dispose();
    v = null;
    url = null;
    bad = false;
    WidgetsBinding.instance.addPostFrameCallback((_) => r == run ? st.seeStatus(s) : null);
    if (s.kind == 'text') return play(5);
    final u = await st.fileUrl((s.media?['path'] ?? '').toString());
    if (r != run) return;
    setState(() {
      url = u;
      bad = u == null;
    });
    if (u == null) return;
    if (s.kind == 'image') return play(6);
    final c = VideoPlayerController.networkUrl(Uri.parse(u));
    try {
      await c.initialize();
      if (r != run) {
        unawaited(c.dispose());
        return;
      }
      setState(() => v = c);
      await c.play().catchError((_) {});
      final d = c.value.duration.inMilliseconds;
      play(d > 0 ? d / 1000 : (s.media?['dur'] as num?)?.toDouble() ?? 15);
    } catch (_) {
      if (r == run) setState(() => bad = true);
    }
  }

  void play(double sec) {
    bar.duration = Duration(milliseconds: (sec * 1000).round());
    bar.forward(from: 0);
  }

  void hold(bool on) {
    on ? bar.stop() : (bar.duration == null ? null : bar.forward());
    on ? v?.pause() : v?.play();
  }

  void step(int d) {
    if (!mounted) return;
    if (i + d >= 0 && i + d < widget.people[who].length) {
      setState(() => i += d);
    } else if (who + d >= 0 && who + d < widget.people.length) {
      setState(() {
        who += d;
        i = d > 0 ? 0 : widget.people[who].length - 1;
      });
    } else if (d > 0) {
      Navigator.of(context).maybePop();
      return;
    }
    open();
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context), list = widget.people[who], thumb = s.media?['thumb'] as String?;
    final friend = s.mine ? null : st.convoList().where((c) => c.other?.id == s.card.id).firstOrNull;
    return Material(
      color: s.kind == 'text' ? _backOf(s.id) : Colors.black,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Stack(children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => step(d.localPosition.dx < min(640, MediaQuery.sizeOf(context).width) * .3 ? -1 : 1),
                onLongPressStart: (_) => hold(true),
                onLongPressEnd: (_) => hold(false),
                onVerticalDragEnd: (d) => (d.primaryVelocity ?? 0) > 500 ? Navigator.of(context).maybePop() : null,
                child: s.kind == 'text'
                    ? Center(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 110), child: Text(s.text, textAlign: TextAlign.center, style: Z.ui(size: s.text.length > 120 ? 21 : 28, weight: FontWeight.w800, color: Colors.white, height: 1.35))))
                    : Stack(fit: StackFit.expand, children: [
                        if (bad)
                          Center(child: Text('Нээж чадсангүй.', style: Z.ui(size: 15, color: Colors.white)))
                        else if (s.kind == 'image' && url != null)
                          Image.network(url!, fit: BoxFit.contain, gaplessPlayback: true, errorBuilder: (_, _, _) => const SizedBox())
                        else if (v != null)
                          Center(child: AspectRatio(aspectRatio: v!.value.aspectRatio, child: VideoPlayer(v!)))
                        else ...[
                          if (thumb != null) Opacity(opacity: .5, child: Image.memory(base64Decode(thumb), fit: BoxFit.contain, gaplessPlayback: true)),
                          const Center(child: Spinner(color: Colors.white, size: 30)),
                        ],
                      ]),
              ),
            ),
            Positioned(
              left: 0, right: 0, top: 0,
              child: Container(
                padding: EdgeInsets.fromLTRB(14, pad.top + 10, 14, 20),
                decoration: s.kind == 'text' ? null : const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x99000000), Color(0x00000000)])),
                child: Column(children: [
                  AnimatedBuilder(
                    animation: bar,
                    builder: (_, _) => Row(children: [
                      for (var k = 0; k < list.length; k++) ...[
                        if (k > 0) const SizedBox(width: 4),
                        Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(2), child: LinearProgressIndicator(minHeight: 3, value: k < i ? 1 : k > i ? 0 : bar.value, color: Colors.white, backgroundColor: const Color(0x4DFFFFFF)))),
                      ],
                    ]),
                  ),
                  const SizedBox(height: 12),
                  Row(children: [
                    PetPic(photo: s.card.ph, k: s.card.k, size: 40),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s.mine ? 'Миний төлөв' : s.card.n, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 15, weight: FontWeight.w800, color: Colors.white)),
                        Text(ago(s.time), style: Z.ui(size: 12, color: const Color(0xCCFFFFFF))),
                      ]),
                    ),
                    if (s.mine)
                      Semantics(
                        button: true,
                        label: 'Устгах',
                        child: Press(
                          onTap: () async {
                            hold(true);
                            if (await st.dropStatus(s)) {
                              if (context.mounted) Navigator.of(context).maybePop();
                              toast('Төлөвийг устгалаа.');
                            } else {
                              hold(false);
                            }
                          },
                          child: const SizedBox(width: 44, height: 44, child: Center(child: Ico('trash', size: 21, color: Colors.white))),
                        ),
                      ),
                    Semantics(button: true, label: 'Хаах', child: Press(onTap: () => Navigator.of(context).maybePop(), child: const SizedBox(width: 44, height: 44, child: Center(child: Ico('close', size: 21, color: Colors.white))))),
                  ]),
                ]),
              ),
            ),
            Positioned(
              left: 20, right: 20, bottom: pad.bottom + 20,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (s.kind != 'text' && s.text.isNotEmpty)
                  Container(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10), decoration: BoxDecoration(color: const Color(0x99000000), borderRadius: BorderRadius.circular(18)), child: Text(s.text, textAlign: TextAlign.center, style: Z.ui(size: 15, color: Colors.white, height: 1.4))),
                if (s.mine)
                  Padding(padding: const EdgeInsets.only(top: 12), child: Text(s.views.isEmpty ? 'Одоогоор хэн ч үзээгүй' : 'Үзсэн: ${s.views.join(', ')}', textAlign: TextAlign.center, maxLines: 3, overflow: TextOverflow.ellipsis, style: Z.ui(size: 13, weight: FontWeight.w600, color: const Color(0xE6FFFFFF)))),
                if (friend != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: SizedBox(width: 170, child: ZButton('Хариулах', icon: 'chat', height: 46, onTap: () {
                      Navigator.of(context).pop();
                      openChat(friend.id);
                    })),
                  ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
