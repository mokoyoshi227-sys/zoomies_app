import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import '../icons.dart';
import '../platform/platform.dart';
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import '../widgets/pup.dart';
import 'sheets.dart' show openPrivacy, showIncoming;

/* ---------- opening animation ---------- */
class Splash extends StatefulWidget {
  const Splash({super.key});
  @override
  State<Splash> createState() => _SplashState();
}

class _SplashState extends State<Splash> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..forward();
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: Colors.white,
        child: Center(
          child: AnimatedBuilder(
            animation: c,
            builder: (_, child) {
              final v = Z.spring.transform(c.value.clamp(0, 1));
              return Opacity(opacity: c.value.clamp(0, 1), child: Transform.scale(scale: .6 + .4 * v, child: child));
            },
            child: Wordmark(size: 64, color: Z.pine),
          ),
        ),
      );
}

/* ---------- welcome ---------- */
/// a rectangle whose top edge bows upward: the middle is at the top, the sides [bulge] lower
class _Dome extends CustomClipper<Path> {
  const _Dome(this.bulge);
  final double bulge;
  @override
  Path getClip(Size s) => Path()
    ..moveTo(0, bulge)
    ..quadraticBezierTo(s.width / 2, -bulge, s.width, bulge)
    ..lineTo(s.width, s.height)
    ..lineTo(0, s.height)
    ..close();
  @override
  bool shouldReclip(_Dome old) => old.bulge != bulge;
}

/// The app's strong points, one at a time: they slide on by themselves every few seconds, and can be
/// swiped by hand (which restarts the timer). It goes round endlessly.
class _Perks extends StatefulWidget {
  const _Perks();
  static const items = [
    ('heart', 'Эрүүл мэндийн тэмдэглэл', 'Хооллолт, алхалт, эм, вакциныг нэг дор бүртгэж, цагт нь сануулна.'),
    ('bowl', 'Хоол дуусахаас өмнө', 'Уут дуусахаас хэдэн хоногийн өмнө сануулж, нэг товчоор дахин захиална.'),
    ('truck', 'Гэрт нь хүргэнэ', 'Хоол, тоглоом, хэрэгслээ захиалж, од цуглуулан хөнгөлөлт аваарай.'),
    ('clinic', 'Ойрын мал эмнэлэг', 'Газрын зургаас эмнэлгээ олоод, цагаа шууд захиална.'),
    ('adopt', 'Үрчлэлт', 'Шинэ гэр хайж буй амьтадтай танилцаж, гэр бүлдээ аваарай.'),
    ('qr', 'QR хүзүүвч', 'Алдагдвал олсон хүн уншуулахад танд шууд мэдэгдэл ирнэ.'),
  ];
  @override
  State<_Perks> createState() => _PerksState();
}

class _PerksState extends State<_Perks> {
  static const n = 6; // _Perks.items.length
  final pages = PageController(initialPage: n * 500);
  int at = 0;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    _restart();
  }

  void _restart() {
    timer?.cancel();
    timer = Timer.periodic(const Duration(milliseconds: 3600), (_) {
      if (pages.hasClients && !(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) pages.nextPage(duration: const Duration(milliseconds: 650), curve: Z.ease);
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget slide(int i) {
      final (icon, title, text) = _Perks.items[i];
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Row(children: [
          IconTile(icon: icon, fg: Z.navy, bg: i.isEven ? Z.lime : const Color(0xFF899DFE), size: 70, radius: 22),
          const SizedBox(width: 16),
          Expanded(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              // a long title shrinks a little rather than being cut off
              FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(title, maxLines: 1, style: Z.ui(size: 19, weight: FontWeight.w800, color: Z.ink, spacing: -.3))),
              const SizedBox(height: 5),
              Text(text, maxLines: 3, overflow: TextOverflow.ellipsis, style: Z.ui(size: 15, color: Z.muted, height: 1.4)),
            ]),
          ),
        ]),
      );
    }

    return FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(
        width: min(480.0, MediaQuery.sizeOf(context).width),
        height: 138,
        child: Column(children: [
          Expanded(
            child: NotificationListener<ScrollStartNotification>(
              // a swipe by hand: wait a full interval before sliding on again
              onNotification: (e) {
                if (e.dragDetails != null) _restart();
                return false;
              },
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(dragDevices: {...PointerDeviceKind.values}),
                child: PageView.builder(
                  controller: pages,
                  onPageChanged: (p) => setState(() => at = p % n),
                  itemBuilder: (_, p) => slide(p % n),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          // which one is showing
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < n; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 350),
                curve: Z.ease,
                width: i == at ? 22 : 8, height: 8,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                decoration: BoxDecoration(color: i == at ? Z.pine : Z.pine.withValues(alpha: .18), borderRadius: BorderRadius.circular(4)),
              ),
          ]),
        ]),
      ),
    );
  }
}

class _WelcomePhoto extends StatelessWidget {
  const _WelcomePhoto();
  @override
  Widget build(BuildContext context) {
    // already decoded behind the splash: there from the first frame. Otherwise it fades in once it is ready
    Widget soft(BuildContext _, Widget child, int? frame, bool atOnce) => atOnce ? child : AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: const Duration(milliseconds: 500), child: child);
    return ValueListenableBuilder(
      valueListenable: welcomePic,
      // the icon's blue is underneath: it is all there is when no photo is set or the phone is offline
      builder: (_, pic, _) => Stack(fit: StackFit.expand, children: [
        const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF3B4FE6), Color(0xFF8293FF)]))),
        if (pic != null)
          Image.memory(
            pic, fit: BoxFit.cover, alignment: Alignment.bottomCenter, gaplessPlayback: true,
            errorBuilder: (_, _, _) => const SizedBox(),
            frameBuilder: (c, child, frame, atOnce) => soft(
                c,
                Stack(fit: StackFit.expand, children: [
                  child,
                  // a soft shade keeps the white logo readable on a light photo
                  const Align(
                    alignment: Alignment.topCenter,
                    child: FractionallySizedBox(heightFactor: .42, widthFactor: 1, child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x61070F36), Color(0x00070F36)])))),
                  ),
                ]),
                frame,
                atOnce),
          ),
      ]),
    );
  }
}

/// Loads and decodes the first screen's photo while the splash is up, so the screen opens with it in place.
Future<void> readyWelcomePhoto() async {
  await loadWelcomePic();
  final pic = welcomePic.value;
  if (pic != null) await _decode(MemoryImage(pic));
}

/// into the image cache; a picture that cannot be read is skipped
Future<void> _decode(ImageProvider p) {
  final done = Completer<void>(), stream = p.resolve(ImageConfiguration.empty);
  late final ImageStreamListener l;
  void end() {
    if (!done.isCompleted) done.complete();
    stream.removeListener(l);
  }

  l = ImageStreamListener((_, _) => end(), onError: (_, _) => end());
  stream.addListener(l);
  return done.future;
}

/// a slow, slight zoom out: movement that never uncovers the photo's edges
class _Settle extends StatelessWidget {
  const _Settle({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => ClipRect(
        child: TweenAnimationBuilder(
          tween: Tween(begin: 1.06, end: 1.0),
          duration: const Duration(milliseconds: 1600),
          curve: Z.ease,
          builder: (_, v, child) => Transform.scale(scale: v, alignment: Alignment.bottomCenter, child: child),
          child: child,
        ),
      );
}

/// the first screen's photo, when the admin panel has set one (else a plain blue is shown)
final welcomePic = ValueNotifier<Uint8List?>(null);
Future<void>? _welcomeLoad;

/// fetched once per start; offline, or with no photo set, nothing changes
Future<void> loadWelcomePic() => _welcomeLoad ??= () async {
      try {
        final r = await http.get(Uri.parse(welcomePicUrl)).timeout(const Duration(seconds: 12));
        if (r.statusCode == 200 && (r.headers['content-type'] ?? '').startsWith('image/')) welcomePic.value = r.bodyBytes;
      } catch (_) {}
    }();

class Welcome extends StatefulWidget {
  const Welcome({super.key});
  @override
  State<Welcome> createState() => _WelcomeState();
}

class _WelcomeState extends State<Welcome> {
  @override
  void initState() {
    super.initState();
    loadWelcomePic(); // after signing out: the start of the app did not need it
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.of(context).padding;
    final h = MediaQuery.sizeOf(context).height;
    // the white dome: its middle is a little above 57% of the screen (higher on a short screen, so the
    // perks above the buttons get at least 150 px), its sides [bulge] lower
    final top = min(h * .57, h - pad.bottom - 34 - 108 - 10 - 150 - 22);
    const bulge = 40.0;
    return ColoredBox(
      color: Z.card,
      child: Stack(fit: StackFit.expand, children: [
        // the photo fills the part above the dome, so the pet stays in view
        Positioned(left: 0, right: 0, top: 0, bottom: h - top - bulge, child: const _Settle(child: _WelcomePhoto())),
        Positioned(
          left: 0, right: 0, bottom: 0, height: h - top,
          child: ClipPath(clipper: const _Dome(bulge), child: ColoredBox(color: Z.card)), // there from the start: raising it would bare what is behind
        ),
        // what the app does, on the white dome above the buttons (the buttons take about 108 px)
        Positioned(
          left: 0, right: 0, top: top + bulge * .55, bottom: pad.bottom + 34 + 108 + 10,
          child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480), child: const Rise(delay: 900, ms: 800, dy: 20, child: _Perks()))),
        ),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: EdgeInsets.fromLTRB(28, pad.top + 60, 28, pad.bottom + 34),
              child: Column(children: [
                Rise(
                  ms: 900,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    DecoratedBox(
                      decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x47070F36), blurRadius: 16, offset: Offset(0, 2))], shape: BoxShape.rectangle),
                      child: Wordmark(size: 72, color: Colors.white),
                    ),
                    Text('Тэжээвэр амьтдад зориулсан апп', style: Z.ui(size: 12, weight: FontWeight.w400, color: Colors.white, spacing: .1).copyWith(shadows: const [Shadow(color: Color(0x59070F36), blurRadius: 3, offset: Offset(0, 1))])),
                  ]),
                ),
                const Spacer(),
                Rise(
                  delay: 1200,
                  ms: 800,
                  child: Column(children: [
                    TextLink('Бүртгэлтэй юу? ', bold: 'Нэвтрэх', onTap: () => st.go('login')),
                    const SizedBox(height: 14),
                    SwipeButton('Бүртгэл үүсгэх', onConfirm: () => st.go('signup')),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

class _Steps extends StatelessWidget {
  const _Steps(this.n);
  final int n;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 1; i <= 2; i++)
          Container(width: i <= n ? 22 : 8, height: 8, margin: const EdgeInsets.only(left: 4), decoration: BoxDecoration(color: i <= n ? Z.orange : Z.leaf, borderRadius: BorderRadius.circular(4))),
        const SizedBox(width: 6),
        Text('$n/2', style: Z.ui(size: 12, weight: FontWeight.w700, color: Z.muted)),
      ]);
}

/// header + peeking puppy + white form card: shared by sign up and log in.
///
/// It always fits the screen, so the page never scrolls: the card sits at the bottom at its own height,
/// and the puppy takes whatever room is left above it (hiding when there is too little). On short
/// screens the fields and the header get tighter, and if even that is not enough the form shrinks.
class _AuthFrame extends StatelessWidget {
  const _AuthFrame({required this.title, required this.text, required this.form, this.steps, this.onBack});
  final VoidCallback? onBack;
  final String title, text;
  final Widget form;
  final int? steps;
  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final kb = MediaQuery.viewInsetsOf(context).bottom; // the on-screen keyboard
    return ColoredBox(
      color: Z.mint,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: LayoutBuilder(builder: (context, box) {
            final w = box.maxWidth, h = box.maxHeight - kb;
            final dense = h < 760, tight = h < 620;
            final head = Padding(
              padding: EdgeInsets.fromLTRB(20, pad.top + (dense ? 8 : 12), 20, 0),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  CircleBtn(icon: 'back', label: 'Буцах', onTap: onBack ?? () => st.go('welcome', back: true)),
                  const Spacer(),
                  if (steps != null) _Steps(steps!),
                ]),
                Padding(
                  padding: EdgeInsets.fromLTRB(4, dense ? 8 : 14, 4, 0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: Z.ui(size: dense ? 24 : 28, weight: FontWeight.w600, color: Z.ink, spacing: -.5)),
                    if (!tight) ...[
                      SizedBox(height: dense ? 4 : 8),
                      Text(text, style: Z.ui(size: dense ? 13 : 14, color: Z.muted, height: 1.45)),
                    ],
                  ]),
                ),
              ]),
            );
            final card = Container(
              decoration: BoxDecoration(color: Z.card, borderRadius: const BorderRadius.vertical(top: Radius.circular(30)), boxShadow: [BoxShadow(color: Z.pine.withValues(alpha: .06), blurRadius: 30, offset: const Offset(0, -10))]),
              padding: EdgeInsets.fromLTRB(20, dense ? 28 : 34, 20, (dense ? 14 : 20) + (kb > 0 ? 0 : pad.bottom)),
              // the last resort on a very small screen: the form shrinks rather than scroll
              child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.topCenter, child: SizedBox(width: w - 40, child: DenseFields(dense: dense, child: form))),
            );
            return CustomMultiChildLayout(
              delegate: _AuthLayout(kb: kb, maxPup: min(300.0, w * .76)),
              children: [
                LayoutId(id: 'head', child: head),
                LayoutId(id: 'card', child: card),
                // last, so it is drawn over the card and its paws hang over the card's edge
                LayoutId(id: 'pup', child: const IgnorePointer(child: PeekPup())),
              ],
            );
          }),
        ),
      ),
    );
  }
}

/// header at the top, card at the bottom (above the keyboard), the puppy as big as fits in between
class _AuthLayout extends MultiChildLayoutDelegate {
  _AuthLayout({required this.kb, required this.maxPup});
  final double kb, maxPup;
  @override
  void performLayout(Size size) {
    final w = size.width, h = size.height - kb;
    final head = layoutChild('head', BoxConstraints.tightFor(width: w));
    final card = layoutChild('card', BoxConstraints(minWidth: w, maxWidth: w, maxHeight: max(0.0, h - head.height)));
    final top = h - card.height;
    positionChild('head', Offset.zero);
    positionChild('card', Offset(0, top));
    var pw = min(maxPup, (top - head.height - 6) / PeekPup.edge);
    if (pw < 96) pw = 0; // too small to be cute: leave it out
    layoutChild('pup', BoxConstraints.tight(Size(pw, pw * PeekPup.aspect)));
    positionChild('pup', Offset((w - pw) / 2, top - pw * PeekPup.edge));
  }

  @override
  bool shouldRelayout(_AuthLayout old) => old.kb != kb || old.maxPup != maxPup;
}

String _authMsg(Object e) => e is AuthException ? '${e.code ?? ''} ${e.message}' : e.toString();

/* ---------- signing in with Google ---------- */
const _gLogo = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#4285F4" d="M22.56 12.25c0-.78-.07-1.53-.2-2.25H12v4.26h5.92a5.06 5.06 0 0 1-2.2 3.32v2.77h3.57c2.08-1.92 3.27-4.74 3.27-8.1z"/><path fill="#34A853" d="M12 23c2.97 0 5.46-.98 7.28-2.66l-3.57-2.77c-.98.66-2.23 1.06-3.71 1.06-2.86 0-5.29-1.93-6.16-4.53H2.18v2.84C3.99 20.53 7.7 23 12 23z"/><path fill="#FBBC05" d="M5.84 14.09c-.22-.66-.35-1.36-.35-2.09s.13-1.43.35-2.09V7.07H2.18C1.43 8.55 1 10.22 1 12s.43 3.45 1.18 4.93l3.66-2.84z"/><path fill="#EA4335" d="M12 5.38c1.62 0 3.06.56 4.21 1.64l3.15-3.15C17.45 2.09 14.97 1 12 1 7.7 1 3.99 3.47 2.18 7.07l3.66 2.84c.87-2.6 3.3-4.53 6.16-4.53z"/></svg>';

/// "or", and the button that goes to Google's page; nothing at all until Google is switched on in Supabase
class _Google extends StatefulWidget {
  const _Google({this.or = true});
  final bool or; // the line with "or"; sign up has no room for it next to the puppy
  @override
  State<_Google> createState() => _GoogleState();
}

class _GoogleState extends State<_Google> {
  bool busy = false;

  Future<void> go() async {
    if (inAppBrowser()) return toast('Энэ цонхонд Google-ээр нэвтрэх боломжгүй. Цэснээс нь «Chrome-оор нээх» эсвэл «Safari-аар нээх»-ийг сонгоно уу.');
    setState(() => busy = true);
    final ok = await st.startGoogle();
    if (!ok) toast('Google-ийн хуудсыг нээж чадсангүй. Интернэт холболтоо шалгана уу.');
    await Future.delayed(Duration(seconds: ok ? 6 : 0)); // the page is leaving; back to normal if it did not
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!st.hasGoogle) return const SizedBox();
    final line = Expanded(child: Container(height: 1, color: Z.line));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(height: widget.or ? 14 : 10),
      if (widget.or) Row(children: [line, Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text('эсвэл', style: Z.ui(size: 12, weight: FontWeight.w600, color: Z.muted))), line]),
      if (widget.or) const SizedBox(height: 10),
      Semantics(
        button: true,
        child: Press(
          onTap: busy ? null : go,
          scale: .97,
          child: Container(
            height: 50,
            decoration: BoxDecoration(color: Z.dark ? Z.mint : Colors.white, borderRadius: BorderRadius.circular(28), border: Border.all(color: Z.line, width: 1.5)),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              busy ? Spinner(color: Z.pine, size: 20) : const SvgArt(_gLogo, width: 20, height: 20),
              const SizedBox(width: 11),
              Flexible(child: Text('Google-ээр үргэлжлүүлэх', maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 15, weight: FontWeight.w700))),
            ]),
          ),
        ),
      ),
    ]);
  }
}

class _Consent extends StatelessWidget {
  const _Consent();
  @override
  Widget build(BuildContext context) => Center(
        child: GestureDetector(
          onTap: openPrivacy,
          child: Text.rich(
            TextSpan(children: [
              const TextSpan(text: 'Бүртгүүлснээр '),
              TextSpan(text: 'нууцлалын бодлого', style: TextStyle(color: Z.pine, fontWeight: FontWeight.w700, decoration: TextDecoration.underline)),
              const TextSpan(text: '-ыг зөвшөөрнө.'),
            ]),
            textAlign: TextAlign.center,
            style: Z.ui(size: 12, color: Z.muted),
          ),
        ),
      );
}

/// the first time somebody comes from Google: what Google does not tell
class Finish extends StatefulWidget {
  const Finish({super.key});
  @override
  State<Finish> createState() => _FinishState();
}

class _FinishState extends State<Finish> {
  late final name = TextEditingController(text: st.user?.name == 'Zoomies' ? '' : st.user?.name), phone = TextEditingController(text: st.user?.phone);
  bool isOrg = st.orgAccount, busy = false, badN = false, badP = false;
  int tries = 0;

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final n = name.text.trim();
    setState(() {
      tries++;
      badN = n.length < 2;
      badP = !phoneOk(phone.text);
    });
    if (badN || badP) return;
    setState(() => busy = true);
    final ok = await st.saveFinish(n.length > 40 ? n.substring(0, 40) : n, phone.text.trim(), isOrg);
    if (!mounted) return;
    setState(() => busy = false);
    ok ? st.enterApp() : toast('Хадгалж чадсангүй. Интернэт холболтоо шалгаад дахин оролдоно уу.');
  }

  Future<void> leave() async {
    await st.logout();
    st.go('welcome', back: true);
  }

  @override
  Widget build(BuildContext context) => _AuthFrame(
        title: 'Бараг боллоо!',
        text: 'Google-ээр нэвтэрлээ. Захиалга хүргэх, холбогдоход хэрэгтэй хоёр зүйл үлдлээ.',
        steps: 1,
        onBack: leave,
        form: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (st.hasOrgs) ...[
            Seg(items: const [('user', 'Хувь хүн'), ('org', 'Байгууллага')], value: isOrg ? 'org' : 'user', bg: Z.mint, onChanged: (v) => setState(() => isOrg = v == 'org')),
            const SizedBox(height: 12),
          ],
          ZField(key: ValueKey('n$tries'), label: isOrg ? 'Хариуцсан хүн' : 'Таны нэр', controller: name, hint: 'Болормаа', fill: Z.mint, bad: badN, error: 'Нэрээ оруулна уу.', autofill: const [AutofillHints.givenName], onChanged: (_) => setState(() => badN = false)),
          ZField(key: ValueKey('p$tries'), label: 'Утасны дугаар', controller: phone, hint: '9911 2233', fill: Z.mint, keyboard: TextInputType.number, maxLength: 9, formatters: [PhoneFormatter()], bad: badP, error: '8 оронтой дугаар оруулна уу.', autofill: const [AutofillHints.telephoneNumber], onChanged: (_) => setState(() => badP = false)),
          const SizedBox(height: 6),
          SwipeButton('Үргэлжлүүлэх', busy: busy, onConfirm: submit),
          const SizedBox(height: 12),
          const _Consent(),
          TextLink('${st.user?.email ?? ''} биш үү? ', bold: 'Гарах', onTap: leave),
        ]),
      );
}

/* ---------- sign up ---------- */
class SignUp extends StatefulWidget {
  const SignUp({super.key});
  @override
  State<SignUp> createState() => _SignUpState();
}

class _SignUpState extends State<SignUp> {
  final name = TextEditingController(), email = TextEditingController(), phone = TextEditingController(), pass = TextEditingController();
  final bad = <String, bool>{};
  final err = <String, String>{};
  bool isOrg = false; // signing up as a clinic or a shelter
  bool show = false, busy = false;
  int tries = 0;

  @override
  void initState() {
    super.initState();
    final u = st.loadSaved()?['user'];
    if (u is Map && (u['id'] ?? '').toString().isEmpty) {
      name.text = (u['name'] ?? '').toString();
      email.text = (u['email'] ?? '').toString();
      phone.text = (u['phone'] ?? '').toString();
    }
  }

  void fieldErr(String k, String m) => setState(() {
        tries++;
        bad[k] = true;
        err[k] = m;
      });

  Future<void> submit() async {
    final checks = {
      'name': name.text.trim().length >= 2,
      'email': emailOk(email.text),
      'phone': phoneOk(phone.text),
      'pass': pass.text.length >= 6,
    };
    setState(() {
      tries++;
      err.clear();
      checks.forEach((k, ok) => bad[k] = !ok);
    });
    if (checks.values.contains(false)) return;
    setState(() => busy = true);
    final n = name.text.trim(), e = email.text.trim(), ph = phone.text.trim();
    AuthResponse res;
    try {
      res = await sb.auth.signUp(email: e, password: pass.text, data: {'name': n, 'phone': ph, if (isOrg) 'account': 'org'});
    } catch (ex) {
      setState(() => busy = false);
      final m = _authMsg(ex);
      if (RegExp('already|exists|registered', caseSensitive: false).hasMatch(m)) return fieldErr('email', 'Энэ имэйлээр бүртгэл байна. Доорх "Нэвтрэх" дээр дарна уу.');
      if (RegExp('password', caseSensitive: false).hasMatch(m)) return fieldErr('pass', 'Нууц үг хэт энгийн байна. Илүү урт, үсэг тоо холилдсон нууц үг оруулна уу.');
      if (RegExp('email', caseSensitive: false).hasMatch(m) && RegExp('invalid', caseSensitive: false).hasMatch(m)) return fieldErr('email', 'Имэйл хаяг буруу байна.');
      if (RegExp('rate|too many|429', caseSensitive: false).hasMatch(m)) return toast('Хэт олон оролдлого боллоо. Хэдэн минутын дараа дахин оролдоно уу.');
      if (RegExp('network|fetch|socket|failed host', caseSensitive: false).hasMatch(m)) return toast('Интернэт холболтоо шалгаад дахин оролдоно уу.');
      return toast('Бүртгэл үүсгэж чадсангүй: ${ex is AuthException ? ex.message : 'алдаа'}');
    }
    setState(() => busy = false);
    if (res.session == null) {
      // email confirmation is switched on in Supabase
      pass.clear();
      Login.prefill = e;
      st.go('login');
      Future.delayed(const Duration(milliseconds: 500), () => toast('$e хаяг руу баталгаажуулах холбоос илгээлээ. Түүн дээр дараад нэвтэрнэ үү.'));
      return;
    }
    final local = st.loadSaved();
    final lu = local?['user'];
    final same = lu is Map && (lu['email'] ?? '').toString().toLowerCase() == e.toLowerCase();
    if (same) {
      st.restore(local!);
    } else {
      st.resetLocal();
    }
    st.signedInAs(res.user!, same ? local : null);
    st.user!
      ..name = n
      ..email = e
      ..phone = ph;
    st.save();
    pass.clear();
    if (st.profiles.isNotEmpty) {
      try {
        await st.cloudLoad();
      } catch (_) {}
      st.enterApp();
      Future.delayed(const Duration(milliseconds: 700), () => toast('Тавтай морил, $n! Таны мэдээллийг серверт хадгаллаа.'));
    } else if (isOrg) {
      st.go('org'); // step 2: the organisation's own details
    } else {
      st.editPets = false;
      st.openPets();
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AuthFrame(
      title: isOrg ? 'Байгууллага бүртгүүлэх' : 'Бүртгэл үүсгэх',
      text: isOrg ? 'Малын эмнэлэг, асрамжийн газарт. Дараагийн алхамд байгууллагынхаа мэдээллийг оруулна.' : 'Бүртгүүлээд эхний захиалгадаа 10% хөнгөлөлт аваарай.',
      steps: 1,
      form: AutofillGroup(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (st.hasOrgs) ...[
            Seg(items: const [('user', 'Хувь хүн'), ('org', 'Байгууллага')], value: isOrg ? 'org' : 'user', bg: Z.mint, onChanged: (v) => setState(() => isOrg = v == 'org')),
            const SizedBox(height: 12),
          ],
          // name and phone share a row, so the form fits a small phone without scrolling
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: ZField(key: ValueKey('n$tries'), label: isOrg ? 'Хариуцсан хүн' : 'Таны нэр', controller: name, hint: 'Болормаа', fill: Z.mint, bad: bad['name'] == true, error: err['name'] ?? 'Нэрээ оруулна уу.', autofill: const [AutofillHints.givenName], onChanged: (_) => setState(() => bad['name'] = false))),
            const SizedBox(width: 10),
            Expanded(child: ZField(key: ValueKey('p$tries'), label: 'Утасны дугаар', controller: phone, hint: '9911 2233', fill: Z.mint, keyboard: TextInputType.number, maxLength: 9, formatters: [PhoneFormatter()], bad: bad['phone'] == true, error: '8 оронтой дугаар оруулна уу.', autofill: const [AutofillHints.telephoneNumber], onChanged: (_) => setState(() => bad['phone'] = false))),
          ]),
          ZField(key: ValueKey('e$tries'), label: 'Имэйл', controller: email, hint: 'bolor@mail.mn', fill: Z.mint, keyboard: TextInputType.emailAddress, bad: bad['email'] == true, error: err['email'] ?? 'Имэйл хаяг буруу байна. Жишээ: bolor@mail.mn', autofill: const [AutofillHints.email], onChanged: (_) => setState(() => bad['email'] = false)),
          ZField(
            key: ValueKey('w$tries'), label: 'Нууц үг', controller: pass, hint: 'Хамгийн багадаа 6 тэмдэгт', fill: Z.mint, obscure: !show, bad: bad['pass'] == true, error: err['pass'] ?? 'Нууц үг хамгийн багадаа 6 тэмдэгттэй байна.',
            autofill: const [AutofillHints.newPassword], onChanged: (_) => setState(() => bad['pass'] = false), action: TextInputAction.go, onSubmit: (_) => busy ? null : submit(),
            suffix: IconButton(tooltip: show ? 'Нууц үг нуух' : 'Нууц үг харуулах', onPressed: () => setState(() => show = !show), icon: Ico(show ? 'eyeOff' : 'eye', color: Z.muted)),
          ),
          const SizedBox(height: 6),
          SwipeButton('Үргэлжлүүлэх', busy: busy, onConfirm: submit),
          _Google(or: false),
          const SizedBox(height: 12),
          const _Consent(),
          TextLink('Бүртгэлтэй юу? ', bold: 'Нэвтрэх', onTap: () => st.go('login')),
        ]),
      ),
    );
  }
}

/// signed in with a password (the old one, or one chosen just now): the server's data, then the app
Future<void> _comeIn(User u, {String hello = 'Тавтай морил'}) async {
  st.signedInAs(u, st.loadSaved());
  st.clearReset();
  try {
    await st.cloudLoad();
  } catch (_) {
    toast('Сервертэй холбогдож чадсангүй. Утсан дээрх мэдээллээр үргэлжлүүллээ.');
  }
  if (st.noPhone) return st.go('finish'); // came from Google and never finished
  st.enterApp();
  Future.delayed(const Duration(milliseconds: 700), () => toast('$hello, ${st.user?.name ?? ''}!'));
  if (st.pendingCode != null && st.profiles.isNotEmpty) Future.delayed(const Duration(milliseconds: 1200), showIncoming);
}

/* ---------- log in ---------- */
class Login extends StatefulWidget {
  const Login({super.key});
  static String prefill = '';
  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  final email = TextEditingController(text: Login.prefill), pass = TextEditingController();
  bool show = false, busy = false;
  String badK = '', msg = '';
  int tries = 0;

  void fieldErr(String k, String m) => setState(() {
        tries++;
        badK = k;
        msg = m;
      });

  Future<void> submit() async {
    final e = email.text.trim(), pw = pass.text;
    if (!emailOk(e)) return fieldErr('email', 'Имэйл хаяг буруу байна. Жишээ: bolor@mail.mn');
    if (pw.isEmpty) return fieldErr('pass', 'Нууц үгээ оруулна уу.');
    setState(() => busy = true);
    AuthResponse res;
    try {
      res = await sb.auth.signInWithPassword(email: e, password: pw);
    } catch (ex) {
      setState(() => busy = false);
      final m = _authMsg(ex);
      if (RegExp('invalid|credentials', caseSensitive: false).hasMatch(m)) return fieldErr('pass', st.hasGoogle ? 'Имэйл эсвэл нууц үг буруу байна. Google-ээр бүртгүүлсэн бол доорх товчоор орно уу.' : 'Имэйл эсвэл нууц үг буруу байна.');
      if (RegExp('confirm', caseSensitive: false).hasMatch(m)) return fieldErr('email', 'Имэйлээ баталгаажуулаагүй байна. Ирсэн захидлын холбоос дээр дарна уу.');
      if (RegExp('rate|too many|429', caseSensitive: false).hasMatch(m)) return toast('Хэт олон оролдлого боллоо. Хэдэн минутын дараа дахин оролдоно уу.');
      if (RegExp('network|fetch|socket|failed host', caseSensitive: false).hasMatch(m)) return toast('Интернэт холболтоо шалгаад дахин оролдоно уу.');
      return toast('Нэвтэрч чадсангүй: ${ex is AuthException ? ex.message : ex}');
    }
    await _comeIn(res.user!);
    if (!mounted) return;
    setState(() => busy = false);
    pass.clear();
  }

  @override
  Widget build(BuildContext context) => _AuthFrame(
        title: 'Нэвтрэх',
        text: 'Дахин тавтай морил! Бүртгэлтэй имэйл, нууц үгээ оруулна уу.',
        form: AutofillGroup(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ZField(key: ValueKey('e$tries'), label: 'Имэйл', controller: email, hint: 'bolor@mail.mn', fill: Z.mint, keyboard: TextInputType.emailAddress, bad: badK == 'email', error: msg, autofill: const [AutofillHints.email], onChanged: (_) => setState(() => badK = '')),
            ZField(
              key: ValueKey('p$tries'), label: 'Нууц үг', controller: pass, hint: 'Нууц үгээ оруулна уу', fill: Z.mint, obscure: !show, bad: badK == 'pass', error: msg,
              autofill: const [AutofillHints.password], onChanged: (_) => setState(() => badK = ''), action: TextInputAction.go, onSubmit: (_) => busy ? null : submit(),
              suffix: IconButton(tooltip: show ? 'Нууц үг нуух' : 'Нууц үг харуулах', onPressed: () => setState(() => show = !show), icon: Ico(show ? 'eyeOff' : 'eye', color: Z.muted)),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Transform.translate(
                offset: const Offset(0, -6),
                child: Press(
                  onTap: () {
                    Forgot.prefill = email.text.trim();
                    st.go('forgot');
                  },
                  child: Padding(padding: const EdgeInsets.fromLTRB(12, 5, 4, 7), child: Text('Нууц үгээ мартсан уу?', style: Z.ui(size: 13, weight: FontWeight.w700, color: Z.pine))),
                ),
              ),
            ),
            SwipeButton('Нэвтрэх', busy: busy, onConfirm: submit),
            _Google(),
            const SizedBox(height: 8),
            TextLink('Бүртгэлгүй юу? ', bold: 'Бүртгэл үүсгэх', onTap: () => st.go('signup')),
          ]),
        ),
      );
}

/* ---------- which animals: the picker only ADDS types; a type that has a pet stays ticked ---------- */
class PetPicker extends StatefulWidget {
  const PetPicker({super.key});
  @override
  State<PetPicker> createState() => _PetPickerState();
}

class _PetPickerState extends State<PetPicker> {
  final nudge = <String, int>{};

  void save() {
    final first = !st.editPets;
    if (!st.pets.contains(st.filter)) st.filter = 'all';
    for (final p in st.profiles) {
      st.pets.add(p.k); // saving here only adds; it never deletes a pet
    }
    st.syncProfiles().forEach(st.removePetCloud);
    st.save();
    for (final p in st.profiles.where((p) => !p.cloud || p.dirty)) {
      unawaited(st.pushPet(p));
    }
    if (st.notes.isEmpty) st.seedNotes();
    st.go('home', back: !first);
    final n = st.user?.name ?? '';
    Future.delayed(const Duration(milliseconds: 700), () => toast(first ? 'Тавтай морил, $n! Тэжээвэр амьтныхаа зургийг оруулаарай.' : 'Тэжээвэр амьтдыг шинэчиллээ.'));
    if (first && st.pendingCode != null) Future.delayed(const Duration(milliseconds: 1200), showIncoming);
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.of(context).padding;
    final n = st.pets.length;
    return ColoredBox(
      color: Z.mint,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: EdgeInsets.fromLTRB(20, pad.top + 12, 20, 0),
              child: Row(children: [
                CircleBtn(icon: 'back', label: 'Буцах', onTap: st.petsBack),
                const Spacer(),
                if (!st.editPets) const _Steps(2),
              ]),
            ),
            Expanded(
              child: ListView(padding: EdgeInsets.zero, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 22, 24, 0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Сайн уу, ${st.user?.name ?? ''}!', style: Z.ui(size: 14, weight: FontWeight.w700, color: Z.orangeDeep)),
                    const SizedBox(height: 6),
                    Text('Та ямар амьтан тэжээдэг вэ?', style: Z.ui(size: 26, weight: FontWeight.w600, spacing: -.5)),
                    const SizedBox(height: 8),
                    Text('Нэгээс олныг сонгож болно. Бид таны амьтанд тохирох бүтээгдэхүүнийг түрүүлж харуулна.', style: Z.ui(size: 14, color: Z.muted, height: 1.5)),
                  ]),
                ),
                GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: .78,
                  children: [
                    for (var i = 0; i < st.petTypes.length; i++) _tile(st.petTypes[i], i),
                  ],
                ),
              ]),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + pad.bottom),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(n > 0 ? '$n амьтан сонгосон: ${st.pets.map((k) => st.petBy(k).n.toLowerCase()).join(', ')}' : 'Дор хаяж нэгийг сонгоно уу',
                    textAlign: TextAlign.center, style: Z.ui(size: 13, weight: FontWeight.w600, color: Z.muted)),
                const SizedBox(height: 12),
                SwipeButton(st.editPets ? 'Хадгалах' : 'Дэлгүүр рүү орох', enabled: n > 0, onConfirm: save),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _tile(dynamic t, int i) {
    final mine = st.profiles.where((p) => p.k == t.k).toList();
    final on = st.pets.contains(t.k) || mine.isNotEmpty;
    return Rise(
      delay: 60 * i,
      child: TweenAnimationBuilder<double>(
        key: ValueKey('${t.k}${nudge[t.k] ?? 0}'),
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: nudge[t.k] == null ? 1 : 450),
        builder: (_, v, child) => Transform.translate(offset: Offset(sin(v * pi * 4) * 5 * (1 - v), 0), child: child),
        child: Press(
          scale: .92,
          onTap: () {
            if (mine.isNotEmpty) {
              setState(() => nudge[t.k] = (nudge[t.k] ?? 0) + 1);
              toast('${mine.map((x) => x.name).join(', ')}-г хасах бол Нүүр хуудаснаас тухайн амьтны засах товч → "Энэ тэжээврийг устгах".');
              return;
            }
            setState(() => st.pets.contains(t.k) ? st.pets.remove(t.k) : st.pets.add(t.k));
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 350),
            padding: const EdgeInsets.fromLTRB(6, 16, 6, 12),
            decoration: BoxDecoration(color: on ? Z.lime : Z.card, borderRadius: BorderRadius.circular(24), boxShadow: Z.soft()),
            child: Stack(clipBehavior: Clip.none, children: [
              Column(children: [
                AnimatedScale(
                  scale: on ? 1.08 : 1,
                  duration: const Duration(milliseconds: 500),
                  curve: Z.spring,
                  child: SizedBox(width: 68, height: 60, child: PetTypePic(t.k)),
                ),
                const SizedBox(height: 10),
                Text(t.n, style: Z.ui(size: 13.5, weight: FontWeight.w700, color: on ? Z.navy : Z.pine)),
                if (mine.isNotEmpty) Text(mine.map((x) => x.name).join(', '), maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 11, weight: FontWeight.w600, color: Z.navy.withValues(alpha: .65))),
              ]),
              Positioned(
                right: 2, top: -8,
                child: AnimatedScale(
                  scale: on ? 1 : 0,
                  duration: const Duration(milliseconds: 400),
                  curve: Z.spring,
                  child: Container(width: 24, height: 24, decoration: const BoxDecoration(color: Z.orange, shape: BoxShape.circle), alignment: Alignment.center, child: Ico('check', size: 13, color: Z.navy)),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/* ---------- order confirmed ---------- */
class Done extends StatefulWidget {
  const Done({super.key});
  @override
  State<Done> createState() => _DoneState();
}

class _DoneState extends State<Done> with TickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(milliseconds: 4200))..forward();
  late final tick = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  final rnd = Random();
  late final bits = List.generate(46, (i) => (rnd.nextDouble(), 2.2 + rnd.nextDouble() * 2, rnd.nextDouble() * .8, rnd.nextDouble() * 6.28, const [Z.orange, Z.leaf, Color(0xFFFFFFFF), Color(0xFF070F36), Color(0xFFBEF0FF)][i % 5]));
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 350), () => mounted ? tick.forward() : null);
  }

  @override
  void dispose() {
    c.dispose();
    tick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.of(context).padding;
    return ColoredBox(
      color: Z.pine,
      child: Stack(children: [
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: c,
              builder: (_, _) => CustomPaint(painter: _Confetti(bits, c.value * 4.2)),
            ),
          ),
        ),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: EdgeInsets.fromLTRB(28, pad.top + 40, 28, pad.bottom + 34),
              child: Column(children: [
                const Spacer(),
                AnimatedBuilder(
                  animation: tick,
                  builder: (_, _) => CustomPaint(size: const Size(120, 120), painter: _Tick(tick.value)),
                ),
                const SizedBox(height: 24),
                Rise(delay: 300, child: Text('Захиалга баталгаажлаа!', textAlign: TextAlign.center, style: Z.ui(size: 26, weight: FontWeight.w700, color: Colors.white))),
                const SizedBox(height: 12),
                Rise(delay: 450, child: Text(st.doneText, textAlign: TextAlign.center, style: Z.ui(size: 14.5, color: const Color(0xCCFFFFFF), height: 1.55))),
                const SizedBox(height: 18),
                Rise(
                  delay: 600,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(color: Z.card.withValues(alpha: .12), borderRadius: BorderRadius.circular(99)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Ico('star', size: 20),
                      const SizedBox(width: 8),
                      Flexible(child: Text(st.doneAward, style: Z.ui(size: 13.5, weight: FontWeight.w700, color: Colors.white))),
                    ]),
                  ),
                ),
                const Spacer(),
                SwipeButton('Нүүр хуудас руу', onConfirm: () => st.go('home', back: true)),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

class _Confetti extends CustomPainter {
  _Confetti(this.bits, this.t);
  final List<(double, double, double, double, Color)> bits;
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    for (final b in bits) {
      final p = ((t - b.$3) / b.$2);
      if (p <= 0 || p >= 1) continue;
      final x = b.$1 * size.width + sin(p * 6 + b.$4) * 18, y = -20 + p * (size.height + 40);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(b.$4 + p * 8);
      canvas.drawRect(const Rect.fromLTWH(-4, -6, 8, 12), Paint()..color = b.$5.withValues(alpha: 1 - p * .3));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Confetti o) => o.t != t;
}

class _Tick extends CustomPainter {
  _Tick(this.v);
  final double v;
  @override
  void paint(Canvas canvas, Size s) {
    final k = s.width / 120;
    canvas.drawCircle(Offset(60 * k, 60 * k), 58 * k * Z.spring.transform(min(1, v * 1.6)).clamp(0, 1.2), Paint()..color = Z.orange);
    final path = Path()
      ..moveTo(35 * k, 62 * k)
      ..lineTo(53 * k, 79 * k)
      ..lineTo(86 * k, 43 * k);
    final m = path.computeMetrics().first;
    final d = ((v - .3) / .7).clamp(0.0, 1.0);
    canvas.drawPath(m.extractPath(0, m.length * d), Paint()
      ..color = Z.pine
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10 * k
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_Tick o) => o.v != v;
}

/* ---------- forgotten password ---------- */
/// Two steps: the e-mail address, then the code that arrives there together with a new password.
/// A code rather than a link: a link would open in the browser, not in the app on the home screen.
class Forgot extends StatefulWidget {
  const Forgot({super.key});
  static String prefill = '';
  @override
  State<Forgot> createState() => _ForgotState();
}

class _ForgotState extends State<Forgot> {
  late final email = TextEditingController(text: st.resetSent?.email ?? (Forgot.prefill.isEmpty ? Login.prefill : Forgot.prefill));
  final code = TextEditingController(), pass = TextEditingController();
  late bool sent = st.resetSent != null;
  bool show = false, busy = false;
  User? who; // the code was right, only the password is left
  bool done = false;
  String badK = '', msg = '';
  int tries = 0;
  Timer? tick;

  @override
  void initState() {
    super.initState();
    tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (sent && mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    tick?.cancel();
    if (who != null && !done) unawaited(sb.auth.signOut().catchError((_) {})); // left without choosing a password
    email.dispose();
    code.dispose();
    pass.dispose();
    super.dispose();
  }

  /// seconds until another code may be asked for
  int get wait => max(0, 60 - (DateTime.now().millisecondsSinceEpoch - (st.resetSent?.at ?? 0)) ~/ 1000);

  void fieldErr(String k, String m) => setState(() {
        tries++;
        badK = k;
        msg = m;
      });

  bool _common(String m) {
    if (RegExp('rate|too many|429|security purposes', caseSensitive: false).hasMatch(m)) {
      toast('Хэт олон оролдлого боллоо. Хэдэн минутын дараа дахин оролдоно уу.');
    } else if (RegExp('network|fetch|socket|failed host|timeout', caseSensitive: false).hasMatch(m)) {
      toast('Интернэт холболтоо шалгаад дахин оролдоно уу.');
    } else {
      return false;
    }
    return true;
  }

  Future<void> send() async {
    final e = email.text.trim();
    if (!emailOk(e)) return fieldErr('email', 'Имэйл хаяг буруу байна. Жишээ: bolor@mail.mn');
    final old = st.resetSent;
    if (!sent && old != null && old.email == e && wait > 0) return setState(() => sent = true); // the code just sent is still good
    setState(() => busy = true);
    try {
      await st.sendReset(e);
    } catch (ex) {
      debugPrint('reset $ex');
      if (!mounted) return;
      setState(() => busy = false);
      if (!_common(_authMsg(ex))) toast('Код илгээж чадсангүй. Дахин оролдоод болохгүй бол zoomiesapp55@gmail.com руу бичээрэй.');
      return;
    }
    if (!mounted) return;
    if (sent) toast('Шинэ код илгээлээ. Өмнөх код хүчингүй боллоо.');
    setState(() {
      busy = false;
      sent = true;
      badK = '';
      code.clear();
    });
  }

  Future<void> submit() async {
    final c = code.text.trim(), pw = pass.text;
    if (who == null && c.length < 6) return fieldErr('code', 'Имэйлээр ирсэн кодыг бүтнээр нь оруулна уу.');
    if (pw.length < 6) return fieldErr('pass', 'Нууц үг хамгийн багадаа 6 тэмдэгттэй байна.');
    setState(() => busy = true);
    try {
      who ??= (await sb.auth.verifyOTP(email: email.text.trim(), token: c, type: OtpType.recovery).timeout(const Duration(seconds: 20))).user;
      st.clearReset(); // a code works once
    } catch (ex) {
      debugPrint('code $ex');
      if (!mounted) return;
      setState(() => busy = false);
      final m = _authMsg(ex);
      if (RegExp('expired|invalid|otp|token', caseSensitive: false).hasMatch(m)) return fieldErr('code', 'Код буруу эсвэл хугацаа нь дууссан байна.');
      if (!_common(m)) toast('Кодыг шалгаж чадсангүй. Дахин оролдоно уу.');
      return;
    }
    try {
      await sb.auth.updateUser(UserAttributes(password: pw)).timeout(const Duration(seconds: 20));
    } catch (ex) {
      debugPrint('password $ex');
      final m = _authMsg(ex);
      // the "new" password is the old one: it was not forgotten after all, so it simply stays
      if (!RegExp('same_password', caseSensitive: false).hasMatch(m)) {
        if (!mounted) return;
        setState(() => busy = false);
        if (RegExp('weak|password', caseSensitive: false).hasMatch(m)) return fieldErr('pass', 'Нууц үг хэт энгийн байна. Илүү урт, үсэг тоо холилдсон нууц үг оруулна уу.');
        if (!_common(m)) toast('Нууц үгийг сольж чадсангүй. Дахин оролдоно уу.');
        return;
      }
    }
    done = true;
    await st.dropOthers();
    await _comeIn(who!, hello: 'Нууц үг солигдлоо. Тавтай морил');
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => _AuthFrame(
        title: sent ? 'Шинэ нууц үг' : 'Нууц үг сэргээх',
        text: who != null ? 'Код зөв байна. Одоо шинэ нууц үгээ оруулна уу.' : sent ? '${email.text.trim()} хаягаар бүртгэлтэй бол удахгүй код очно. Spam хавтсаа ч шалгаарай.' : 'Бүртгэлтэй имэйлээ оруулна уу. Бид тийш нь код илгээнэ.',
        steps: sent ? 2 : 1,
        onBack: () => sent && who == null ? setState(() => sent = false) : st.go('login', back: true),
        form: sent
            ? AutofillGroup(
                key: const ValueKey('code'),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (who == null)
                    ZField(key: ValueKey('c$tries'), label: 'Имэйлээр ирсэн код', controller: code, hint: '123456', fill: Z.mint, keyboard: TextInputType.number, maxLength: 10, formatters: [FilteringTextInputFormatter.digitsOnly], bad: badK == 'code', error: msg, autofill: const [AutofillHints.oneTimeCode], action: TextInputAction.next, onChanged: (_) => setState(() => badK = '')),
                  ZField(
                    key: ValueKey('w$tries'), label: 'Шинэ нууц үг', controller: pass, hint: 'Хамгийн багадаа 6 тэмдэгт', fill: Z.mint, obscure: !show, bad: badK == 'pass', error: msg,
                    autofill: const [AutofillHints.newPassword], onChanged: (_) => setState(() => badK = ''), action: TextInputAction.go, onSubmit: (_) => busy ? null : submit(),
                    suffix: IconButton(tooltip: show ? 'Нууц үг нуух' : 'Нууц үг харуулах', onPressed: () => setState(() => show = !show), icon: Ico(show ? 'eyeOff' : 'eye', color: Z.muted)),
                  ),
                  const SizedBox(height: 6),
                  SwipeButton('Нууц үг солих', busy: busy, onConfirm: submit),
                  const SizedBox(height: 8),
                  if (who == null) wait > 0 ? TextLink('Код дахин авах: $wait сек', color: Z.muted, onTap: () {}) : TextLink('Код ирээгүй юу? ', bold: 'Дахин илгээх', onTap: () => busy ? null : send()),
                ]),
              )
            : Column(key: const ValueKey('mail'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                ZField(key: ValueKey('e$tries'), label: 'Имэйл', controller: email, hint: 'bolor@mail.mn', fill: Z.mint, keyboard: TextInputType.emailAddress, bad: badK == 'email', error: msg, autofill: const [AutofillHints.email], action: TextInputAction.go, onSubmit: (_) => busy ? null : send(), onChanged: (_) => setState(() => badK = '')),
                const SizedBox(height: 6),
                SwipeButton('Код авах', busy: busy, onConfirm: send),
                const SizedBox(height: 8),
                TextLink('Нууц үгээ санасан уу? ', bold: 'Нэвтрэх', onTap: () => st.go('login', back: true)),
              ]),
      );
}
