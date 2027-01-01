import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' show ImageFilter, PointerDeviceKind;

import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:flutter/rendering.dart' show BoxHitTestResult, RenderProxyBox;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../feed.dart';
import '../icons.dart';
import '../models.dart';
import '../status_look.dart';
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/bell_toggle.dart';
import '../widgets/common.dart';
import 'chats.dart' show chatRoute;
import 'feed_new.dart';
import 'feed_pet.dart';
import 'feed_post.dart';
import 'home.dart' show openViewer;
import 'shell.dart';
import 'status.dart';

/* ---------- the newsfeed (supabase/feed.sql) ---------- */

const likeRed = Color(0xFFF0314E);

/// a list a mouse can pull sideways too
class Sideways extends StatelessWidget {
  const Sideways({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => ScrollConfiguration(behavior: ScrollConfiguration.of(context).copyWith(dragDevices: {...PointerDeviceKind.values}, scrollbars: false), child: child);
}

class FeedTab extends StatefulWidget {
  const FeedTab({super.key});
  @override
  State<FeedTab> createState() => _FeedTabState();
}

class _FeedTabState extends State<FeedTab> {
  final ctl = TextEditingController(), focus = FocusNode();
  String mode = 'all', q = '';
  bool seeking = false; // the search is open
  List<FeedPet>? found;
  Timer? wait;

  String get key => q.isEmpty ? mode : 'q:$q';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => feed.load(mode));
  }

  @override
  void dispose() {
    wait?.cancel();
    ctl.dispose();
    focus.dispose();
    super.dispose();
  }

  void typed(String s) {
    wait?.cancel();
    final t = s.trim();
    if (t.isEmpty) {
      setState(() {
        q = '';
        found = null;
      });
      return;
    }
    wait = Timer(const Duration(milliseconds: 380), () => search(t));
  }

  Future<void> search(String t) async {
    if (!mounted || t == q) return;
    setState(() {
      q = t;
      found = null;
    });
    feed.lists.removeWhere((k, _) => k.startsWith('q:') && k != 'q:$t'); // only the latest search is kept
    unawaited(feed.load('q:$t'));
    final r = await feed.find(t);
    if (mounted && q == t) setState(() => found = r ?? const []);
  }

  void tag(String t) {
    ctl.text = t;
    wait?.cancel();
    if (!seeking) setState(() => seeking = true);
    search(t);
    final c = tabScroll['feed']!;
    if (c.hasClients) c.animateTo(0, duration: const Duration(milliseconds: 450), curve: Z.ease);
  }

  void clear() {
    ctl.clear();
    focus.unfocus();
    setState(() => seeking = false);
    typed('');
  }

  void seek() {
    setState(() => seeking = true);
    WidgetsBinding.instance.addPostFrameCallback((_) => focus.requestFocus());
  }

  void choose(String m) {
    if (m == mode) return;
    setState(() => mode = m);
    feed.load(m);
  }

  bool near(ScrollNotification n) {
    if (n.metrics.axis == Axis.vertical && n.depth == 0 && n.metrics.extentAfter < 1200) feed.load(key, more: true);
    return false;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([feed, st]),
        builder: (context, _) => NotificationListener<ScrollNotification>(
          onNotification: near,
          child: TabScroll(
            tab: 'feed',
            onRefresh: () => Future.wait([feed.load(key), if (st.hasPlus) st.loadStatuses().then((_) => st.changed())]),
            children: [
              _head(context),
              if (q.isEmpty) ...[
                const Padding(padding: EdgeInsets.fromLTRB(16, 10, 16, 0), child: ComposeCard()),
                if (st.hasPlus) Padding(padding: const EdgeInsets.only(top: 18), child: Align(alignment: Alignment.centerLeft, child: StatusRow(plus: Z.card))),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                  child: Row(children: [
                    for (final (k, t) in [('all', 'Бүгд'), ('follow', 'Дагасан')]) ...[ZChip(label: t, on: mode == k, onTap: () => choose(k)), const SizedBox(width: 8)],
                  ]),
                ),
              ] else
                _Found(found),
              const SizedBox(height: 14),
              ...postRows(feed.list(key), feed.of(key), onTag: tag, onRetry: () => feed.load(key), empty: _empty()),
            ],
          ),
        ),
      );

  /// the title with its buttons; the search opens over them from the right
  Widget _head(BuildContext context) {
    final slim = MediaQuery.sizeOf(context).width < 360, d = slim ? 38.0 : 42.0, gap = SizedBox(width: slim ? 5 : 8);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 340),
      switchInCurve: Z.ease,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: (cur, prev) => Stack(alignment: Alignment.topRight, children: [...prev, ?cur]),
      transitionBuilder: (c, a) => FadeTransition(opacity: a, child: c.key == const ValueKey('seek') ? SizeTransition(sizeFactor: a, axis: Axis.horizontal, alignment: Alignment.centerRight, child: c) : c),
      child: seeking
          ? Padding(
              key: const ValueKey('seek'),
              padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 15, 16, 3),
              child: SizedBox(height: 48, child: _Search(ctl: ctl, focus: focus, onChanged: typed, onSubmit: search, onClear: clear)),
            )
          : TabHeader(
              key: const ValueKey('title'),
              title: 'Сарвуу',
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                CircleBtn(icon: 'search', size: d, label: 'Хайх', onTap: seek),
                gap,
                CircleBtn(icon: 'bookmark', size: d, label: 'Хадгалсан постууд', onTap: () => navKey.currentState?.push(chatRoute(const SavedPage()))),
                gap,
                BellBtn(size: d),
                gap,
                PetBtn(size: d),
              ]),
            ),
    );
  }

  Widget _empty() => q.isNotEmpty
      ? (found?.isNotEmpty == true ? const SizedBox() : const EmptyNote(icon: 'search', title: 'Олдсонгүй', text: 'Өөр үгээр хайж үзээрэй.'))
      : mode == 'follow'
          ? const EmptyNote(icon: 'heart', title: 'Дагасан амьтан алга', text: 'Таалагдсан амьтныхаа зургийг дараад «Дагах»-ыг дарвал пост нь энд гарна.')
          : const EmptyNote(icon: 'feed', title: 'Анхны постыг та хийгээрэй', text: 'Амьтныхаа хөөрхөн зураг, бичлэгийг бусадтай хуваалцаарай.');
}

/// the posts of a list, and what stands in their place while there are none
List<Widget> postRows(FeedList l, List<FeedPost> posts, {required void Function(String) onTag, required VoidCallback onRetry, required Widget empty}) {
  Widget pad(Widget w) => Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 14), child: w);
  if (feed.ready == false) return [pad(const EmptyNote(icon: 'feed', title: 'Сарвуу удахгүй нээгдэнэ', text: 'Бэлтгэл ажил хийгдэж байна. Тун удахгүй амьтдынхаа зургийг энд хуваалцана.'))];
  if (!l.loaded) {
    if (l.failed) return [pad(const EmptyNote(icon: 'feed', title: 'Ачаалж чадсангүй', text: 'Интернэт холболтоо шалгаад дахин оролдоно уу.')), pad(ZButton('Дахин оролдох', kind: BtnKind.ghost, onTap: onRetry))];
    return [for (var i = 0; i < 2; i++) pad(const _Ghost())];
  }
  if (posts.isEmpty) return [pad(empty)];
  return [
    for (final p in posts) Padding(key: ValueKey(p.id), padding: const EdgeInsets.fromLTRB(16, 0, 16, 14), child: RepaintBoundary(child: PostCard(p, onTag: onTag))),
    if (l.busy && !l.done) Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: Center(child: Spinner(color: Z.pine, size: 26))),
    if (l.failed) pad(ZButton('Цааш үзэх', kind: BtnKind.ghost, onTap: onRetry)),
  ];
}

/// the shape of a post while the first ones are on their way
class _Ghost extends StatelessWidget {
  const _Ghost();
  @override
  Widget build(BuildContext context) {
    Widget bar(double w, double h, [double r = 8]) => Container(width: w, height: h, decoration: BoxDecoration(color: Z.blueSoft, borderRadius: BorderRadius.circular(r)));
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(28)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [bar(46, 46, 15), const SizedBox(width: 11), Column(crossAxisAlignment: CrossAxisAlignment.start, children: [bar(110, 13), const SizedBox(height: 7), bar(70, 10)])]),
        const SizedBox(height: 12),
        AspectRatio(aspectRatio: 1, child: bar(double.infinity, double.infinity, 22)),
      ]),
    );
  }
}

class _Search extends StatelessWidget {
  const _Search({required this.ctl, required this.focus, required this.onChanged, required this.onSubmit, required this.onClear});
  final TextEditingController ctl;
  final FocusNode focus;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmit;
  final VoidCallback onClear;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: ctl,
        builder: (_, _) => TextField(
          controller: ctl,
          focusNode: focus,
          onChanged: onChanged,
          onSubmitted: (s) => s.trim().isEmpty ? null : onSubmit(s.trim()),
          textInputAction: TextInputAction.search,
          style: Z.ui(size: 15, weight: FontWeight.w600),
          decoration: InputDecoration(
            hintText: 'Амьтан, @нэр, #hashtag хайх',
            hintStyle: Z.ui(size: 14.5, color: Z.muted),
            filled: true,
            fillColor: Z.card,
            hoverColor: Colors.transparent, // under a mouse the white would go grey, like the page
            isDense: true,
            prefixIcon: Padding(padding: const EdgeInsets.only(left: 16, right: 10), child: Ico('search', size: 20, color: Z.chatInk)),
            prefixIconConstraints: const BoxConstraints(minHeight: 48),
            suffixIcon: Semantics(button: true, label: 'Хайлтыг хаах', child: Press(onTap: onClear, child: SizedBox(width: 50, height: 48, child: Center(child: Ico('close', size: 17, color: Z.muted))))),
            suffixIconConstraints: const BoxConstraints(minHeight: 48),
            contentPadding: const EdgeInsets.symmetric(vertical: 15),
            visualDensity: VisualDensity.standard,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
          ),
        ),
      );
}

/// the pets a search found
class _Found extends StatelessWidget {
  const _Found(this.list);
  final List<FeedPet>? list;
  @override
  Widget build(BuildContext context) {
    final l = list;
    if (l == null || l.isEmpty) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('АМЬТАД', style: Z.lbl()),
        const SizedBox(height: 8),
        for (final x in l)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Press(
              scale: .98,
              onTap: () => openPetPage(x.card.id, card: x.card),
              child: Container(
                padding: const EdgeInsets.fromLTRB(10, 10, 16, 10),
                decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(20)),
                child: Row(children: [
                  SquarePic(x.card, size: 48),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(x.card.n, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 15, weight: FontWeight.w800, color: Z.pine)),
                      const SizedBox(height: 1),
                      Text(x.handle.isEmpty ? kindOf(x.card) : '@${x.handle}', maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 12.5, color: Z.muted)),
                    ]),
                  ),
                  Text('${x.followers} дагагч', style: Z.ui(size: 12.5, weight: FontWeight.w700, color: Z.chatInk)),
                ]),
              ),
            ),
          ),
        const SizedBox(height: 6),
        Text('ПОСТУУД', style: Z.lbl()),
      ]),
    );
  }
}

/// breed, or the kind when the breed is not known
String kindOf(PetCard c) => c.br.isNotEmpty ? c.br : st.petBy(c.k).n;

/// a pet's picture as a rounded square
class SquarePic extends StatelessWidget {
  const SquarePic(this.card, {super.key, this.size = 46});
  final PetCard card;
  final double size;
  @override
  Widget build(BuildContext context) => ClipRRect(borderRadius: BorderRadius.circular(size * .32), child: ColoredBox(color: Z.blueSoft, child: PetPic(photo: card.ph, k: card.k, size: size, round: false)));
}

/// the chosen pet's picture at the top: its page in the newsfeed
class PetBtn extends StatelessWidget {
  const PetBtn({super.key, this.size = 42});
  final double size;
  @override
  Widget build(BuildContext context) {
    final p = st.curPet;
    return CircleBtn(
      icon: 'pawF',
      size: size,
      label: p == null ? 'Амьтны профайл' : '${p.name}-ийн профайл',
      onTap: () => p == null ? toast('Эхлээд тэжээвэр амьтнаа нэмнэ үү.') : openPetPage(p.id, card: PetCard.ofPet(p, '')),
      child: p == null ? null : ColoredBox(color: Z.blueSoft, child: PetPic(photo: p.photo, k: p.k, size: size)),
    );
  }
}

/// photo, camera, video: only their pictures. [onTap] gets what to start with
class MediaTools extends StatelessWidget {
  const MediaTools({super.key, required this.onTap, this.width = 32});
  final void Function(String) onTap;
  final double width;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (final (icon, label, c, what) in const [('image', 'Зураг', Color(0xFF2FA56F), 'photo'), ('camera', 'Камер', Color(0xFF2E8FD0), 'camera'), ('video', 'Бичлэг', likeRed, 'video')])
          Semantics(button: true, label: label, child: Press(scale: .86, onTap: () => onTap(what), child: SizedBox(width: width, height: 46, child: Center(child: Ico(icon, size: 21, color: c))))),
      ]);
}

/// "What is Хоггий doing?": opens a new post
class ComposeCard extends StatelessWidget {
  const ComposeCard({super.key});
  @override
  Widget build(BuildContext context) {
    final p = st.curPet;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(26)),
      child: Row(children: [
        if (p != null) SquarePic(PetCard.ofPet(p, ''), size: 46) else Container(width: 46, height: 46, decoration: BoxDecoration(color: Z.blueSoft, borderRadius: BorderRadius.circular(15)), alignment: Alignment.center, child: Ico('pawF', size: 22, color: Z.chatInk)),
        const SizedBox(width: 10),
        Expanded(
          child: Container(
            height: 46,
            padding: const EdgeInsets.only(right: 7),
            decoration: BoxDecoration(color: Z.mint, borderRadius: BorderRadius.circular(23)),
            child: Row(children: [
              Expanded(
                child: Semantics(
                  button: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: openCompose,
                    child: Container(
                      height: 46,
                      padding: const EdgeInsets.only(left: 15, right: 2),
                      alignment: Alignment.centerLeft,
                      child: Text(p == null ? 'Юу хуваалцах вэ?' : '${p.name} юу хийж байна?', maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 13.5, weight: FontWeight.w600, color: Z.muted)),
                    ),
                  ),
                ),
              ),
              MediaTools(onTap: (s) => openCompose(start: s)),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// who a post is for
const audiences = [('all', 'globe', 'Олон нийтэд'), ('follow', 'users', 'Зөвхөн дагагчдад'), ('me', 'lock', 'Зөвхөн өөртөө')];
(String, String, String) audience(String k) => audiences.firstWhere((a) => a.$1 == k, orElse: () => audiences.first);

/// "@koko · 5 мин", and a small mark when not everybody sees it
class _Line extends StatelessWidget {
  const _Line(this.handle, this.when, this.aud);
  final String handle, when, aud;
  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(children: [if (handle.isNotEmpty) TextSpan(text: '@$handle', style: const TextStyle(fontWeight: FontWeight.w600)), TextSpan(text: handle.isEmpty ? when : ' · $when'), if (aud != 'all') WidgetSpan(alignment: PlaceholderAlignment.middle, child: Padding(padding: const EdgeInsets.only(left: 6), child: Semantics(label: audience(aud).$3, child: Ico(audience(aud).$2, size: 13, color: Z.muted))))]),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Z.ui(size: 12.5, color: Z.muted),
      );
}

class FollowBtn extends StatelessWidget {
  const FollowBtn(this.pet, {super.key});
  final String pet;
  @override
  Widget build(BuildContext context) {
    final on = feed.follows(pet);
    return BellToggle(small: true, on: on, label: on ? 'Дагалаа' : 'Дагах', onTap: () => feed.follow(pet, !on));
  }
}

/// three dots; [onTap] gets the place under them where the menu opens
class DotsBtn extends StatelessWidget {
  const DotsBtn({super.key, required this.label, required this.onTap, this.flat = false, this.child});
  final String label;
  final void Function(BuildContext, Offset) onTap;
  final bool flat; // the dots lie in a row
  final Widget? child;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: Builder(
          builder: (c) => Press(
            scale: .9,
            onTap: () {
              final box = c.findRenderObject() as RenderBox;
              onTap(context, box.localToGlobal(Offset(box.size.width, box.size.height + 4)));
            },
            child: child ?? SizedBox(width: 40, height: 46, child: Center(child: RotatedBox(quarterTurns: flat ? 1 : 0, child: Ico('dots', size: flat ? 22 : 18, color: Z.muted)))),
          ),
        ),
      );
}

/* ---------- one post ---------- */

/// A post: who, a square photo with its words on it, then like, comment and keep. [full]: on its own page,
/// where the words stand whole under the photo.
class PostCard extends StatelessWidget {
  const PostCard(this.p, {super.key, required this.onTag, this.full = false, this.onComment});
  final FeedPost p;
  final bool full;
  final void Function(String) onTag;
  final VoidCallback? onComment;

  @override
  Widget build(BuildContext context) {
    void open({bool write = false}) => full ? onComment?.call() : openPost(p.id, write: write);
    final over = p.media.isNotEmpty && !full; // the words lie on the photo
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
      decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(28), boxShadow: Z.soft(.04)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Semantics(
              button: true,
              label: '${p.card.n}, профайл нээх',
              excludeSemantics: true,
              onTap: () => openPetPage(p.card.id, card: p.card),
              child: Press(
                scale: .98,
                onTap: () => openPetPage(p.card.id, card: p.card),
                child: Row(children: [
                  SquarePic(p.card),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(p.card.n, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 15.5, weight: FontWeight.w800, color: Z.pine, height: 1.25)),
                      const SizedBox(height: 1),
                      _Line(p.handle, agoShort(p.time), p.aud),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
          if (!p.mine) ...[const SizedBox(width: 8), FollowBtn(p.card.id)],
          DotsBtn(label: 'Цэс', flat: true, onTap: (c, at) => postMenu(c, at, p)),
        ]),
        const SizedBox(height: 11),
        if (p.media.isNotEmpty)
          PostMedia(p, full: full, onOpen: open, onTag: onTag)
        else
          _Words(p, full: full, onOpen: open, onTag: onTag),
        if (!over && p.media.isNotEmpty && p.text.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(4, 12, 4, 0), child: BodyText(p.text, onTag: onTag)),
        const SizedBox(height: 2),
        Row(children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(children: [
                _Act(
                  label: p.liked ? 'Таалагдсаныг болих' : 'Таалагдлаа',
                  onTap: () => feed.like(p),
                  icon: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 340),
                    transitionBuilder: (c, a) => ScaleTransition(scale: Tween(begin: .6, end: 1.0).chain(CurveTween(curve: Z.spring)).animate(a), child: FadeTransition(opacity: a.drive(CurveTween(curve: const Interval(0, .5))), child: c)),
                    child: Ico(p.liked ? 'heartF' : 'heart', key: ValueKey(p.liked), size: 29, color: p.liked ? likeRed : Z.pine),
                  ),
                  text: '${p.likes}',
                  said: '${p.likes} таалагдсан',
                ),
                const SizedBox(width: 16),
                _Act(label: 'Сэтгэгдэл бичих', onTap: () => open(write: true), icon: Ico('chat', size: 28, color: Z.pine), text: '${p.comments}', said: '${p.comments} сэтгэгдэл'),
              ]),
            ),
          ),
          Semantics(
            button: true,
            toggled: p.saved,
            label: p.saved ? 'Хадгалснаас хасах' : 'Хадгалах',
            child: Press(
              scale: .85,
              onTap: () => feed.save(p),
              child: SizedBox(width: 42, height: 50, child: Center(child: Ico(p.saved ? 'bookmarkF' : 'bookmark', size: 28, color: p.saved ? Z.chatInk : Z.pine))),
            ),
          ),
        ]),
      ]),
    );
  }
}

/// an icon and its number; the word for it is only [said] to those who listen
class _Act extends StatelessWidget {
  const _Act({required this.icon, required this.text, required this.said, required this.label, required this.onTap});
  final Widget icon;
  final String text, said, label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: '$label, $said',
        excludeSemantics: true,
        onTap: onTap,
        child: Press(
          scale: .92,
          onTap: onTap,
          child: SizedBox(height: 50, child: Row(mainAxisSize: MainAxisSize.min, children: [const SizedBox(width: 2), icon, const SizedBox(width: 7), Text(text, style: Z.ui(size: 15.5, weight: FontWeight.w800, color: Z.pine))])),
        ),
      );
}

/// the words of a post; tags inside them can be tapped
class BodyText extends StatefulWidget {
  const BodyText(this.text, {super.key, required this.onTag, this.style, this.lines, this.align = TextAlign.start, this.ink});
  final String text;
  final void Function(String) onTag;
  final TextStyle? style;
  final int? lines;
  final TextAlign align;
  final Color? ink; // of the tags
  @override
  State<BodyText> createState() => _BodyTextState();
}

class _BodyTextState extends State<BodyText> {
  final taps = <TapGestureRecognizer>[];
  void drop() {
    for (final t in taps) {
      t.dispose();
    }
    taps.clear();
  }

  @override
  void dispose() {
    drop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    drop();
    final spans = <InlineSpan>[];
    var at = 0;
    for (final m in tagRe.allMatches(widget.text)) {
      final t = m[0]!, go = TapGestureRecognizer()..onTap = () => widget.onTag(t);
      taps.add(go);
      spans
        ..add(TextSpan(text: widget.text.substring(at, m.start)))
        ..add(TextSpan(text: t, recognizer: go, style: TextStyle(color: widget.ink ?? Z.chatInk, fontWeight: FontWeight.w700)));
      at = m.end;
    }
    spans.add(TextSpan(text: widget.text.substring(at)));
    return Text.rich(TextSpan(children: spans), maxLines: widget.lines, overflow: widget.lines == null ? null : TextOverflow.ellipsis, textAlign: widget.align, style: widget.style ?? Z.ui(size: 14.5, weight: FontWeight.w500, height: 1.5));
  }
}

/// the colour the app picks for a post of words
int autoBack(String id) => const [0, 5, 3, 6, 1][id.codeUnits.fold(0, (a, b) => a + b) % 5];

/// the two colours behind the words. [back]: see FeedPost.back
List<Color> wordsBack(String back, String id) {
  if (RegExp(r'^#[0-9a-f]{6}$').hasMatch(back)) {
    final c = Color(0xFF000000 | int.parse(back.substring(1), radix: 16)), h = HSLColor.fromColor(c);
    return [c, h.withLightness(h.lightness * .74).toColor()];
  }
  return statusBacks[(int.tryParse(back) ?? autoBack(id)).clamp(0, statusBacks.length - 1)];
}

/// dark words on a light colour
Color wordsInk(List<Color> back) => (back.first.computeLuminance() + back.last.computeLuminance()) / 2 > .42 ? Z.navy : Colors.white;

double wordsSize(int n, double w) => (n < 60 ? 24.0 : n < 130 ? 20.0 : n < 260 ? 17.0 : 15.0) * (w > 480 ? 1.2 : 1);

/// a post without a photo: its words on a coloured square. [full]: a long one grows below the square
class _Words extends StatelessWidget {
  const _Words(this.p, {required this.full, required this.onOpen, required this.onTag});
  final FeedPost p;
  final bool full;
  final VoidCallback onOpen;
  final void Function(String) onTag;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (_, box) {
          final w = box.maxWidth, back = wordsBack(p.back, p.id), ink = wordsInk(back), size = wordsSize(p.text.length, w), line = MediaQuery.textScalerOf(context).scale(size) * 1.38;
          return LikeTap(
            p,
            onTap: onOpen,
            child: Container(
              constraints: BoxConstraints(minHeight: w, maxHeight: full ? double.infinity : w),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: back)),
              alignment: Alignment.center,
              child: BodyText(p.text, onTag: onTag, lines: full ? null : max(1, (w - 48) ~/ line), align: TextAlign.center, ink: ink, style: Z.ui(size: size, weight: FontWeight.w800, color: ink, height: 1.38)),
            ),
          );
        },
      );
}

/// lets touches through to what lies under the words, except on a #tag
class _TagsOnly extends SingleChildRenderObjectWidget {
  const _TagsOnly({required super.child});
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderTagsOnly();
}

class _RenderTagsOnly extends RenderProxyBox {
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final probe = BoxHitTestResult();
    if (!super.hitTest(probe, position: position)) return false;
    final tag = probe.path.any((e) => switch (e.target) { final TextSpan s => s.recognizer != null, _ => false });
    return tag && super.hitTest(result, position: position);
  }
}

/// two taps = like, with a heart that pops up under the finger
class LikeTap extends StatefulWidget {
  const LikeTap(this.p, {super.key, required this.child, this.onTap});
  final FeedPost p;
  final Widget child;
  final VoidCallback? onTap;
  @override
  State<LikeTap> createState() => _LikeTapState();
}

class _LikeTapState extends State<LikeTap> with SingleTickerProviderStateMixin {
  late final pop = AnimationController(vsync: this, duration: const Duration(milliseconds: 800));
  Offset at = Offset.zero;

  @override
  void dispose() {
    pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onDoubleTapDown: (d) => at = d.localPosition,
        onDoubleTap: () {
          HapticFeedback.lightImpact();
          pop.forward(from: 0);
          feed.like(widget.p, true);
        },
        child: Stack(fit: StackFit.passthrough, children: [
          widget.child,
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: pop,
                builder: (_, _) {
                  final t = pop.value;
                  if (t == 0 || t == 1) return const SizedBox();
                  final s = t < .35 ? Z.spring.transform(t / .35) : 1.0;
                  return CustomSingleChildLayout(
                    delegate: _At(at - Offset(0, 30 * max(0, t - .5))),
                    child: Opacity(opacity: t < .65 ? 1 : (1 - t) / .35, child: Transform.scale(scale: max(0, s), child: const Ico('heartF', size: 92, color: likeRed))),
                  );
                },
              ),
            ),
          ),
        ]),
      );
}

class _At extends SingleChildLayoutDelegate {
  const _At(this.c);
  final Offset c;
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints b) => b.loosen();
  @override
  Offset getPositionForChild(Size size, Size child) => c - Offset(child.width / 2, child.height / 2);
  @override
  bool shouldRelayout(_At o) => o.c != c;
}

/// the video that is playing now; starting another, or opening a page, stops it
final feedPlaying = ValueNotifier<Object?>(null);

/// the photos or the video of a post, with its words on the lower part
class PostMedia extends StatefulWidget {
  const PostMedia(this.p, {super.key, required this.full, required this.onOpen, required this.onTag});
  final FeedPost p;
  final bool full;
  final VoidCallback onOpen;
  final void Function(String) onTag;
  @override
  State<PostMedia> createState() => _PostMediaState();
}

class _PostMediaState extends State<PostMedia> {
  final pages = PageController();
  int at = 0;

  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p, l = p.media, words = !widget.full && p.text.isNotEmpty;
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: AspectRatio(
        aspectRatio: 1, // every post is a square; the whole photo opens from the post's page
        child: Stack(fit: StackFit.expand, children: [
          if (l.length == 1)
            _one(l.first)
          else
            Sideways(child: PageView.builder(controller: pages, itemCount: l.length, onPageChanged: (i) => setState(() => at = i), itemBuilder: (_, i) => _one(l[i]))),
          if (words) ...[
            // the shade and the words let every touch through to the photo; only the #tags take theirs
            const Positioned(
              left: 0, right: 0, bottom: 0, height: 190,
              child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00070F36), Color(0x1F070F36), Color(0x80070F36), Color(0xC7070F36)], stops: [0, .2, .55, 1])))),
            ),
            Positioned(
              left: 16, right: 16, bottom: 16,
              child: _TagsOnly(child: BodyText(p.text, onTag: widget.onTag, lines: 4, ink: Colors.white, style: Z.ui(size: 16, weight: FontWeight.w800, color: Colors.white, height: 1.35))),
            ),
          ],
          // a light photo keeps an edge on the white card
          Positioned.fill(child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), border: Border.all(color: Z.line))))),
          if (l.length > 1)
            Positioned(
              right: 12, top: 12,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: const Color(0x8C070F36), borderRadius: BorderRadius.circular(14)),
                  child: Text('${at + 1}/${l.length}', style: Z.ui(size: 12, weight: FontWeight.w800, color: Colors.white)),
                ),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _one(FeedMedia m) => m.video
      ? FeedVideo(widget.p, m)
      : LikeTap(widget.p, onTap: widget.full ? () => openViewer(m.url, widget.p.card.n) : widget.onOpen, child: SizedBox.expand(child: FeedPhoto(m)));
}

/// a photo that fades in over its tiny blurred copy
class FeedPhoto extends StatefulWidget {
  const FeedPhoto(this.m, {super.key, this.shrink});
  final FeedMedia m;
  final int? shrink; // decode it this wide: for small tiles
  @override
  State<FeedPhoto> createState() => _FeedPhotoState();
}

class _FeedPhotoState extends State<FeedPhoto> {
  late final Uint8List? thumb = () {
    try {
      return widget.m.thumb.isEmpty ? null : base64Decode(widget.m.thumb);
    } catch (_) {
      return null;
    }
  }();
  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        ColoredBox(color: Z.blueSoft),
        if (thumb != null)
          widget.m.video
              ? Image.memory(thumb!, fit: BoxFit.cover, gaplessPlayback: true)
              : ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: 12, sigmaY: 12, tileMode: TileMode.clamp), child: Image.memory(thumb!, fit: BoxFit.cover, gaplessPlayback: true)),
        if (!widget.m.video)
          Image.network(
            widget.m.url,
            fit: BoxFit.cover,
            cacheWidth: widget.shrink,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => Center(child: Ico('image', size: 34, color: Z.muted)),
            frameBuilder: (_, child, f, sync) => sync ? child : AnimatedOpacity(opacity: f == null ? 0 : 1, duration: const Duration(milliseconds: 280), child: child),
          ),
      ]);
}

/// a video plays where it is: one tap starts it, another stops it
class FeedVideo extends StatefulWidget {
  const FeedVideo(this.p, this.m, {super.key});
  final FeedPost p;
  final FeedMedia m;
  @override
  State<FeedVideo> createState() => _FeedVideoState();
}

class _FeedVideoState extends State<FeedVideo> {
  VideoPlayerController? v;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    feedPlaying.addListener(other);
  }

  @override
  void dispose() {
    feedPlaying.removeListener(other);
    if (feedPlaying.value == this) feedPlaying.value = null;
    v?.dispose();
    super.dispose();
  }

  void other() {
    if (feedPlaying.value != this && v?.value.isPlaying == true) v!.pause();
  }

  Future<void> tap() async {
    if (busy) return;
    var c = v;
    if (c == null) {
      setState(() => busy = true);
      c = VideoPlayerController.networkUrl(Uri.parse(widget.m.url));
      try {
        await c.initialize();
        await c.setLooping(true);
      } catch (_) {
        unawaited(c.dispose());
        if (mounted) setState(() => busy = false);
        return toast('Бичлэгийг тоглуулж чадсангүй.');
      }
      if (!mounted) return unawaited(c.dispose());
      c.addListener(() => mounted ? setState(() {}) : null);
      setState(() {
        v = c;
        busy = false;
      });
    }
    if (c.value.isPlaying) {
      await c.pause();
    } else {
      feedPlaying.value = this;
      await c.play().catchError((_) {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = v, on = c?.value.isPlaying == true;
    return Semantics(
      button: true,
      label: on ? 'Бичлэгийг зогсоох' : 'Бичлэг тоглуулах',
      child: LikeTap(
        widget.p,
        onTap: tap,
        child: SizedBox.expand(
          child: Stack(fit: StackFit.expand, children: [
            FeedPhoto(widget.m),
            if (c != null) FittedBox(fit: BoxFit.cover, clipBehavior: Clip.hardEdge, child: SizedBox(width: c.value.aspectRatio * 100, height: 100, child: VideoPlayer(c))),
            if (!on)
              Center(
                child: Container(
                  width: 62, height: 62,
                  decoration: const BoxDecoration(color: Color(0x99070F36), shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: busy ? const Spinner(color: Colors.white, size: 24) : const Ico('play', size: 29, color: Colors.white),
                ),
              ),
            if (!on && widget.m.dur > 0)
              Positioned(
                left: 12, top: 12,
                child: Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4), decoration: BoxDecoration(color: const Color(0x8C070F36), borderRadius: BorderRadius.circular(12)), child: Text(durText(widget.m.dur), style: Z.ui(size: 11.5, weight: FontWeight.w700, color: Colors.white))),
              ),
          ]),
        ),
      ),
    );
  }
}

/* ---------- saved posts ---------- */
class SavedPage extends StatefulWidget {
  const SavedPage({super.key});
  @override
  State<SavedPage> createState() => _SavedPageState();
}

class _SavedPageState extends State<SavedPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => feed.load('saved'));
  }

  @override
  Widget build(BuildContext context) => FeedPage(
        title: 'Хадгалсан',
        keyOf: 'saved',
        empty: const EmptyNote(icon: 'bookmark', title: 'Хадгалсан пост алга', text: 'Постын баруун доод талын тэмдгийг дарвал энд хадгалагдана.'),
      );
}

/// every post with one tag
void openTag(String t) {
  feedPlaying.value = null;
  navKey.currentState?.push(chatRoute(_TagPage(t)));
}

class _TagPage extends StatefulWidget {
  const _TagPage(this.tag);
  final String tag;
  @override
  State<_TagPage> createState() => _TagPageState();
}

class _TagPageState extends State<_TagPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => feed.load('q:${widget.tag}'));
  }

  @override
  Widget build(BuildContext context) => FeedPage(title: widget.tag, keyOf: 'q:${widget.tag}', empty: const EmptyNote(icon: 'search', title: 'Пост алга', text: 'Энэ hashtag-тай пост олдсонгүй.'));
}

/// a page with a back button and one list of posts
class FeedPage extends StatelessWidget {
  const FeedPage({super.key, required this.title, required this.keyOf, required this.empty});
  final String title, keyOf;
  final Widget empty;
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Z.mint,
        body: Column(children: [
          PageHead(title),
          Expanded(
            child: ListenableBuilder(
              listenable: feed,
              builder: (_, _) => NotificationListener<ScrollNotification>(
                onNotification: (n) {
                  if (n.metrics.axis == Axis.vertical && n.metrics.extentAfter < 1200) feed.load(keyOf, more: true);
                  return false;
                },
                child: ListView(
                  padding: EdgeInsets.only(top: 6, bottom: 24 + MediaQuery.paddingOf(context).bottom),
                  children: [for (final w in postRows(feed.list(keyOf), feed.of(keyOf), onTag: openTag, onRetry: () => feed.load(keyOf), empty: empty)) Center(key: w.key, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: w))],
                ),
              ),
            ),
          ),
        ]),
      );
}

/// back, a title and something on the right
class PageHead extends StatelessWidget {
  const PageHead(this.title, {super.key, this.trailing, this.icon = 'left'});
  final String title, icon;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Padding(
            padding: EdgeInsets.fromLTRB(12, MediaQuery.paddingOf(context).top + 10, 16, 8),
            child: Row(children: [
              Semantics(button: true, label: 'Буцах', child: Press(onTap: () => Navigator.of(context).maybePop(), child: SizedBox(width: 42, height: 46, child: Center(child: Ico(icon, size: 23, color: Z.pine))))),
              const SizedBox(width: 4),
              Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.h(size: 21))),
              ?trailing,
            ]),
          ),
        ),
      );
}
