import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';

import '../call.dart';
import '../icons.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'chats.dart';

/* ---------- a call on the whole screen: ringing, talking, ended ---------- */
Route<void>? _callRoute;

void showCall() {
  if (_callRoute?.isActive == true) return;
  FocusManager.instance.primaryFocus?.unfocus();
  navKey.currentState?.push(_callRoute = chatRoute<void>(const CallPage()));
}

class CallPage extends StatefulWidget {
  const CallPage({super.key});
  @override
  State<CallPage> createState() => _CallPageState();
}

class _CallPageState extends State<CallPage> with SingleTickerProviderStateMixin {
  late final pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1900))..repeat();
  Timer? tick;
  bool tools = true, swapped = false;

  @override
  void initState() {
    super.initState();
    calls.addListener(change);
    tick = Timer.periodic(const Duration(seconds: 1), (_) => mounted ? setState(() {}) : null);
  }

  void change() {
    if (!mounted) return;
    if (calls.phase == CallPhase.idle) {
      final r = _callRoute;
      if (r?.isActive == true) navKey.currentState?.removeRoute(r!);
      _callRoute = null;
      return;
    }
    setState(() {});
  }

  @override
  void dispose() {
    calls.removeListener(change);
    tick?.cancel();
    pulse.dispose();
    super.dispose();
  }

  Widget big(String icon, String text, VoidCallback go, {Color bg = const Color(0x33FFFFFF), Color ink = Colors.white, double size = 60}) => Semantics(
        button: true,
        label: text,
        child: ExcludeSemantics(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Press(onTap: go, scale: .9, child: Container(width: size, height: size, decoration: BoxDecoration(color: bg, shape: BoxShape.circle), alignment: Alignment.center, child: Ico(icon, size: size * .43, color: ink))),
            const SizedBox(height: 7),
            SizedBox(width: 76, child: Text(text, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 11.5, weight: FontWeight.w600, color: const Color(0xE6FFFFFF)))),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = calls.phase, c = st.convo(calls.thread), live = p == CallPhase.live, over = p == CallPhase.ended;
    final mine = calls.mineView, their = calls.theirView;
    final theirs = calls.video && calls.theirVideo && their != null && !over, me = calls.video && !calls.camOff && mine != null && !over;
    final showMineBig = me && (!theirs || swapped);
    final state = switch (p) {
      CallPhase.incoming => calls.video ? 'Видео дуудлага ирж байна' : 'Дуудлага ирж байна',
      CallPhase.calling => 'Залгаж байна…',
      CallPhase.connecting => 'Холбогдож байна…',
      CallPhase.live => calls.weak ? 'Холболт тасалдлаа…' : durText(calls.seconds.toDouble()),
      _ => calls.endText,
    };
    final pad = MediaQuery.paddingOf(context), size = MediaQuery.sizeOf(context);
    final hide = !tools && live && (theirs || me);
    Widget view(RTCVideoRenderer r, {required bool mirror, bool cover = true}) => RTCVideoView(r, key: ValueKey(r), mirror: mirror, objectFit: cover ? RTCVideoViewObjectFit.RTCVideoViewObjectFitCover : RTCVideoViewObjectFit.RTCVideoViewObjectFitContain);
    // on a wide screen their picture is shown whole instead of filling (and cutting) it
    final wide = size.width > size.height;
    return PopScope(
      canPop: false, // only the red button ends a call
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
        child: Material(
          color: const Color(0xFF1C1850),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => tools = !tools),
            child: Stack(children: [
              const Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF6459E2), Color(0xFF3A3298), Color(0xFF1C1850)])))),
              if (showMineBig) Positioned.fill(child: view(mine, mirror: calls.front, cover: !wide)) else if (theirs) Positioned.fill(child: view(their, mirror: false, cover: !wide)),
              if (showMineBig || theirs)
                Positioned.fill(
                  child: IgnorePointer(
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 220),
                      opacity: hide ? 0 : 1,
                      child: const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: [0, .28, .62, 1], colors: [Color(0xA61C1850), Color(0x001C1850), Color(0x001C1850), Color(0xD91C1850)]))),
                    ),
                  ),
                ),
              // who
              if (!hide)
                Positioned(
                  left: 24, right: 24, top: pad.top + (showMineBig || theirs ? 24 : max(36, size.height * .13)),
                  child: Column(children: [
                    if (!(showMineBig || theirs) && c != null) ...[
                      SizedBox(
                        width: 190, height: 190,
                        child: Stack(alignment: Alignment.center, children: [
                          if (!live && !over)
                            AnimatedBuilder(
                              animation: pulse,
                              builder: (_, _) => CustomPaint(size: const Size(190, 190), painter: _Waves(pulse.value)),
                            ),
                          Container(padding: const EdgeInsets.all(5), decoration: const BoxDecoration(color: Color(0x40FFFFFF), shape: BoxShape.circle), child: ConvoPic(c, size: 118)),
                        ]),
                      ),
                      const SizedBox(height: 14),
                    ],
                    Text(c?.name ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 26, weight: FontWeight.w800, color: Colors.white, spacing: -.5)),
                    if ((c?.other?.o ?? '').isNotEmpty) Text(c!.other!.o, style: Z.ui(size: 13.5, weight: FontWeight.w600, color: const Color(0xCCFFFFFF))),
                    const SizedBox(height: 6),
                    Text(state, textAlign: TextAlign.center, style: Z.ui(size: 15, weight: FontWeight.w700, color: Colors.white)),
                    if (live && calls.video && !calls.theirVideo) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Нөгөө талын камер унтраалттай', style: Z.ui(size: 12.5, color: const Color(0xCCFFFFFF)))),
                  ]),
                ),
              // the small picture: tap to change places
              if (theirs && me)
                Positioned(
                  right: 16, top: pad.top + 18,
                  child: Semantics(
                    button: true,
                    label: 'Дэлгэц солих',
                    child: GestureDetector(
                      onTap: () => setState(() => swapped = !swapped),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Container(width: 104, height: 150, color: const Color(0xFF2B2570), child: showMineBig ? view(their, mirror: false) : view(mine, mirror: calls.front)),
                      ),
                    ),
                  ),
                ),
              if (!hide)
                Positioned(
                  left: 0, right: 0, bottom: pad.bottom + 34,
                  child: over
                      ? const SizedBox()
                      : p == CallPhase.incoming
                          ? Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                              big('hangup', 'Татгалзах', () => calls.hangUp(text: 'Дуудлагаас татгалзлаа'), bg: const Color(0xFFE5402A), size: 72),
                              const SizedBox(width: 68),
                              big(calls.video ? 'video' : 'call', 'Авах', calls.answer, bg: const Color(0xFF2FB457), size: 72),
                            ])
                          : Column(mainAxisSize: MainAxisSize.min, children: [
                              Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 14, children: [
                                big(calls.muted ? 'micOff' : 'mic', calls.muted ? 'Дуу хаалттай' : 'Микрофон', calls.toggleMute, bg: calls.muted ? Colors.white : const Color(0x33FFFFFF), ink: calls.muted ? Z.chatFill : Colors.white),
                                if (calls.video) ...[
                                  big(calls.camOff ? 'videoOff' : 'video', 'Камер', calls.toggleCam, bg: calls.camOff ? Colors.white : const Color(0x33FFFFFF), ink: calls.camOff ? Z.chatFill : Colors.white),
                                  if (!kIsWeb || const [TargetPlatform.android, TargetPlatform.iOS].contains(defaultTargetPlatform)) big('flip', 'Эргүүлэх', calls.flipCam), // a computer has one camera
                                ],
                                if (!kIsWeb) big('volume', 'Чанга яригч', calls.toggleSpeaker, bg: calls.speaker ? Colors.white : const Color(0x33FFFFFF), ink: calls.speaker ? Z.chatFill : Colors.white),
                              ]),
                              const SizedBox(height: 22),
                              big('hangup', 'Дуусгах', () => calls.hangUp(), bg: const Color(0xFFE5402A), size: 72),
                            ]),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// «Авах» was tapped outside the app: until the call is found nothing else of the app is seen. The phone may still be locked
class CallCover extends StatelessWidget {
  const CallCover({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: calls,
        child: child,
        builder: (context, child) => Stack(fit: StackFit.expand, children: [
          ExcludeSemantics(excluding: calls.finding, child: child!),
          if (calls.finding)
            Material(
              color: const Color(0xFF1C1850),
              child: DecoratedBox(
                decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF6459E2), Color(0xFF3A3298), Color(0xFF1C1850)])),
                child: SafeArea(
                  minimum: const EdgeInsets.all(34),
                  child: Column(children: [
                    const Spacer(),
                    Text('Холбогдож байна…', style: Z.ui(size: 20, weight: FontWeight.w800, color: Colors.white)),
                    const Spacer(),
                    Semantics(
                      button: true,
                      label: 'Болих',
                      child: Press(onTap: calls.giveUp, scale: .9, child: Container(width: 72, height: 72, decoration: const BoxDecoration(color: Color(0xFFE5402A), shape: BoxShape.circle), alignment: Alignment.center, child: const Ico('hangup', size: 31, color: Colors.white))),
                    ),
                  ]),
                ),
              ),
            ),
        ]),
      );
}

/// rings that spread from the picture while it rings
class _Waves extends CustomPainter {
  _Waves(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size s) {
    for (final d in [0.0, .5]) {
      final k = (t + d) % 1;
      canvas.drawCircle(s.center(Offset.zero), 62 + 33 * k, Paint()..color = Colors.white.withValues(alpha: .2 * (1 - k)));
    }
  }

  @override
  bool shouldRepaint(_Waves o) => o.t != t;
}
