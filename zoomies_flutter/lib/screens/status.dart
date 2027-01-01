import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../chat_media.dart';
import '../icons.dart';
import '../models.dart';
import '../status_look.dart';
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import '../widgets/hold_button.dart';
import 'chat.dart';
import 'chats.dart';
import 'status_edit.dart';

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
  const StatusRow({super.key, this.plus});
  final Color? plus; // the back of the first circle: white on a grey page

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
              decoration: BoxDecoration(color: plus ?? (Z.dark ? Z.card : const Color(0xFFF1F1F4)), shape: BoxShape.circle),
              alignment: Alignment.center,
              child: Ico('plus', size: 22, color: Z.pine),
            ),
          ),
          for (final (i, l) in people.indexed)
            _one(l.first.mine ? 'Миний төлөв' : l.last.card.n, () => navKey.currentState?.push(chatRoute(StatusViewer(people, i))), _RingPic(l.last.card, l), fresh: !l.first.mine && l.any((s) => !s.seen)),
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
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Container(decoration: BoxDecoration(color: Z.blueSoft, shape: BoxShape.circle), child: PetPic(photo: card.ph, k: card.k, size: _ring - 10)),
        ),
      );
}

class _Arcs extends CustomPainter {
  _Arcs(this.colors);
  final List<Color> colors;
  @override
  void paint(Canvas canvas, Size s) {
    final n = colors.length, gap = n < 2 ? 0.0 : min(.28, pi / n * .5), r = Offset.zero & s;
    for (var i = 0; i < n; i++) {
      final pen = Paint()
        ..color = colors[i]
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2.4;
      canvas.drawArc(r.deflate(1.2), -pi / 2 + 2 * pi * i / n + gap / 2, 2 * pi / n - gap, false, pen);
    }
  }

  @override
  bool shouldRepaint(_Arcs o) => true;
}

void _edit(ChatFile? f) {
  closeSheet();
  navKey.currentState?.push(chatRoute(StatusEditor(file: f)));
}

/// what the new status is made of
class _Pick extends StatelessWidget {
  const _Pick();

  Future<void> add(Future<ChatFile?> Function() pick) async {
    final f = await pick();
    if (f != null) _edit(f);
  }

  @override
  Widget build(BuildContext context) {
    return SheetBody(title: 'Төлөв нэмэх', children: [
      Text('Зураг, бичлэг дээрээ бичиж, найзуудтайгаа хуваалцаарай. 24 цагийн турш харагдана.', style: Z.ui(size: 13.5, color: Z.muted, height: 1.45)),
      const SizedBox(height: 14),
      Row(children: [
          for (final (i, (icon, text, back, go)) in <(String, String, int, VoidCallback)>[
            ('image', 'Зураг', 0, () => add(pickPhoto)),
            ('camera', 'Камер', 5, () => add(() => pickPhoto(camera: true))),
            ('video', 'Бичлэг', 4, () => add(pickVideo)),
            ('type', 'Бичвэр', 6, () => _edit(null)),
          ].indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: Semantics(
                button: true,
                child: Press(
                  onTap: go,
                  child: Container(
                    height: 136,
                    padding: const EdgeInsets.fromLTRB(6, 12, 6, 12),
                    decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: statusBacks[back]), borderRadius: BorderRadius.circular(22)),
                    child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Container(width: 46, height: 46, decoration: const BoxDecoration(color: Color(0x40FFFFFF), shape: BoxShape.circle), alignment: Alignment.center, child: Ico(icon, size: 22, color: Colors.white)),
                      FittedBox(fit: BoxFit.scaleDown, child: Text(text, style: Z.ui(size: 13.5, weight: FontWeight.w800, color: Colors.white))),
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

/// what one status needs while it is on the screen; it lives a little longer than its turn, until the next has faded in over it
class _Turn {
  _Turn(this.s, TickerProvider by) : bar = AnimationController(vsync: by);
  final ChatStatus s;
  final AnimationController bar; // how much of its time has passed
  VideoPlayerController? v;
  String? url;
  bool bad = false;

  void dispose() {
    bar.dispose();
    v?.dispose();
  }
}

/// Statuses one after another on a 9:16 card, after React Bits' Story Player: thin bars for the time on top, the name
/// and the time beside the picture, and a soft blur from one to the next.
/// Tap right or left to move, hold or press the button to stop, pull down to close.
class StatusViewer extends StatefulWidget {
  const StatusViewer(this.people, this.at, {super.key});
  final List<List<ChatStatus>> people;
  final int at;
  @override
  State<StatusViewer> createState() => _StatusViewerState();
}

class _StatusViewerState extends State<StatusViewer> with TickerProviderStateMixin {
  static const _soft = Duration(milliseconds: 520);
  late final intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 620));
  late int who = widget.at;
  late int i = max(0, widget.people[widget.at].indexWhere((s) => !s.seen));
  late _Turn now;
  final old = <_Turn>{};
  final keys = FocusNode();
  bool paused = false, held = false, begun = false;

  bool get still => MediaQuery.disableAnimationsOf(context);

  @override
  void initState() {
    super.initState();
    now = open();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (begun) return;
    begun = true;
    still ? intro.value = 1 : intro.forward();
  }

  @override
  void dispose() {
    for (final t in [now, ...old]) {
      t.dispose();
    }
    intro.dispose();
    keys.dispose();
    super.dispose();
  }

  _Turn open() {
    final t = _Turn(widget.people[who][i], this);
    t.bar.addStatusListener((s) => s == AnimationStatus.completed && t == now ? step(1) : null);
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted && t == now ? st.seeStatus(t.s) : null);
    load(t);
    return t;
  }

  Future<void> load(_Turn t) async {
    final s = t.s;
    bool gone() => !mounted || t != now;
    if (s.kind == 'text') {
      await Future<void>.value(); // after it has become [now]
      return gone() ? null : play(t, s.text.length > 120 ? 8 : 5);
    }
    final u = await st.fileUrl((s.media?['path'] ?? '').toString());
    if (gone()) return;
    setState(() {
      t.url = u;
      t.bad = u == null;
    });
    if (u == null) return;
    if (s.kind == 'image') return play(t, 6);
    final c = VideoPlayerController.networkUrl(Uri.parse(u));
    try {
      await c.initialize();
      if (gone()) return unawaited(c.dispose());
      setState(() => t.v = c);
      if (!paused && !held) await c.play().catchError((_) {});
      if (gone()) return;
      final d = c.value.duration.inMilliseconds;
      play(t, d > 0 ? d / 1000 : (s.media?['dur'] as num?)?.toDouble() ?? 15);
    } catch (_) {
      if (!gone()) setState(() => t.bad = true);
    }
  }

  void play(_Turn t, double sec) {
    t.bar.duration = Duration(milliseconds: (sec * 1000).round());
    if (!paused && !held) t.bar.forward();
  }

  void go() {
    final stop = paused || held;
    stop ? now.bar.stop() : (now.bar.duration == null ? null : now.bar.forward());
    stop ? now.v?.pause() : now.v?.play();
  }

  void hold(bool on) {
    held = on;
    go();
  }

  void pause() {
    setState(() => paused = !paused);
    go();
  }

  void step(int d) {
    if (!mounted) return;
    if (i + d >= 0 && i + d < widget.people[who].length) {
      i += d;
    } else if (who + d >= 0 && who + d < widget.people.length) {
      who += d;
      i = d > 0 ? 0 : widget.people[who].length - 1;
    } else if (d > 0) {
      Navigator.of(context).maybePop();
      return;
    }
    final last = now;
    last.bar.stop();
    last.v?.pause();
    old.add(last);
    Future.delayed(_soft + const Duration(milliseconds: 200), () {
      if (old.remove(last) && mounted) last.dispose();
    });
    setState(() {
      paused = held = false;
      now = open();
    });
  }

  KeyEventResult key(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowRight) {
      step(1);
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      step(-1);
    } else if (k == LogicalKeyboardKey.space) {
      pause();
    } else if (k == LogicalKeyboardKey.escape) {
      Navigator.of(context).maybePop();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  /// a photo fills the card if little of it is lost that way; words were placed on the whole of it, so then it stays whole
  BoxFit _fit(ChatStatus s) {
    final w = (s.media?['w'] as num?)?.toDouble() ?? 0, h = (s.media?['h'] as num?)?.toDouble() ?? 0;
    if (s.look != null || w <= 0 || h <= 0) return BoxFit.contain;
    final r = (w / h) / (stageW / stageH);
    return min(r, 1 / r) >= .7 ? BoxFit.cover : BoxFit.contain;
  }

  Widget _media(_Turn t) {
    final s = t.s, thumb = s.media?['thumb'] as String?, fit = _fit(s);
    if (t.bad) return Center(child: Text('Нээж чадсангүй.', style: Z.ui(size: 15, color: Colors.white)));
    if (s.kind == 'image' && t.url != null) {
      return Image.network(t.url!, fit: fit, width: double.infinity, height: double.infinity, gaplessPlayback: true, errorBuilder: (_, _, _) => const SizedBox());
    }
    final v = t.v;
    if (v != null) {
      final box = SizedBox(width: v.value.aspectRatio * 100, height: 100, child: VideoPlayer(v));
      return fit == BoxFit.cover ? FittedBox(fit: fit, clipBehavior: Clip.hardEdge, child: box) : Center(child: AspectRatio(aspectRatio: v.value.aspectRatio, child: VideoPlayer(v)));
    }
    return Stack(fit: StackFit.expand, children: [
      if (thumb != null) Opacity(opacity: .5, child: Image.memory(base64Decode(thumb), fit: fit, gaplessPlayback: true)),
      const Center(child: Spinner(color: Colors.white, size: 30)),
    ]);
  }

  /// the picture or the words of one status
  Widget _slide(_Turn t) {
    final s = t.s, look = s.look, words = s.kind == 'text';
    return Stack(key: ObjectKey(t), fit: StackFit.expand, children: [
      if (words && look == null) ColoredBox(color: _backOf(s.id)) else StatusBack(thumb: s.media?['thumb'] as String?, back: words ? look!.back : null),
      if (look != null)
        StatusStage(media: words ? null : _media(t), texts: look.texts)
      else if (words)
        Center(child: Padding(padding: const EdgeInsets.fromLTRB(26, 76, 26, 40), child: FittedBox(fit: BoxFit.scaleDown, child: SizedBox(width: 300, child: Text(s.text, textAlign: TextAlign.center, style: Z.ui(size: s.text.length > 120 ? 20 : 27, weight: FontWeight.w800, color: Colors.white, height: 1.35))))))
      else ...[
        _media(t),
        if (s.text.isNotEmpty)
          Align(
            alignment: Alignment.bottomLeft,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(18, 60, 18, 20),
              decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xB3000000)])),
              child: Text(s.text, maxLines: 6, overflow: TextOverflow.ellipsis, style: Z.ui(size: s.text.length > 60 ? 15 : 18, weight: FontWeight.w800, color: Colors.white, height: 1.35, spacing: -.2)),
            ),
          ),
      ],
    ]);
  }

  /// the one leaving blurs away under the one that comes out of a blur
  Widget _blur(Widget child, Animation<double> a) => AnimatedBuilder(
        animation: a,
        builder: (_, child) {
          final leaving = a.status == AnimationStatus.reverse, v = a.value, blur = (1 - v) * 18;
          return Opacity(
            opacity: leaving ? 1 : Curves.easeOut.transform(v),
            child: Transform.scale(scale: leaving ? 1 : 1.05 - .05 * Curves.easeOutCubic.transform(v), child: ImageFiltered(enabled: blur > .2, imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur, tileMode: TileMode.clamp), child: child)),
          );
        },
        child: child,
      );

  Widget _glass(String icon, String label, VoidCallback onTap) => Semantics(
        button: true,
        label: label,
        child: Press(
          onTap: onTap,
          scale: .88,
          child: SizedBox(
            width: 42, height: 44,
            child: Center(child: Container(width: 34, height: 34, decoration: const BoxDecoration(color: Color(0x47FFFFFF), shape: BoxShape.circle), alignment: Alignment.center, child: Ico(icon, size: 16, color: Colors.white))),
          ),
        ),
      );

  /// "3 цаг" beside the name
  static String _ago(int t) {
    final m = (DateTime.now().millisecondsSinceEpoch - t) ~/ 60000;
    return m < 1 ? 'сая' : m < 60 ? '$m мин' : m < 1440 ? '${m ~/ 60} цаг' : '${m ~/ 1440} өдөр';
  }

  Widget _head(ChatStatus s, int count, bool narrow) => Container(
        padding: const EdgeInsets.fromLTRB(14, 11, 8, 26),
        decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x80000000), Color(0x00000000)])),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: AnimatedBuilder(
              animation: Listenable.merge([now.bar, intro]),
              builder: (_, _) => Row(children: [
                for (var k = 0; k < count; k++) ...[
                  if (k > 0) const SizedBox(width: 4),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      heightFactor: 1,
                      child: FractionallySizedBox(
                        widthFactor: Curves.easeOutCubic.transform(intro.value),
                        child: ClipRRect(borderRadius: BorderRadius.circular(2), child: LinearProgressIndicator(minHeight: 3, value: k < i ? 1 : k > i ? 0 : now.bar.value, color: Colors.white, backgroundColor: const Color(0x59FFFFFF))),
                      ),
                    ),
                  ),
                ],
              ]),
            ),
          ),
          const SizedBox(height: 5),
          Row(children: [
            Container(decoration: BoxDecoration(color: Z.blueSoft, shape: BoxShape.circle), child: PetPic(photo: s.card.ph, k: s.card.k, size: 32)),
            const SizedBox(width: 9),
            Expanded(
              child: Row(children: [
                Flexible(child: Text(s.mine ? 'Миний төлөв' : s.card.n, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 14, weight: FontWeight.w800, color: Colors.white))),
                if (!narrow) ...[
                  const SizedBox(width: 7),
                  Text(_ago(s.time), semanticsLabel: ago(s.time), style: Z.ui(size: 12.5, weight: FontWeight.w600, color: const Color(0xCCFFFFFF))),
                ],
              ]),
            ),
            _glass(paused ? 'play' : 'pause', paused ? 'Үргэлжлүүлэх' : 'Түр зогсоох', pause),
            _glass('close', 'Хаах', () => Navigator.of(context).maybePop()),
          ]),
        ]),
      );

  /// under the card: who has seen mine and the bin, or an answer to a friend
  Widget _foot(ChatStatus s) {
    if (s.mine) {
      return Row(children: [
        const Ico('eye', size: 19, color: Color(0xCCFFFFFF)),
        const SizedBox(width: 9),
        Expanded(child: Text(s.views.isEmpty ? 'Одоогоор хэн ч үзээгүй' : 'Үзсэн: ${s.views.join(', ')}', maxLines: 2, overflow: TextOverflow.ellipsis, style: Z.ui(size: 13, weight: FontWeight.w600, color: const Color(0xE6FFFFFF), height: 1.35))),
        HoldIcon(
          icon: 'trash',
          label: 'Төлөвийг устгах',
          tip: 'Устгах бол дараад 2 секунд барина уу.',
          size: 44,
          iconSize: 20,
          color: Colors.white,
          back: const Color(0x29FFFFFF),
          onTouch: hold,
          onHold: () async {
            if (await st.dropStatus(s)) {
              if (mounted) Navigator.of(context).maybePop();
              toast('Төлөвийг устгалаа.');
            } else if (mounted) {
              hold(false);
            }
          },
        ),
      ]);
    }
    final friend = st.convoList().where((c) => c.other?.id == s.card.id).firstOrNull;
    if (friend == null) return const SizedBox();
    return Center(
      child: SizedBox(
        width: 190,
        child: ZButton('Хариулах', icon: 'chat', height: 46, onTap: () {
          Navigator.of(context).pop();
          openChat(friend.id);
        }),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context), s = now.s;
    const side = 10.0, foot = 68.0;
    return Material(
      color: const Color(0xFF05081A),
      child: Focus(
        focusNode: keys,
        autofocus: true,
        onKeyEvent: key,
        child: Padding(
          padding: EdgeInsets.fromLTRB(side, pad.top + 8, side, pad.bottom + 4),
          child: LayoutBuilder(builder: (context, c) {
            final w = max(0.0, min(c.maxWidth, (c.maxHeight - foot) * stageW / stageH));
            return AnimatedBuilder(
              animation: intro,
              builder: (_, child) {
                final v = Curves.easeOutCubic.transform(intro.value);
                return Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 44 * (1 - v)), child: Transform.scale(scale: .95 + .05 * v, child: child)));
              },
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                SizedBox(
                  width: w, height: w * stageH / stageW,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (d) => step(d.localPosition.dx < w * .3 ? -1 : 1),
                      onLongPressStart: (_) => hold(true),
                      onLongPressEnd: (_) => hold(false),
                      onVerticalDragEnd: (d) => (d.primaryVelocity ?? 0) > 500 ? Navigator.of(context).maybePop() : null,
                      child: Stack(fit: StackFit.expand, children: [
                        AnimatedSwitcher(
                          duration: still ? Duration.zero : _soft,
                          layoutBuilder: (child, before) => Stack(fit: StackFit.expand, children: [...before, ?child]),
                          transitionBuilder: _blur,
                          child: _slide(now),
                        ),
                        Positioned(left: 0, right: 0, top: 0, child: _head(s, widget.people[who].length, w < 250)),
                      ]),
                    ),
                  ),
                ),
                SizedBox(width: max(0, w - 8), height: foot, child: _foot(s)),
              ]),
            );
          }),
        ),
      ),
    );
  }
}
