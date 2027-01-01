import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../chat_media.dart';
import '../feed.dart';
import '../icons.dart';
import '../models.dart';
import '../status_look.dart' show statusBacks;
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'chats.dart' show chatMenu, chatRoute, menuItem;
import 'feed.dart';
import 'feed_pet.dart';

/* ---------- a new post ---------- */

/// the words being written; each #hashtag in them is violet
class TagText extends TextEditingController {
  Color? ink; // on a coloured back the tags have the colour of the words
  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final out = <TextSpan>[];
    var at = 0;
    for (final m in tagRe.allMatches(text)) {
      out
        ..add(TextSpan(text: text.substring(at, m.start)))
        ..add(TextSpan(text: m[0], style: TextStyle(color: ink ?? Z.chatInk, fontWeight: FontWeight.w700)));
      at = m.end;
    }
    return TextSpan(style: style, children: [...out, TextSpan(text: text.substring(at))]);
  }
}

/// [start]: 'photo', 'camera' or 'video' asks for that first
void openCompose({String start = '', String? pet}) {
  if (feed.ready == false) return toast('Сарвуу удахгүй нээгдэнэ.');
  if (st.curPet == null) return toast('Эхлээд тэжээвэр амьтнаа нэмнэ үү.');
  feedPlaying.value = null;
  navKey.currentState?.push(chatRoute(ComposePage(start: start, pet: pet)));
}

class ComposePage extends StatefulWidget {
  const ComposePage({super.key, this.start = '', this.pet});
  final String start;
  final String? pet;
  @override
  State<ComposePage> createState() => _ComposePageState();
}

class _ComposePageState extends State<ComposePage> {
  static const most = 4;
  final text = TagText(), focus = FocusNode();
  final String id = uuid(); // sending again after a lost connection never makes two posts
  final List<ChatFile> files = [];
  late String pet = widget.pet ?? st.curPet!.id;
  bool busy = false, picking = false, mixing = false; // mixing: a colour of one's own
  String aud = 'all', back = ''; // who sees it; the colour behind the words, '' = the first idea
  double hue = 250, light = .6;

  @override
  void initState() {
    super.initState();
    if (widget.start.isNotEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => add(widget.start));
  }

  @override
  void dispose() {
    text.dispose();
    focus.dispose();
    super.dispose();
  }

  late Pet _last = st.curPet!;
  Pet get who => _last = st.profiles.firstWhere((p) => p.id == pet, orElse: () => _last); // the pet may be deleted on another phone meanwhile
  bool get full => files.length >= most || files.any((f) => f.kind == 'video');
  bool get empty => files.isEmpty && text.text.trim().isEmpty;

  Future<void> add(String what) async {
    if (picking || busy) return;
    if (full || (what == 'video' && files.isNotEmpty)) return toast('Нэг постод $most хүртэл зураг эсвэл нэг бичлэг орно.');
    picking = true;
    final l = switch (what) {
      'video' => [?await pickVideo()],
      'camera' => [?await pickPhoto(camera: true)],
      _ => await pickPhotos(most - files.length),
    };
    picking = false;
    if (mounted && l.isNotEmpty) setState(() => files.addAll(l));
  }

  Future<void> send() async {
    if (busy || empty) return;
    final p = who;
    setState(() => busy = true);
    if (feed.pets[p.id] == null) await feed.loadPet(p.id);
    if (!mounted) return;
    // the first post waits until the pet has its @name
    if (feed.names && feed.pets[p.id]?.handle.isEmpty == true) {
      setState(() => busy = false);
      FocusScope.of(context).unfocus();
      return openHandle(p.id, p.name, then: () => mounted ? send() : null);
    }
    final bad = await feed.post(p, text.text.trim(), files, id: id, aud: aud, back: back);
    if (!mounted) return;
    setState(() => busy = false);
    if (bad.isNotEmpty) return toast(bad);
    Navigator.of(context).pop();
    toast(switch (aud) { 'me' => 'Постыг хадгаллаа. Зөвхөн танд харагдана.', 'follow' => 'Постыг дагагчдадаа нийтэллээ.', _ => 'Постыг нийтэллээ.' });
  }

  /// what was written is not lost by one tap on Back
  Future<void> leave() async {
    if (empty) return Navigator.of(context).pop();
    openSheet('leave', (_) => SheetBody(title: 'Постоо орхих уу?', children: [
          Text('Бичсэн зүйл, сонгосон зураг тань хадгалагдахгүй.', style: Z.ui(size: 14, color: Z.muted, height: 1.5)),
          const SizedBox(height: 16),
          ZButton('Орхих', kind: BtnKind.danger, onTap: () {
            closeSheet();
            if (mounted) Navigator.of(context).pop();
          }),
          const SizedBox(height: 8),
          const ZButton('Үргэлжлүүлэн бичих', onTap: closeSheet),
        ]));
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (did, _) => did || busy ? null : leave(),
        child: Scaffold(
          backgroundColor: Z.mint,
          body: Column(children: [
            PageHead(
              'Шинэ пост',
              icon: 'close',
              trailing: ListenableBuilder(
                listenable: text,
                builder: (_, _) => Semantics(
                  button: true,
                  enabled: !empty,
                  child: Press(
                    onTap: empty || busy ? null : send,
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 200),
                      opacity: empty ? .4 : 1,
                      child: Container(
                        height: 42,
                        constraints: const BoxConstraints(minWidth: 104),
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        decoration: BoxDecoration(color: Z.chatFill, borderRadius: BorderRadius.circular(21)),
                        alignment: Alignment.center,
                        child: busy ? const Spinner(color: Colors.white, size: 20) : Text('Нийтлэх', style: Z.ui(size: 14.5, weight: FontWeight.w800, color: Colors.white)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: AbsorbPointer(
                absorbing: busy,
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.paddingOf(context).bottom),
                  child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 608), child: _form())),
                ),
              ),
            ),
          ]),
        ),
      );

  Widget _form() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (st.profiles.length > 1) ...[
          Sideways(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final p in st.profiles) ...[ZChip(label: p.name, on: p.id == pet, leading: ClipOval(child: ColoredBox(color: Z.blueSoft, child: PetPic(photo: p.photo, k: p.k, size: 26))), onTap: () => setState(() => pet = p.id)), const SizedBox(width: 8)],
              ]),
            ),
          ),
          const SizedBox(height: 12),
        ],
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(26)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              SquarePic(PetCard.ofPet(who, ''), size: 44),
              const SizedBox(width: 11),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(who.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 15.5, weight: FontWeight.w800, color: Z.pine)),
                  const SizedBox(height: 4),
                  _who(),
                ]),
              ),
            ]),
            const SizedBox(height: 12),
            _words(),
            if (files.isNotEmpty) _pics() else ..._colours(),
            const SizedBox(height: 8),
            Align(alignment: Alignment.centerRight, child: Container(padding: const EdgeInsets.symmetric(horizontal: 6), decoration: BoxDecoration(color: Z.mint, borderRadius: BorderRadius.circular(23)), child: MediaTools(width: 44, onTap: add))),
          ]),
        ),
      ]);

  /// who will see it: opens a small menu
  Widget _who() {
    final (_, icon, name) = audience(aud);
    return Semantics(
      button: true,
      label: 'Хэнд харагдах: $name',
      excludeSemantics: true,
      child: Builder(
        builder: (c) => Press(
          scale: .95,
          onTap: () async {
            final box = c.findRenderObject() as RenderBox;
            final v = await chatMenu(context, box.localToGlobal(Offset(0, box.size.height + 4)), [for (final (k, i, t) in audiences) menuItem(k, i, t, k == aud ? Z.chatInk : null)]);
            if (v != null && mounted) setState(() => aud = v);
          },
          child: Container(
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: 11),
            decoration: BoxDecoration(color: Z.blueSoft, borderRadius: BorderRadius.circular(15)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Ico(icon, size: 14, color: Z.chatInk),
              const SizedBox(width: 6),
              Flexible(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 12.5, weight: FontWeight.w800, color: Z.chatInk))),
              const SizedBox(width: 5),
              Ico('chev', size: 12, color: Z.chatInk),
            ]),
          ),
        ),
      ),
    );
  }

  /// the words on the colour they will have; without one when photos come with them
  Widget _words() => LayoutBuilder(
        builder: (_, box) => ListenableBuilder(
          listenable: text,
          builder: (_, _) {
            final plain = files.isNotEmpty, two = wordsBack(back, id), ink = plain ? null : wordsInk(two);
            text.ink = ink;
            final style = plain ? Z.ui(size: 16.5, height: 1.45) : Z.ui(size: wordsSize(text.text.trim().length, box.maxWidth), weight: FontWeight.w800, color: ink, height: 1.38);
            return GestureDetector(
              onTap: focus.requestFocus,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                constraints: BoxConstraints(minHeight: plain ? 76 : min(box.maxWidth * .72, 320)),
                padding: EdgeInsets.symmetric(horizontal: plain ? 4 : 22, vertical: plain ? 4 : 18),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: plain ? [Z.card, Z.card] : two)),
                alignment: plain ? Alignment.topLeft : Alignment.center,
                child: TextField(
                  controller: text,
                  focusNode: focus,
                  minLines: 1,
                  maxLines: 14,
                  maxLength: 1800,
                  textAlign: plain ? TextAlign.start : TextAlign.center,
                  textCapitalization: TextCapitalization.sentences,
                  cursorColor: ink ?? Z.chatInk,
                  style: style,
                  decoration: InputDecoration(hintText: '${who.name} юу хийж байна? #hashtag', hintStyle: style.copyWith(color: ink?.withValues(alpha: .72) ?? Z.muted), hintMaxLines: 3, counterText: '', border: InputBorder.none, contentPadding: const EdgeInsets.symmetric(vertical: 10)),
                ),
              ),
            );
          },
        ),
      );

  void mix() => setState(() {
        mixing = true;
        final c = HSLColor.fromAHSL(1, hue, .72, light).toColor().toARGB32() & 0xFFFFFF;
        back = '#${c.toRadixString(16).padLeft(6, '0')}';
      });

  /// the app's own colours, and one to mix
  List<Widget> _colours() {
    final at = mixing ? -1 : int.tryParse(back) ?? autoBack(id);
    Widget dot(String label, bool on, Gradient g, VoidCallback tap) => Expanded(
          child: Semantics(
            button: true,
            selected: on,
            label: label,
            child: Press(
              scale: .88,
              onTap: tap,
              child: SizedBox(
                height: 46,
                child: Center(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 33, height: 33,
                    padding: EdgeInsets.all(on ? 3 : 0),
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: on ? Z.chatInk : Colors.transparent, width: 2)),
                    child: DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, gradient: g)),
                  ),
                ),
              ),
            ),
          ),
        );
    return [
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Row(children: [
            for (final (i, c) in statusBacks.indexed)
              dot('Өнгө ${i + 1}', at == i, LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: c), () => setState(() {
                    mixing = false;
                    back = '$i';
                  })),
            dot('Өөр өнгө сонгох', mixing, SweepGradient(colors: [for (var h = 0; h <= 360; h += 60) HSLColor.fromAHSL(1, h % 360, .85, .6).toColor()]), mix),
          ]),
        ),
      ),
      AnimatedSize(
        duration: const Duration(milliseconds: 260),
        curve: Z.ease,
        alignment: Alignment.topCenter,
        child: !mixing
            ? const SizedBox(width: double.infinity)
            : Column(children: [
                _bar('Өнгө', hue / 360, [for (var h = 0; h <= 360; h += 30) HSLColor.fromAHSL(1, h % 360, .72, .6).toColor()], (v) {
                  hue = v * 360;
                  mix();
                }),
                _bar('Гэрэлтэй, бараан', (light - .05) / .91, [for (final l in const [.05, .28, .5, .73, .96]) HSLColor.fromAHSL(1, hue % 360, .72, l).toColor()], (v) {
                  light = .05 + v * .91;
                  mix();
                }),
              ]),
      ),
    ];
  }

  Widget _bar(String label, double v, List<Color> colors, ValueChanged<double> set) => SizedBox(
        height: 44,
        child: Stack(alignment: Alignment.center, children: [
          Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Container(height: 16, decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: Z.line), gradient: LinearGradient(colors: colors)))),
          SliderTheme(
            data: const SliderThemeData(trackHeight: 16, activeTrackColor: Colors.transparent, inactiveTrackColor: Colors.transparent, thumbColor: Colors.white, overlayColor: Color(0x22564CD6), overlayShape: RoundSliderOverlayShape(overlayRadius: 20), thumbShape: RoundSliderThumbShape(enabledThumbRadius: 12, elevation: 3)),
            child: Slider(value: v.clamp(0, 1), semanticFormatterCallback: (x) => '$label ${(x * 100).round()}', onChanged: set),
          ),
        ]),
      );

  Widget _pics() => SizedBox(
        height: 132,
        child: Sideways(
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: files.length,
            separatorBuilder: (_, _) => const SizedBox(width: 9),
            itemBuilder: (_, i) {
              final f = files[i];
              return AspectRatio(
                aspectRatio: 1, // as it will be in the newsfeed
                child: Stack(fit: StackFit.expand, children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: f.kind == 'image' ? Image.memory(f.bytes, fit: BoxFit.cover, gaplessPlayback: true) : Stack(fit: StackFit.expand, children: [FeedPhoto(FeedMedia({'kind': 'video', ...f.info})), const Center(child: Ico('play', size: 32, color: Colors.white))]),
                  ),
                  Positioned(
                    right: 0, top: 0,
                    child: Semantics(
                      button: true,
                      label: 'Хасах',
                      child: Press(
                        onTap: () => setState(() => files.removeAt(i)),
                        child: Padding(padding: const EdgeInsets.all(6), child: Container(width: 30, height: 30, decoration: const BoxDecoration(color: Color(0xB3070F36), shape: BoxShape.circle), alignment: Alignment.center, child: const Ico('close', size: 13, color: Colors.white))),
                      ),
                    ),
                  ),
                ]),
              );
            },
          ),
        ),
      );
}
