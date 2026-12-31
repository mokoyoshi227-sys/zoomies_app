import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../icons.dart';
import '../platform/platform.dart';
import '../status_look.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/common.dart';

/* ---------- making a status on the whole screen: write on a photo, a video or a colour; drag, resize and turn the words ---------- */
class StatusEditor extends StatefulWidget {
  const StatusEditor({super.key, this.file});
  final ChatFile? file;
  @override
  State<StatusEditor> createState() => _StatusEditorState();
}

class _StatusEditorState extends State<StatusEditor> {
  final texts = <StatusText>[];
  final ctl = TextEditingController(), focus = FocusNode();
  late String pet = st.curPet!.id;
  int back = 0;
  bool busy = false, leave = false, moved = false;

  StatusText? sel; // the last one touched: two fingers anywhere resize it
  StatusText? edit; // being written now
  StatusText? _was; // how it was before
  StatusText? _from; // where it was when the fingers came down
  Offset _start = Offset.zero, _finger = Offset.zero; // where the words were taken; where the finger first came down
  bool dragging = false, overTrash = false, midX = false, midY = false;

  VideoPlayerController? v;
  void Function()? _free;
  bool sound = false;

  ChatFile? get f => widget.file;

  @override
  void initState() {
    super.initState();
    if (f == null) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? write(null) : null);
    if (f?.kind == 'video') _video();
  }

  Future<void> _video() async {
    try {
      final (c, free) = await bytesVideo(f!.bytes, f!.ext, f!.mime);
      _free = free;
      await c.initialize();
      if (!mounted) {
        unawaited(c.dispose());
        return free();
      }
      await c.setLooping(true);
      await c.setVolume(0);
      setState(() => v = c);
      await c.play();
    } catch (_) {} // its first picture stays on the screen
  }

  @override
  void dispose() {
    v?.dispose();
    _free?.call();
    ctl.dispose();
    focus.dispose();
    super.dispose();
  }

  int get used => texts.where((t) => t != edit).fold(0, (n, t) => n + t.s.length + 1);

  /* ---------- writing ---------- */
  void write(StatusText? t) {
    if (busy) return;
    if (t == null && (texts.length >= statusTexts || used >= statusChars - 1)) return toast('Нэг төлөвт үүнээс олон бичвэр багтахгүй.');
    setState(() {
      _was = t?.copy();
      edit = t ?? StatusText(z: f == null ? 34 : 30, back: 0, font: sel?.font ?? 0, ink: sel?.ink ?? 0);
      if (t == null) texts.add(edit!);
      ctl.text = edit!.s;
      ctl.selection = TextSelection.collapsed(offset: ctl.text.length);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? focus.requestFocus() : null);
  }

  void done() {
    final t = edit;
    if (t == null) return;
    focus.unfocus();
    setState(() {
      t.s = ctl.text.replaceAll('\r', '').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
      if (t.s.isEmpty) {
        texts.remove(t);
        if (sel == t) sel = null;
      } else {
        // moved a little lower when it would land right on another one
        if (_was == null) {
          for (final o in texts) {
            if (o != t && (o.x - t.x).abs() < .06 && (o.y - t.y).abs() < .06) t.y += .12;
          }
        }
        t.fit();
        sel = t;
      }
      edit = _was = null;
    });
    _refit(t);
  }

  /// the letters may still be on their way: measured again once they are here
  void _refit(StatusText t) => GoogleFonts.pendingFonts().then((_) => mounted && texts.contains(t) && t != edit ? setState(t.fit) : null, onError: (_) {});

  /* ---------- moving ---------- */
  StatusText? _at(Offset p) => texts.reversed.where((t) => t.hit(p)).firstOrNull;

  void _down(ScaleStartDetails d, double k) {
    // one finger has already moved a little when this is told: what counts is where it came down
    final p = (d.pointerCount > 1 || _from != null ? d.localFocalPoint : _finger) / k, t = _at(p) ?? (d.pointerCount > 1 ? sel : null);
    if (t == null || busy) return;
    setState(() {
      // the last one touched is on top
      texts
        ..remove(t)
        ..add(t);
      sel = t;
      _from = t.copy();
      _start = p;
      dragging = true;
    });
  }

  void _move(ScaleUpdateDetails d, double k) {
    final t = sel, o = _from;
    if (t == null || o == null) return;
    final p = d.localFocalPoint / k, two = d.pointerCount > 1;
    setState(() {
      moved = true;
      t
        ..x = o.x + (p.dx - _start.dx) / stageW
        ..y = o.y + (p.dy - _start.dy) / stageH
        ..z = o.z;
      if (two) {
        t.z = (o.z * d.scale).clamp(textMin, textMax);
        var r = o.r + d.rotation;
        r = atan2(sin(r), cos(r));
        t.r = r.abs() < .08 ? 0 : r; // straight again when it is nearly so
      }
      final mx = !two && (t.x - .5).abs() < .018, my = !two && (t.y - .5).abs() < .012;
      if (mx) t.x = .5;
      if (my) t.y = .5;
      if ((mx && !midX) || (my && !midY)) HapticFeedback.selectionClick();
      midX = mx;
      midY = my;
      t.fit();
      final bin = !two && (p - _bin).distance < 34;
      if (bin && !overTrash) HapticFeedback.mediumImpact();
      overTrash = bin;
    });
  }

  void _up(ScaleEndDetails d) => setState(() {
        if (overTrash && sel != null) {
          texts.remove(sel);
          sel = null;
        }
        _from = null;
        dragging = overTrash = midX = midY = false;
      });

  static const _bin = Offset(stageW / 2, stageH - 40);

  void _wheel(PointerSignalEvent e, double k) {
    if (e is! PointerScrollEvent) return;
    final t = _at(e.localPosition / k);
    if (t == null) return;
    setState(() {
      moved = true;
      sel = t
        ..z = (t.z * exp(-e.scrollDelta.dy / 700)).clamp(textMin, textMax)
        ..fit();
    });
  }

  /* ---------- sending, leaving ---------- */
  Future<void> post() async {
    if (edit != null) done();
    if (busy || (f == null && texts.isEmpty)) return;
    setState(() => busy = true);
    final ok = await st.postStatus(pet, file: f, look: texts.isEmpty ? null : StatusLook(texts, back: back));
    if (!mounted) return;
    if (ok) {
      _go();
      toast('Төлөв нэмэгдлээ. Найзууд тань 24 цаг харна.');
    } else {
      setState(() => busy = false);
    }
  }

  void _go() {
    setState(() => leave = true);
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? Navigator.of(context).pop() : null);
  }

  void quit() {
    if (busy) return;
    if (edit != null) return done();
    if (texts.isEmpty) return _go();
    openSheet(
      'status-quit',
      (_) => SheetBody(title: 'Төлөвөө орхих уу?', children: [
        Text('Бичсэн зүйл тань хадгалагдахгүй.', style: Z.ui(size: 14, color: Z.muted)),
        const SizedBox(height: 16),
        const ZButton('Үргэлжлүүлэх', onTap: closeSheet),
        const SizedBox(height: 10),
        ZButton('Орхих', kind: BtnKind.danger, onTap: () {
          closeSheet();
          if (mounted) _go();
        }),
      ]),
    );
  }

  /* ---------- the screen ---------- */
  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context), thumb = f?.info['thumb'] as String?;
    return PopScope(
      canPop: leave || (texts.isEmpty && !busy),
      onPopInvokedWithResult: (did, _) => did ? null : quit(),
      child: Material(
        color: Colors.black,
        child: Stack(fit: StackFit.expand, children: [
          StatusBack(thumb: thumb, back: f == null ? back : null),
          _stage(),
          if (edit == null) ...[
            Positioned(
              left: 12, right: 12, top: pad.top + 10,
              child: Row(children: [
                _Round('close', 'Хаах', quit),
                const Spacer(),
                if (v != null) ...[
                  _Round(sound ? 'volume' : 'volumeOff', sound ? 'Дууг хаах' : 'Дууг нээх', () {
                    setState(() => sound = !sound);
                    v!.setVolume(sound ? 1 : 0);
                  }),
                  const SizedBox(width: 10),
                ],
                if (f == null) ...[_backBtn(), const SizedBox(width: 10)],
                _Round('type', 'Бичвэр нэмэх', () => write(null)),
              ]),
            ),
            Positioned(left: 14, right: 14, bottom: pad.bottom + 14, child: AnimatedOpacity(opacity: dragging ? 0 : 1, duration: const Duration(milliseconds: 160), child: IgnorePointer(ignoring: dragging, child: _bottom()))),
          ] else
            _writer(),
        ]),
      ),
    );
  }

  Widget _stage() => LayoutBuilder(builder: (context, box) {
        final k = StatusStage.scale(box.biggest);
        return Center(
          child: SizedBox(
            width: stageW * k, height: stageH * k,
            child: Listener(
              onPointerDown: (e) => _finger = e.localPosition,
              onPointerSignal: (e) => _wheel(e, k),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => write(_at(d.localPosition / k)),
                onScaleStart: (d) => _down(d, k),
                onScaleUpdate: (d) => _move(d, k),
                onScaleEnd: _up,
                child: Stack(fit: StackFit.expand, clipBehavior: Clip.none, children: [
                  StatusStage(media: _media(), texts: [for (final t in texts) if (t != edit) t], dim: overTrash ? sel : null),
                  if (midX) const Center(child: SizedBox(width: 1.5, height: double.infinity, child: ColoredBox(color: Z.lime))),
                  if (midY) const Center(child: SizedBox(width: double.infinity, height: 1.5, child: ColoredBox(color: Z.lime))),
                  if (dragging)
                    Positioned(
                      left: _bin.dx * k - 30, top: _bin.dy * k - 30,
                      child: AnimatedScale(
                        scale: overTrash ? 1.25 : 1,
                        duration: const Duration(milliseconds: 160),
                        child: Container(width: 60, height: 60, decoration: BoxDecoration(color: overTrash ? const Color(0xFFE5202B) : const Color(0x99000000), shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)), alignment: Alignment.center, child: const Ico('trash', size: 24, color: Colors.white)),
                      ),
                    )
                  else if (edit == null && !moved)
                    Positioned(
                      left: 20, right: 20, bottom: 84 * k,
                      child: IgnorePointer(
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(color: const Color(0x8C000000), borderRadius: BorderRadius.circular(20)),
                            child: Text(texts.isEmpty ? 'Бичих бол дэлгэц дээр дарна уу' : 'Чирж зөөнө. Хоёр хуруугаар томруулна, эргүүлнэ.', textAlign: TextAlign.center, style: Z.ui(size: 13, weight: FontWeight.w600, color: Colors.white)),
                          ),
                        ),
                      ),
                    ),
                ]),
              ),
            ),
          ),
        );
      });

  Widget? _media() {
    if (f == null) return null;
    if (f!.kind == 'image') return Image.memory(f!.bytes, fit: BoxFit.contain, gaplessPlayback: true);
    if (v == null) return const Center(child: Spinner(size: 30));
    return IgnorePointer(child: Center(child: AspectRatio(aspectRatio: v!.value.aspectRatio, child: VideoPlayer(v!))));
  }

  Widget _backBtn() => Semantics(
        button: true,
        label: 'Дэвсгэр өнгө солих',
        child: Press(
          onTap: () => setState(() => back = (back + 1) % statusBacks.length),
          child: Container(width: 46, height: 46, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2.5), gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: statusBacks[(back + 1) % statusBacks.length]))),
        ),
      );

  /// whose status it is, and the button that sends it
  Widget _bottom() {
    final wide = MediaQuery.sizeOf(context).width >= 350; // no room for the name on the smallest phones
    return Row(children: [
        Expanded(
          child: st.profiles.length < 2
              ? const SizedBox()
              : SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    for (final p in st.profiles)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Semantics(
                          button: true,
                          selected: p.id == pet,
                          label: p.name,
                          child: Press(
                            onTap: () => setState(() => pet = p.id),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: EdgeInsets.fromLTRB(3, 3, p.id == pet && wide ? 13 : 3, 3),
                              decoration: BoxDecoration(color: p.id == pet ? Colors.white : const Color(0x66000000), borderRadius: BorderRadius.circular(30)),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                PetPic(photo: p.photo, k: p.k, size: 38),
                                if (p.id == pet && wide) ...[
                                  const SizedBox(width: 8),
                                  ConstrainedBox(constraints: const BoxConstraints(maxWidth: 90), child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 13.5, weight: FontWeight.w800, color: Z.navy))),
                                ],
                              ]),
                            ),
                          ),
                        ),
                      ),
                  ]),
                ),
        ),
        const SizedBox(width: 10),
        SizedBox(width: 148, child: ZButton('Нийтлэх', icon: 'send', height: 50, busy: busy, onTap: f == null && texts.isEmpty ? null : post)),
      ]);
  }

  /* ---------- the words being written ---------- */
  Widget _writer() {
    final t = edit!, mq = MediaQuery.of(context), size = mq.size;
    // a little smaller beside the slider, so that the lines break in the same places as on the stage
    final k = min(StatusStage.scale(size), (size.width - 84) / 324);
    void set(VoidCallback go) {
      setState(go);
      focus.requestFocus();
    }

    return Positioned.fill(
      child: ColoredBox(
        color: const Color(0x99000000),
        child: Padding(
          padding: EdgeInsets.only(top: mq.padding.top + 10, bottom: max(mq.viewInsets.bottom, mq.padding.bottom) + 10),
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(children: [
                _Round(const ['alignL', 'alignC', 'alignR'][t.align], 'Мөрийн байрлал', () => set(() => t.align = const [1, 2, 0][t.align])),
                const SizedBox(width: 10),
                _Round('textBox', 'Бичвэрийн дэвсгэр', () => set(() => t.back = (t.back + 1) % 3), on: t.back != 0),
                const Spacer(),
                SizedBox(width: 112, child: ZButton('Болсон', height: 46, onTap: done)),
              ]),
            ),
            Expanded(
              child: Stack(children: [
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: done,
                    child: Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: 324 * k + 3),
                          child: IntrinsicWidth(
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 120),
                              constraints: BoxConstraints(minWidth: 40 * k),
                              padding: t.pad(k),
                              decoration: BoxDecoration(color: t.box, borderRadius: BorderRadius.circular(t.radius(k))),
                              child: MediaQuery.withNoTextScaling(
                                child: TextField(
                                  controller: ctl,
                                  focusNode: focus,
                                  autofocus: true,
                                  maxLines: null,
                                  keyboardType: TextInputType.multiline,
                                  textCapitalization: TextCapitalization.sentences,
                                  inputFormatters: [LengthLimitingTextInputFormatter(max(1, statusChars - used))],
                                  textAlign: t.textAlign,
                                  style: t.style(k),
                                  cursorColor: t.letters,
                                  onChanged: (_) => setState(() {}),
                                  decoration: InputDecoration.collapsed(hintText: 'Бичнэ үү', hintStyle: t.style(k).copyWith(color: t.letters.withValues(alpha: .5), shadows: const [])),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 2, top: 0, bottom: 0, width: 40,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 260),
                      child: RotatedBox(
                        quarterTurns: 3,
                        child: SliderTheme(
                          data: const SliderThemeData(trackHeight: 4, activeTrackColor: Colors.white, inactiveTrackColor: Color(0x66FFFFFF), thumbColor: Colors.white, overlayColor: Color(0x33FFFFFF)),
                          child: Slider(value: t.z.clamp(textMin, 80), min: textMin, max: 80, semanticFormatterCallback: (x) => 'Үсгийн хэмжээ ${x.round()}', onChanged: (x) => setState(() => t.z = x)),
                        ),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final (i, (name, style)) in statusFonts.indexed)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Semantics(
                        button: true,
                        selected: t.font == i,
                        child: Press(
                          onTap: () => set(() => t.font = i),
                          child: Container(
                            height: 40,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            decoration: BoxDecoration(color: t.font == i ? Colors.white : const Color(0x66000000), borderRadius: BorderRadius.circular(20)),
                            alignment: Alignment.center,
                            child: Text(name, style: style(15, t.font == i ? Z.navy : Colors.white)),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final (i, c) in statusInks.indexed)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Semantics(
                        button: true,
                        selected: t.ink == i,
                        label: 'Өнгө ${i + 1}',
                        child: Press(
                          onTap: () => set(() => t.ink = i),
                          child: Container(
                            width: 38, height: 38,
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: t.ink == i ? Colors.white : Colors.transparent, width: 2.5)),
                            child: DecoratedBox(decoration: BoxDecoration(color: c, shape: BoxShape.circle, border: Border.all(color: const Color(0xB3FFFFFF), width: 1.5))),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// a round see-through button on the picture
class _Round extends StatelessWidget {
  const _Round(this.icon, this.label, this.onTap, {this.on = false});
  final String icon, label;
  final VoidCallback onTap;
  final bool on;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: Press(
          onTap: onTap,
          child: Container(width: 46, height: 46, decoration: BoxDecoration(color: on ? Colors.white : const Color(0x73000000), shape: BoxShape.circle), alignment: Alignment.center, child: Ico(icon, size: 22, color: on ? Z.navy : Colors.white)),
        ),
      );
}
