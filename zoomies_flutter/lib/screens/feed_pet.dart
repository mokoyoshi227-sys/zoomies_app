import 'dart:math';

import 'package:flutter/services.dart' show TextEditingValue, TextInputFormatter, TextSelection;
import 'package:material_ui/material_ui.dart';

import '../feed.dart';
import '../icons.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/bell_toggle.dart';
import '../widgets/common.dart';
import 'chat.dart' show openBlock, openChat, openReport;
import 'chats.dart' show chatMenu, chatRoute, menuItem;
import 'feed.dart';
import 'feed_new.dart';
import 'feed_post.dart';
import 'home.dart' show openViewer;

/* ---------- a pet's page: its photo on top, a white sheet over it with the counts, a line about it and its posts ---------- */
void openPetPage(String id, {PetCard? card}) {
  feedPlaying.value = null;
  navKey.currentState?.push(chatRoute(PetPage(id, card: card)));
}

typedef Friend = ({String req, PetCard card, String my, String since});

/// this pet is a friend of one of mine: whose, and since when
Friend? friendOf(String pet) {
  for (final my in {?st.curPet, ...st.profiles}) {
    for (final (r, f) in st.friendsOf(my.id).friends) {
      if (f.id == pet) return (req: r['id'].toString(), card: f, my: my.name, since: (r['responded_at'] ?? r['created_at'] ?? '').toString());
    }
  }
  return null;
}

class PetPage extends StatefulWidget {
  const PetPage(this.id, {super.key, this.card});
  final String id;
  final PetCard? card;
  @override
  State<PetPage> createState() => _PetPageState();
}

class _PetPageState extends State<PetPage> {
  bool? open = true; // false = it may not be opened, null = no connection
  String get key => 'pet:${widget.id}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => load());
  }

  Future<void> load() async {
    feed.load(key);
    final ok = await feed.loadPet(widget.id);
    if (mounted) setState(() => open = ok);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Z.card,
        body: ListenableBuilder(listenable: Listenable.merge([feed, st]), builder: (context, _) => LayoutBuilder(builder: _page)),
      );

  Widget _page(BuildContext context, BoxConstraints box) {
    final x = feed.pets[widget.id], fr = friendOf(widget.id), card = x?.card ?? widget.card ?? fr?.card, pad = MediaQuery.paddingOf(context);
    final bare = card != null && card.ph.isEmpty; // without a photo the top is lower
    final top = min(box.maxHeight * (bare ? .34 : .46), min(box.maxWidth, 640.0) * (bare ? .74 : 1.02)), list = feed.of(key), l = feed.list(key);
    final gone = x == null && open != true && fr == null;
    return Stack(children: [
      // the photo stays; the sheet slides over it
      Positioned(
        left: 0, right: 0, top: 0, height: top + 34,
        child: ColoredBox(
          color: Z.blueSoft,
          child: card == null
              ? null
              : card.ph.isNotEmpty
                  ? netOrData(card.ph, fallback: Center(child: PetTypePic(card.k, size: top * .6)))
                  : Padding(padding: EdgeInsets.only(top: pad.top), child: Center(child: PetTypePic(card.k, size: top * .62))),
        ),
      ),
      NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.extentAfter < 900) feed.load(key, more: true);
          return false;
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          child: Column(children: [
            GestureDetector(behavior: HitTestBehavior.opaque, onTap: card == null || card.ph.isEmpty ? null : () => showPhoto(card), child: SizedBox(height: top, width: double.infinity)),
            Container(
              width: double.infinity,
              constraints: BoxConstraints(minHeight: box.maxHeight - top),
              decoration: BoxDecoration(color: Z.card, borderRadius: const BorderRadius.vertical(top: Radius.circular(34)), boxShadow: [BoxShadow(color: Z.shade(.1), blurRadius: 22, offset: const Offset(0, -6))]),
              child: Align(
                alignment: Alignment.topCenter, // a short page begins at the top of the sheet too
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(20, 24, 20, 100 + pad.bottom),
                    child: gone
                        ? EmptyNote(icon: open == null ? 'feed' : 'paw', title: open == null ? 'Ачаалж чадсангүй' : 'Профайл нээгдэхгүй байна', text: open == null ? 'Интернэт холболтоо шалгаад дахин нээнэ үү.' : 'Энэ амьтан пост хийгээгүй эсвэл танд харагдахгүй болсон байна.')
                        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [..._about(x, card, fr), ..._posts(l, list, x)]),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
      Positioned(
        left: 16, right: 16, top: pad.top + 12,
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          _Round(icon: 'left', label: 'Буцах', onTap: () => Navigator.of(context).maybePop()),
          if (x != null || fr != null) DotsBtn(label: 'Цэс', onTap: (c, at) => _petMenu(c, at, x, fr), child: _disc('dots')),
        ]),
      ),
      if (x != null || (fr != null && st.hasChat))
        Positioned(
          left: 0, right: 0, bottom: 0,
          child: Container(
            padding: EdgeInsets.fromLTRB(20, 22, 20, 16 + pad.bottom),
            decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Z.card.withValues(alpha: 0), Z.card, Z.card], stops: const [0, .42, 1])),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 600), child: fr != null && st.hasChat ? _friendBtns(x, fr) : x!.mine ? _Wide('Пост хийх', icon: 'plus', on: true, onTap: () => openCompose(pet: widget.id)) : _follow(x)),
            ),
          ),
        ),
    ]);
  }

  Widget _follow(FeedPet x, {bool quiet = false}) {
    final on = feed.follows(widget.id);
    return BellToggle(height: 56, radius: 28, quiet: quiet, on: on, label: on ? 'Дагалаа' : 'Дагах', onTap: () => feed.follow(widget.id, !on));
  }

  Widget _friendBtns(FeedPet? x, Friend fr) => Row(children: [
        if (x != null) ...[
          Expanded(child: _follow(x, quiet: true)),
          const SizedBox(width: 10),
        ],
        Expanded(child: _Wide('Чатлах', icon: 'chat', on: true, onTap: () => openChat(fr.req))),
      ]);

  void showPhoto(PetCard c) => openViewer(c.ph, c.n);

  List<Widget> _about(FeedPet? x, PetCard? c, Friend? fr) {
    final h = x?.handle ?? '', pick = x != null && x.mine && feed.names;
    final facts = [if (c != null) kindOf(c), if (c != null && isDate(c.b)) ageText(c.b), if (c != null && c.s.isNotEmpty) c.s].join(' · ');
    return [
      Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(child: Text(c?.n ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: Z.ui(size: 30, weight: FontWeight.w800, color: Z.pine, spacing: -1, height: 1.15))),
        const SizedBox(width: 12),
        if (h.isNotEmpty || pick)
          Flexible(
            flex: 0,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 170),
              child: Semantics(
                button: pick,
                child: Press(
                  onTap: pick ? () => openHandle(x.card.id, x.card.n, now: h) : null,
                  child: SizedBox(
                    height: 44,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [Ico('fly', size: 17, color: Z.chatInk), const SizedBox(width: 6), Flexible(child: Text(h.isEmpty ? '@нэр сонгох' : '@$h', maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 14, weight: FontWeight.w700, color: Z.chatInk)))]),
                  ),
                ),
              ),
            ),
          ),
      ]),
      if (facts.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3), child: Text(facts, style: Z.ui(size: 13.5, color: Z.muted))),
      if (fr != null)
        Padding(
          padding: const EdgeInsets.only(top: 9),
          child: Row(children: [
            Ico('heartF', size: 15, color: Z.chatInk),
            const SizedBox(width: 7),
            Expanded(child: Text([if (fr.since.length >= 10) '${fr.my}, ${fr.card.n} хоёр ${prettyDate(fr.since.substring(0, 10))}-нд найз болсон' else '${fr.my}, ${fr.card.n} хоёр найзууд', if (fr.card.o.isNotEmpty) 'эзэн: ${fr.card.o}'].join(' · '), maxLines: 2, overflow: TextOverflow.ellipsis, style: Z.ui(size: 13, weight: FontWeight.w700, color: Z.pine))),
          ]),
        ),
      const SizedBox(height: 18),
      Row(children: [
        for (final (i, (n, t)) in [(x?.posts ?? 0, 'Пост'), (x?.followers ?? 0, 'Дагагч'), (x?.following ?? 0, 'Дагасан')].indexed) ...[
          if (i > 0) Container(width: 1, height: 30, color: Z.line),
          Expanded(
            child: Column(children: [
              Text(x == null ? '–' : shortCount(n), style: Z.ui(size: 20, weight: FontWeight.w800, color: Z.pine, height: 1.2)),
              Text(t, style: Z.ui(size: 12.5, color: Z.muted)),
            ]),
          ),
        ],
      ]),
      if (x != null && (x.bio.isNotEmpty || x.mine)) ...[
        const SizedBox(height: 18),
        x.bio.isNotEmpty
            ? (x.mine ? Press(scale: .99, onTap: () => openSheet('bio', (_) => _Bio(x)), child: Text(x.bio, style: Z.ui(size: 14.5, height: 1.5))) : Text(x.bio, style: Z.ui(size: 14.5, height: 1.5)))
            : Align(alignment: Alignment.centerLeft, child: TextLink('', bold: 'Танилцуулга нэмэх', onTap: () => openSheet('bio', (_) => _Bio(x)))),
      ],
      const SizedBox(height: 20),
    ];
  }

  List<Widget> _posts(FeedList l, List<FeedPost> list, FeedPet? x) {
    if (!l.loaded && !l.failed) return [Padding(padding: const EdgeInsets.all(30), child: Center(child: Spinner(color: Z.pine, size: 26)))];
    if (list.isEmpty) return [Padding(padding: const EdgeInsets.symmetric(vertical: 18), child: Text(l.failed ? 'Постуудыг ачаалж чадсангүй.' : x?.mine == true ? 'Анхны зургаа оруулаарай.' : 'Одоогоор пост алга.', textAlign: TextAlign.center, style: Z.ui(size: 14, color: Z.muted)))];
    // two columns; each post goes under the shorter one
    final cols = [<Widget>[], <Widget>[]], tall = [0.0, 0.0];
    for (final p in list) {
      final r = p.media.isEmpty ? 1.0 : clampRatio(p.media.first.ratio), i = tall[1] < tall[0] - .01 ? 1 : 0;
      cols[i].add(Padding(padding: const EdgeInsets.only(bottom: 10), child: AspectRatio(key: ValueKey(p.id), aspectRatio: r, child: _Tile(p))));
      tall[i] += 1 / r + .06;
    }
    return [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: Column(children: cols[0])), const SizedBox(width: 10), Expanded(child: Column(children: cols[1]))]),
      if (l.busy && !l.done) Padding(padding: const EdgeInsets.all(12), child: Center(child: Spinner(color: Z.pine, size: 24))),
    ];
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.p);
  final FeedPost p;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: p.text.isEmpty ? 'Пост' : p.text,
        excludeSemantics: true,
        child: Press(
          scale: .97,
          onTap: () => openPost(p.id),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: p.media.isEmpty
                ? Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: wordsBack(p.back, p.id))),
                    alignment: Alignment.center,
                    child: Text(p.text, maxLines: 5, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: Z.ui(size: 14.5, weight: FontWeight.w800, color: wordsInk(wordsBack(p.back, p.id)), height: 1.3)),
                  )
                : Stack(fit: StackFit.expand, children: [
                    FeedPhoto(p.media.first, shrink: 640),
                    if (p.media.first.video) const Center(child: _Mark('play', 42)) else if (p.media.length > 1) const Positioned(right: 9, top: 9, child: _Mark('copy', 28)),
                  ]),
          ),
        ),
      );
}

class _Mark extends StatelessWidget {
  const _Mark(this.icon, this.d);
  final String icon;
  final double d;
  @override
  Widget build(BuildContext context) => Container(width: d, height: d, decoration: const BoxDecoration(color: Color(0x8C070F36), shape: BoxShape.circle), alignment: Alignment.center, child: Ico(icon, size: d * .5, color: Colors.white));
}

class _Round extends StatelessWidget {
  const _Round({required this.icon, required this.label, required this.onTap});
  final String icon, label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: Press(
          scale: .9,
          onTap: onTap,
          child: _disc(icon),
        ),
      );
}

Widget _disc(String icon) => Container(width: 46, height: 46, decoration: BoxDecoration(color: Z.card.withValues(alpha: .92), shape: BoxShape.circle, boxShadow: Z.soft(.1)), alignment: Alignment.center, child: Ico(icon, size: 21, color: Z.pine));

/// the wide button at the bottom
class _Wide extends StatelessWidget {
  const _Wide(this.text, {required this.on, required this.onTap, this.icon});
  final String text;
  final String? icon;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final ink = on ? Colors.white : Z.chatInk;
    return Semantics(
      button: true,
      child: Press(
        scale: .97,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 280),
          height: 56,
          decoration: BoxDecoration(color: on ? Z.chatFill : Z.blueSoft, borderRadius: BorderRadius.circular(28)),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (icon != null) ...[Ico(icon!, size: 19, color: ink), const SizedBox(width: 8)],
            Text(text, style: Z.ui(size: 16, weight: FontWeight.w800, color: ink)),
          ]),
        ),
      ),
    );
  }
}

Future<void> _petMenu(BuildContext context, Offset at, FeedPet? x, Friend? fr) async {
  final card = x?.card ?? fr!.card;
  final v = await chatMenu(context, at, [
    if (x != null && x.mine) ...[
      if (feed.names) menuItem('name', 'edit', x.handle.isEmpty ? '@нэр сонгох' : '@нэр солих'),
      menuItem('bio', 'type', x.bio.isEmpty ? 'Танилцуулга нэмэх' : 'Танилцуулга засах'),
      for (final p in st.profiles)
        if (p.id != x.card.id) menuItem('pet:${p.id}', 'pawF', '${p.name}-ийн профайл'),
    ] else ...[
      if (fr != null && st.hasChat) menuItem('report', 'flag', 'Гомдол мэдүүлэх'),
      menuItem('block', 'block', 'Блоклох', Z.dangerInk),
      if (fr != null) menuItem('unfriend', 'close', 'Найзаас хасах', Z.dangerInk),
    ],
  ]);
  if (!context.mounted) return;
  switch (v) {
    case 'report':
      openReport(fr!.req);
    case 'unfriend':
      openSheet('unfriend', (_) => _Unfriend(fr!));
    case 'name':
      openHandle(x!.card.id, x.card.n, now: x.handle);
    case 'bio':
      openSheet('bio', (_) => _Bio(x!));
    case 'block':
      fr != null && st.hasChat ? openBlock(fr.req) : openSheet('block', (_) => BlockSheet(card));
    case final String s when s.startsWith('pet:'):
      final p = st.profiles.where((p) => p.id == s.substring(4)).firstOrNull;
      if (p != null) await Navigator.of(context).pushReplacement(chatRoute(PetPage(p.id, card: PetCard.ofPet(p, ''))));
  }
}

class _Unfriend extends StatefulWidget {
  const _Unfriend(this.fr);
  final Friend fr;
  @override
  State<_Unfriend> createState() => _UnfriendState();
}

class _UnfriendState extends State<_Unfriend> {
  bool busy = false;
  Friend get fr => widget.fr;
  @override
  Widget build(BuildContext context) => SheetBody(title: '${fr.card.n}-г найзаас хасах уу?', children: [
        if (st.hasChat) Padding(padding: const EdgeInsets.only(bottom: 16), child: Text('Та хоёрын чат хоёр талаасаа бүрмөсөн устна.', style: Z.ui(size: 14, color: Z.muted, height: 1.45))),
        ZButton('Найзаас хасах', kind: BtnKind.danger, busy: busy, onTap: () async {
          setState(() => busy = true);
          final ok = await st.removeReq(fr.req);
          if (!mounted) return;
          if (!ok) return setState(() => busy = false);
          closeSheet();
          toast('${fr.card.n} найзуудаас хасагдлаа. Тэдний талаас ч мөн хасагдсан.');
        }),
        const SizedBox(height: 8),
        const ZButton('Болих', kind: BtnKind.ghost, onTap: closeSheet),
      ]);
}

/// choosing the pet's @name. [then] runs when it is saved: the first post waits for it
void openHandle(String pet, String petName, {String now = '', VoidCallback? then}) => openSheet('handle', (_) => _Handle(pet, petName, now, then));

class _Handle extends StatefulWidget {
  const _Handle(this.pet, this.petName, this.now, this.then);
  final String pet, petName, now;
  final VoidCallback? then;
  @override
  State<_Handle> createState() => _HandleState();
}

class _HandleState extends State<_Handle> {
  late final ctl = TextEditingController(text: widget.now.isEmpty ? handleFrom(widget.petName) : widget.now);
  bool busy = false;
  String bad = '';

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final t = ctl.text.trim();
    if (busy) return;
    if (!handleOk(t)) return setState(() => bad = 'Латин жижиг үсэг, тоо, цэг, _ ашиглана. 3–30 тэмдэгт.');
    setState(() {
      busy = true;
      bad = '';
    });
    final r = await feed.setName(widget.pet, t);
    if (!mounted) return;
    if (r.isNotEmpty) {
      return setState(() {
        busy = false;
        bad = r;
      });
    }
    closeSheet();
    widget.then?.call();
  }

  @override
  Widget build(BuildContext context) => SheetBody(title: '${widget.petName}-ийн @нэр', children: [
        Text('Постын дээр @koko гэж ингэж гарна. Хүмүүс таны амьтныг үүгээр хайж олно.', style: Z.ui(size: 14, color: Z.muted, height: 1.5)),
        const SizedBox(height: 14),
        ZField(
          label: '@нэр',
          controller: ctl,
          hint: 'koko',
          error: bad,
          bad: bad.isNotEmpty,
          maxLength: 30,
          keyboard: TextInputType.visiblePassword, // latin letters first, no corrections
          action: TextInputAction.done,
          formatters: [_Low()],
          onChanged: (_) => bad.isEmpty ? null : setState(() => bad = ''),
          onSubmit: (_) => save(),
        ),
        const SizedBox(height: 6),
        ZButton(widget.then == null ? 'Хадгалах' : 'Хадгалаад нийтлэх', busy: busy, onTap: save),
      ]);
}

/// only what an @name may hold, in small letters
class _Low extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue o, TextEditingValue n) {
    final t = n.text.toLowerCase().replaceAll(' ', '_').replaceAll(RegExp('[^a-z0-9_.]'), '');
    if (t == n.text) return n;
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: min(t.length, max(0, n.selection.end - (n.text.length - t.length)))));
  }
}

class _Bio extends StatefulWidget {
  const _Bio(this.x);
  final FeedPet x;
  @override
  State<_Bio> createState() => _BioState();
}

class _BioState extends State<_Bio> {
  late final ctl = TextEditingController(text: widget.x.bio);
  bool busy = false;

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SheetBody(title: 'Танилцуулга', children: [
        ZField(label: '${widget.x.card.n}-ийн тухай хэдэн үг (160 тэмдэгт)', controller: ctl, lines: 3, maxLength: 160, caps: TextCapitalization.sentences, hint: 'Бөмбөг, салхинд гарах дуртай.'),
        Text('Сарвуу үздэг хүн бүрд харагдана. Утас, хаягаа бичихгүй байхыг зөвлөе.', style: Z.ui(size: 12.5, color: Z.muted, height: 1.45)),
        const SizedBox(height: 16),
        ZButton('Хадгалах', busy: busy, onTap: () async {
          setState(() => busy = true);
          if (await feed.setBio(widget.x.card.id, ctl.text)) {
            closeSheet();
          } else if (mounted) {
            setState(() => busy = false);
            toast('Хадгалж чадсангүй. Дахин оролдоно уу.');
          }
        }),
      ]);
}
