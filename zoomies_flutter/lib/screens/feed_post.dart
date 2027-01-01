import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../feed.dart';
import '../icons.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'chats.dart' show chatMenu, chatRoute, menuItem;
import 'feed.dart';
import 'feed_pet.dart';

/* ---------- one post on its own page, with its comments ---------- */
void openPost(String id, {bool write = false}) {
  feedPlaying.value = null;
  st.pendingPost = null;
  navKey.currentState?.push(chatRoute(PostPage(id, write: write)));
}

/// the post a notification's link opens (`./#post=` and its id)
String? postLink(String url) => RegExp(r'#post=([0-9a-fA-F-]{36})$').firstMatch(url)?[1]?.toLowerCase();

class PostPage extends StatefulWidget {
  const PostPage(this.id, {super.key, this.write = false});
  final String id;
  final bool write;
  @override
  State<PostPage> createState() => _PostPageState();
}

class _PostPageState extends State<PostPage> {
  final ctl = TextEditingController(), focus = FocusNode(), scroll = ScrollController();
  bool loaded = false, older = false, looked = false;
  late final Set<String> known = {for (final c in feed.comments[widget.id] ?? const <FeedComment>[]) c.id}; // these just stand there; any other grows in
  final Set<String> open = {}; // comments whose answers are all shown
  FeedComment? to; // the one being answered

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => load());
  }

  @override
  void dispose() {
    ctl.dispose();
    focus.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<bool> read({bool older = false}) => feed.loadComments(widget.id, older: older).then((m) {
        known.addAll([for (final c in feed.comments[widget.id] ?? const <FeedComment>[]) c.id]);
        return m;
      });

  Future<void> load() async {
    final more = read();
    await feed.one(widget.id);
    if (mounted) setState(() => looked = true);
    final m = await more;
    if (mounted) {
      setState(() {
        loaded = true;
        older = m;
      });
    }
  }

  void answer(FeedComment c) {
    setState(() => to = c);
    focus.requestFocus();
  }

  Future<void> send(FeedPost p) async {
    final text = ctl.text.trim(), me = st.curPet, t = to;
    if (text.isEmpty) return;
    if (me == null) return toast('Эхлээд тэжээвэр амьтнаа нэмнэ үү.');
    ctl.clear();
    setState(() {
      if (t != null) open.add(t.root.isEmpty ? t.id : t.root);
      to = null;
    });
    final bad = await feed.comment(p, me, text, to: t);
    if (bad.isEmpty || !mounted) return;
    toast(bad);
    if (ctl.text.isEmpty) {
      // the words are not lost
      ctl.text = text;
      setState(() => to = t);
    }
  }

  List<Widget> _thread(FeedPost p, FeedComment c, List<FeedComment> under) {
    final all = open.contains(c.id) || under.length <= 3, shown = all ? under : under.sublist(under.length - 2);
    Widget row(FeedComment x) => _Grow(key: ValueKey(x.id), fresh: !known.contains(x.id), follow: x.mine, child: _Comment(p, x, onAnswer: () => answer(x)));
    return [
      row(c),
      if (!all)
        Padding(
          padding: const EdgeInsets.only(left: 47, bottom: 8),
          child: Align(alignment: Alignment.centerLeft, child: _Small('Өмнөх ${under.length - shown.length} хариултыг харах', () => setState(() {
                known.addAll([for (final x in under) x.id]);
                open.add(c.id);
              }))),
        ),
      for (final x in shown) row(x),
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Z.mint,
        body: ListenableBuilder(
          listenable: Listenable.merge([feed, st]),
          builder: (context, _) {
            final p = feed.posts[widget.id], l = feed.comments[widget.id] ?? const <FeedComment>[];
            final under = <String, List<FeedComment>>{};
            for (final c in l) {
              if (c.root.isNotEmpty) (under[c.root] ??= []).add(c);
            }
            return Column(children: [
              const PageHead('Пост'),
              Expanded(
                child: p == null
                    ? (looked ? const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: EmptyNote(icon: 'feed', title: 'Пост олдсонгүй', text: 'Устсан эсвэл танд харагдахгүй болсон байна.')) : Center(child: Spinner(color: Z.pine, size: 28)))
                    : SingleChildScrollView(
                        controller: scroll,
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 608),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                              PostCard(p, full: true, onTag: openTag, onComment: focus.requestFocus),
                              const SizedBox(height: 20),
                              Text('СЭТГЭГДЭЛ', textAlign: TextAlign.center, style: Z.lbl()),
                              const SizedBox(height: 10),
                              if (older)
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: TextLink('', bold: 'Өмнөх сэтгэгдлүүд', onTap: () async {
                                    final m = await read(older: true);
                                    if (mounted) setState(() => older = m);
                                  }),
                                ),
                              if (!loaded && l.isEmpty) Padding(padding: const EdgeInsets.all(20), child: Center(child: Spinner(color: Z.pine, size: 24))),
                              if (loaded && l.isEmpty) Text('Анхны сэтгэгдлийг та бичээрэй.', textAlign: TextAlign.center, style: Z.ui(size: 14, color: Z.muted)),
                              for (final c in l)
                                if (c.root.isEmpty) ..._thread(p, c, under[c.id] ?? const []),
                            ]),
                          ),
                        ),
                      ),
              ),
              if (p != null) _input(p),
            ]);
          },
        ),
      );

  /// the shape of the chat's bar, without its violet back
  Widget _input(FeedPost p) => Padding(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 12 + (MediaQuery.viewInsetsOf(context).bottom > 0 ? 0 : MediaQuery.paddingOf(context).bottom)),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 608),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Z.ease,
                alignment: Alignment.bottomCenter,
                child: to == null
                    ? const SizedBox(width: double.infinity)
                    : Row(children: [
                        const SizedBox(width: 20),
                        Expanded(
                          child: Text.rich(
                            TextSpan(text: 'Хариулж байна: ', children: [TextSpan(text: to!.card.n, style: TextStyle(fontWeight: FontWeight.w800, color: Z.pine))]),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Z.ui(size: 13, color: Z.muted),
                          ),
                        ),
                        Semantics(button: true, label: 'Хариулахаа болих', child: Press(onTap: () => setState(() => to = null), child: SizedBox(width: 50, height: 38, child: Center(child: Ico('close', size: 15, color: Z.muted))))),
                      ]),
              ),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 50),
                    decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(25), boxShadow: Z.soft(.05)),
                    child: TextField(
                      controller: ctl,
                      focusNode: focus,
                      autofocus: widget.write,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 500,
                      textCapitalization: TextCapitalization.sentences,
                      cursorColor: Z.chatInk,
                      style: Z.ui(size: 15, height: 1.35),
                      decoration: InputDecoration(
                        hintText: to == null ? 'Сэтгэгдэл бичих…' : 'Хариу бичих…',
                        hintStyle: Z.ui(size: 15, color: Z.muted),
                        hintMaxLines: 1,
                        counterText: '',
                        isDense: true,
                        visualDensity: VisualDensity.standard,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ListenableBuilder(
                  listenable: ctl,
                  builder: (_, _) {
                    final on = ctl.text.trim().isNotEmpty;
                    return Semantics(
                      button: true,
                      enabled: on,
                      label: 'Илгээх',
                      child: Press(
                        scale: .9,
                        onTap: on ? () => send(p) : null,
                        child: Container(
                          width: 50, height: 50,
                          decoration: BoxDecoration(color: Z.card, shape: BoxShape.circle, boxShadow: Z.soft(.05)),
                          alignment: Alignment.center,
                          child: AnimatedOpacity(duration: const Duration(milliseconds: 180), opacity: on ? 1 : .55, child: Ico('fly', size: 24, color: Z.chatInk)),
                        ),
                      ),
                    );
                  },
                ),
              ]),
            ]),
          ),
        ),
      );
}

/// a comment that has just come: makes room for itself, then fades and slides in. With [follow] the page goes along to it
class _Grow extends StatefulWidget {
  const _Grow({super.key, required this.fresh, required this.follow, required this.child});
  final bool fresh, follow;
  final Widget child;
  @override
  State<_Grow> createState() => _GrowState();
}

class _GrowState extends State<_Grow> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(milliseconds: 520), value: widget.fresh ? 0 : 1);
  late final room = CurvedAnimation(parent: c, curve: const Interval(0, .7, curve: Curves.easeOutCubic));
  late final show = CurvedAnimation(parent: c, curve: const Interval(.25, 1, curve: Curves.easeOutCubic));

  @override
  void initState() {
    super.initState();
    if (widget.fresh) WidgetsBinding.instance.addPostFrameCallback((_) => go());
  }

  Future<void> go() async {
    if (!mounted) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      c.value = 1;
      if (widget.follow) WidgetsBinding.instance.addPostFrameCallback((_) => near());
      return;
    }
    if (widget.follow) {
      await near(const Duration(milliseconds: 260));
      if (!mounted) return;
      c.addListener(() => WidgetsBinding.instance.addPostFrameCallback((_) => near()));
    }
    unawaited(c.forward());
  }

  Future<void> near([Duration d = Duration.zero]) async {
    if (mounted) await Scrollable.ensureVisible(context, duration: d, curve: Z.ease, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
  }

  @override
  void dispose() {
    room.dispose();
    show.dispose();
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizeTransition(
        sizeFactor: room,
        alignment: Alignment.topCenter,
        child: FadeTransition(
          opacity: show,
          child: SlideTransition(position: Tween(begin: const Offset(0, .35), end: Offset.zero).animate(show), child: ScaleTransition(scale: Tween(begin: .94, end: 1.0).animate(show), alignment: Alignment.topLeft, child: widget.child)),
        ),
      );
}

/// small words to tap under a comment
class _Small extends StatelessWidget {
  const _Small(this.text, this.onTap);
  final String text;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: Press(onTap: onTap, child: Padding(padding: const EdgeInsets.fromLTRB(6, 5, 10, 9), child: Text(text, style: Z.ui(size: 12.5, weight: FontWeight.w800, color: Z.chatInk)))),
      );
}

class _Comment extends StatelessWidget {
  const _Comment(this.p, this.c, {required this.onAnswer});
  final FeedPost p;
  final FeedComment c;
  final VoidCallback onAnswer;
  @override
  Widget build(BuildContext context) {
    final under = c.root.isNotEmpty;
    return Padding(
      padding: EdgeInsets.only(left: under ? 47 : 0, bottom: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Semantics(button: true, label: c.card.n, child: Press(onTap: () => openPetPage(c.card.id, card: c.card), child: SquarePic(c.card, size: under ? 30 : 38))),
        const SizedBox(width: 9),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              padding: const EdgeInsets.fromLTRB(14, 9, 14, 11),
              decoration: BoxDecoration(color: c.mine ? Z.blueSoft : Z.card, borderRadius: const BorderRadius.only(topLeft: Radius.circular(6), topRight: Radius.circular(18), bottomLeft: Radius.circular(18), bottomRight: Radius.circular(18))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text.rich(
                  TextSpan(text: c.card.n, children: [if (c.handle.isNotEmpty) TextSpan(text: '  @${c.handle}', style: TextStyle(fontWeight: FontWeight.w600, color: Z.muted))]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Z.ui(size: 13, weight: FontWeight.w800, color: Z.pine),
                ),
                const SizedBox(height: 2),
                if (c.to.isEmpty) Text(c.text, style: Z.ui(size: 14, height: 1.42)) else Text.rich(TextSpan(children: [TextSpan(text: '${c.to} ', style: TextStyle(fontWeight: FontWeight.w700, color: Z.chatInk)), TextSpan(text: c.text)]), style: Z.ui(size: 14, height: 1.42)),
              ]),
            ),
            Row(children: [
              const SizedBox(width: 6),
              Flexible(child: Padding(padding: const EdgeInsets.only(top: 5, bottom: 9), child: Text(c.sending ? 'Илгээж байна…' : ago(c.time), maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 12, weight: FontWeight.w600, color: Z.muted)))),
              const SizedBox(width: 6),
              if (!c.sending) _Small('Хариулах', onAnswer),
            ]),
          ]),
        ),
        if (c.sending) const SizedBox(width: 40) else DotsBtn(label: 'Сэтгэгдлийн цэс', onTap: (x, at) => _commentMenu(x, at, p, c)),
      ]),
    );
  }
}

/* ---------- menus, report, block ---------- */

/// the page of a post that is gone closes itself; a list stays
void _leave(String post) => navKey.currentState?.popUntil((r) => r.isFirst || feed.posts.containsKey(post));

Future<void> postMenu(BuildContext context, Offset at, FeedPost p) async {
  final on = feed.follows(p.card.id);
  final v = await chatMenu(context, at, [
    if (!p.mine) menuItem('follow', on ? 'close' : 'plus', on ? 'Дагахаа болих' : 'Дагах'),
    menuItem('save', 'bookmark', p.saved ? 'Хадгалснаас хасах' : 'Хадгалах'),
    if (!p.mine) ...[
      menuItem('report', 'flag', 'Гомдол мэдүүлэх'),
      menuItem('block', 'block', 'Блоклох', Z.dangerInk),
    ] else
      menuItem('drop', 'trash', 'Устгах', Z.dangerInk),
  ]);
  switch (v) {
    case 'follow':
      await feed.follow(p.card.id, !on);
    case 'save':
      await feed.save(p);
    case 'report':
      openSheet('report', (_) => _FeedReport(p, null));
    case 'block':
      openSheet('block', (_) => BlockSheet(p.card));
    case 'drop':
      openSheet('drop', (_) => _DropPost(p));
  }
}

Future<void> _commentMenu(BuildContext context, Offset at, FeedPost p, FeedComment c) async {
  final v = await chatMenu(context, at, [
    if (!c.mine) ...[
      menuItem('report', 'flag', 'Гомдол мэдүүлэх'),
      menuItem('block', 'block', 'Блоклох', Z.dangerInk),
    ],
    if (c.canDrop) menuItem('drop', 'trash', 'Устгах', Z.dangerInk),
  ]);
  switch (v) {
    case 'report':
      openSheet('report', (_) => _FeedReport(p, c));
    case 'block':
      openSheet('block', (_) => BlockSheet(c.card));
    case 'drop':
      toast(await feed.dropComment(p, c) ? 'Сэтгэгдлийг устгалаа.' : 'Устгаж чадсангүй. Дахин оролдоно уу.');
  }
}

/// a tap is enough to delete in the newsfeed; a whole post asks once, since its comments go with it
class _DropPost extends StatefulWidget {
  const _DropPost(this.p);
  final FeedPost p;
  @override
  State<_DropPost> createState() => _DropPostState();
}

class _DropPostState extends State<_DropPost> {
  bool busy = false;
  @override
  Widget build(BuildContext context) => SheetBody(title: 'Постыг устгах уу?', children: [
        ZButton('Устгах', icon: 'trash', kind: BtnKind.danger, busy: busy, onTap: () async {
          setState(() => busy = true);
          final ok = await feed.drop(widget.p);
          if (ok) {
            closeSheet();
            _leave(widget.p.id);
            return toast('Постыг устгалаа.');
          }
          if (mounted) setState(() => busy = false);
          toast('Устгаж чадсангүй. Дахин оролдоно уу.');
        }),
        const SizedBox(height: 8),
        const ZButton('Болих', kind: BtnKind.ghost, onTap: closeSheet),
      ]);
}

class BlockSheet extends StatefulWidget {
  const BlockSheet(this.card, {super.key});
  final PetCard card;
  @override
  State<BlockSheet> createState() => _BlockSheetState();
}

class _BlockSheetState extends State<BlockSheet> {
  bool busy = false;
  @override
  Widget build(BuildContext context) => SheetBody(title: '${widget.card.n}-ийн эзнийг блоклох уу?', children: [
        Text('Та хоёр бие биеийнхээ пост, сэтгэгдлийг харахгүй болно. Амьтад чинь найзууд байсан бол найзаас хасагдаж, чат устана. Нөгөө талд мэдэгдэхгүй.', style: Z.ui(size: 14, color: Z.muted, height: 1.5)),
        const SizedBox(height: 18),
        ZButton('Блоклох', icon: 'block', kind: BtnKind.danger, busy: busy, onTap: () async {
          setState(() => busy = true);
          if (await feed.block(widget.card.id)) {
            closeSheet();
            navKey.currentState?.popUntil((r) => r.isFirst);
            toast('Блоклолоо.');
          } else if (mounted) {
            setState(() => busy = false);
            toast('Болсонгүй. Дахин оролдоно уу.');
          }
        }),
        const SizedBox(height: 8),
        const ZButton('Болих', kind: BtnKind.ghost, onTap: closeSheet),
      ]);
}

class _FeedReport extends StatefulWidget {
  const _FeedReport(this.p, this.c);
  final FeedPost p;
  final FeedComment? c;
  @override
  State<_FeedReport> createState() => _FeedReportState();
}

class _FeedReportState extends State<_FeedReport> {
  static const reasons = [('rude', 'Доромжлол, заналхийлэл'), ('spam', 'Спам, сурталчилгаа'), ('fraud', 'Луйвар'), ('sexual', 'Бэлгийн агуулга'), ('other', 'Бусад')];
  final note = TextEditingController();
  String reason = '';
  bool block = false, busy = false;

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SheetBody(title: 'Гомдол мэдүүлэх', children: [
        Text(widget.c == null ? 'Энэ пост юугаараа буруу вэ?' : 'Энэ сэтгэгдэл юугаараа буруу вэ?', style: Z.ui(size: 14, weight: FontWeight.w600, color: Z.muted)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final (k, t) in reasons) Opt(label: t, on: reason == k, onTap: () => setState(() => reason = k))]),
        const SizedBox(height: 16),
        ZField(label: 'Нэмэлт тайлбар (заавал биш)', controller: note, lines: 3, maxLength: 500, caps: TextCapitalization.sentences),
        const SizedBox(height: 4),
        SwitchRow(icon: const Ico('block', size: 20), title: 'Мөн блоклох', sub: block ? 'Та хоёр бие биенээ харахгүй болно' : 'Юу ч өөрчлөгдөхгүй', value: block, onChanged: (v) => setState(() => block = v)),
        const SizedBox(height: 12),
        Text('Гомдлыг Zoomies-ийн админ үзнэ. Гаргасныг тань нөгөө талд мэдэгдэхгүй.', style: Z.ui(size: 12.5, color: Z.muted, height: 1.45)),
        const SizedBox(height: 16),
        ZButton('Илгээх', icon: 'flag', busy: busy, onTap: reason.isEmpty ? null : () async {
          setState(() => busy = true);
          final bad = await feed.report(widget.p, widget.c, reason, note.text.trim(), block);
          if (bad.isEmpty) {
            closeSheet();
            if (block) navKey.currentState?.popUntil((r) => r.isFirst);
            toast(block ? 'Гомдлыг илгээж, блоклолоо. Бид шалгана.' : 'Гомдлыг илгээлээ. Бид шалгана.');
          } else if (mounted) {
            setState(() => busy = false);
            toast(bad);
          }
        }),
      ]);
}

/// "1,2 мянга" for big numbers
String shortCount(int n) => n < 1000 ? '$n' : n < 1000000 ? '${num0(n / 1000, n < 10000 ? 1 : 0)}К' : '${num0(n / 1000000, 1)}С';

double clampRatio(double r) => min(1.5, max(.66, r));
