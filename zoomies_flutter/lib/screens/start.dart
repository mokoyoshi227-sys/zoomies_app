import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../art.dart';
import '../icons.dart';
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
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
            child: const Wordmark(size: 64, color: Z.pine),
          ),
        ),
      );
}

/* ---------- welcome ---------- */
class Welcome extends StatelessWidget {
  const Welcome({super.key});
  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.of(context).padding;
    return ColoredBox(
      color: Z.welcome,
      child: Stack(fit: StackFit.expand, children: [
        Rise(ms: 1600, dy: 30, child: Image.asset('assets/img/welcome-dog.jpg', fit: BoxFit.cover, alignment: Alignment.bottomCenter)),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: [.66, .8, 1], colors: [Color(0x00301400), Color(0x4D301400), Color(0x9E301400)]),
          ),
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
                      decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x47602F00), blurRadius: 16, offset: Offset(0, 2))], shape: BoxShape.rectangle),
                      child: const Wordmark(size: 72, color: Colors.white),
                    ),
                    Text('Тэжээвэр амьтдад зориулсан апп', style: Z.ui(size: 12, weight: FontWeight.w400, color: Colors.white, spacing: .1).copyWith(shadows: const [Shadow(color: Color(0x595A2800), blurRadius: 3, offset: Offset(0, 1))])),
                  ]),
                ),
                const Spacer(),
                Rise(
                  delay: 1200,
                  ms: 800,
                  child: Column(children: [
                    TextLink('Бүртгэлтэй юу? ', bold: 'Нэвтрэх', color: Colors.white, onTap: () => st.go('login')),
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

/* ---------- peeking pets ---------- */
class Peek extends StatefulWidget {
  const Peek({super.key, required this.cat, this.delay = 150, this.width = 170, this.sad = false});
  final bool cat, sad;
  final int delay;
  final double width;
  @override
  State<Peek> createState() => _PeekState();
}

class _PeekState extends State<Peek> with TickerProviderStateMixin {
  late final up = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000));
  late final paws = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  late final tilt = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();
  @override
  void initState() {
    super.initState();
    Future.delayed(Duration(milliseconds: widget.delay), () => mounted ? up.forward() : null);
    Future.delayed(Duration(milliseconds: widget.delay + 400), () => mounted ? paws.forward() : null);
  }

  @override
  void dispose() {
    up.dispose();
    paws.dispose();
    tilt.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.width, h = w * 230 / 300;
    return SizedBox(
      width: w, height: h,
      child: Stack(clipBehavior: Clip.none, children: [
        // the head rises from behind the ledge and tilts now and then
        Positioned(
          left: 0, right: 0, top: 0, height: w * 200 / 300,
          child: ClipRect(
            child: AnimatedBuilder(
              animation: Listenable.merge([up, tilt]),
              builder: (_, child) {
                final v = Z.spring.transform(up.value);
                final t = sin(tilt.value * 2 * pi) * (tilt.value > .5 ? 0.0 : 0.05);
                return Transform.translate(offset: Offset(0, (1 - v) * w * .7), child: Transform.rotate(angle: t, alignment: Alignment.bottomCenter, child: child));
              },
              child: SvgArt(widget.cat ? catHeadSvg() : dogHeadSvg(sad: widget.sad), width: w),
            ),
          ),
        ),
        Positioned(
          left: 0, right: 0, top: w * 170 / 300,
          child: AnimatedBuilder(
            animation: paws,
            builder: (_, child) => Opacity(opacity: paws.value.clamp(0, 1), child: Transform.translate(offset: Offset(0, (1 - Z.spring.transform(paws.value)) * -14), child: child)),
            child: SvgArt(widget.cat ? catPawsSvg() : dogPawsSvg(), width: w),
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

/// header + peeking pets + white form card: shared by sign up and log in
class _AuthFrame extends StatelessWidget {
  const _AuthFrame({required this.title, required this.text, required this.form, this.steps});
  final String title, text;
  final Widget form;
  final int? steps;
  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.of(context).padding;
    return ColoredBox(
      color: Z.mint,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: MediaQuery.of(context).size.height),
              child: IntrinsicHeight(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(20, pad.top + 12, 20, 0),
                    child: Row(children: [
                      CircleBtn(icon: 'back', label: 'Буцах', onTap: () => st.go('welcome', back: true)),
                      const Spacer(),
                      if (steps != null) _Steps(steps!),
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 22, 24, 0),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title, style: Z.ui(size: 28, weight: FontWeight.w600, color: Z.ink, spacing: -.5)),
                      const SizedBox(height: 8),
                      Text(text, style: Z.ui(size: 14, color: Z.muted, height: 1.5)),
                    ]),
                  ),
                  const SizedBox(height: 4),
                  Center(
                    child: SizedBox(
                      height: 130,
                      child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Transform.translate(offset: const Offset(9, 17), child: const Peek(cat: false, width: 170)),
                        Transform.translate(offset: const Offset(-9, 17), child: const Peek(cat: true, width: 170, delay: 450)),
                      ]),
                    ),
                  ),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(color: Colors.white, borderRadius: const BorderRadius.vertical(top: Radius.circular(30)), boxShadow: [BoxShadow(color: Z.pine.withValues(alpha: .06), blurRadius: 30, offset: const Offset(0, -10))]),
                      padding: EdgeInsets.fromLTRB(22, 38, 22, 28 + pad.bottom),
                      child: form,
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _authMsg(Object e) => e is AuthException ? '${e.code ?? ''} ${e.message}' : e.toString();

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
      res = await sb.auth.signUp(email: e, password: pass.text, data: {'name': n, 'phone': ph});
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
    } else {
      st.editPets = false;
      st.openPets();
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AuthFrame(
      title: 'Бүртгэл үүсгэх',
      text: 'Бүртгүүлээд эхний захиалгадаа 10% хөнгөлөлт аваарай.',
      steps: 1,
      form: AutofillGroup(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ZField(key: ValueKey('n$tries'), label: 'Таны нэр', controller: name, hint: 'Жишээ: Болормаа', fill: Z.mint, bad: bad['name'] == true, error: err['name'] ?? 'Нэрээ оруулна уу.', autofill: const [AutofillHints.givenName], onChanged: (_) => setState(() => bad['name'] = false)),
          ZField(key: ValueKey('e$tries'), label: 'Имэйл', controller: email, hint: 'bolor@mail.mn', fill: Z.mint, keyboard: TextInputType.emailAddress, bad: bad['email'] == true, error: err['email'] ?? 'Имэйл хаяг буруу байна. Жишээ: bolor@mail.mn', autofill: const [AutofillHints.email], onChanged: (_) => setState(() => bad['email'] = false)),
          ZField(key: ValueKey('p$tries'), label: 'Утасны дугаар', controller: phone, hint: '9911 2233', fill: Z.mint, keyboard: TextInputType.number, maxLength: 9, formatters: [PhoneFormatter()], bad: bad['phone'] == true, error: '8 оронтой дугаар оруулна уу.', autofill: const [AutofillHints.telephoneNumber], onChanged: (_) => setState(() => bad['phone'] = false)),
          ZField(
            key: ValueKey('w$tries'), label: 'Нууц үг', controller: pass, hint: 'Хамгийн багадаа 6 тэмдэгт', fill: Z.mint, obscure: !show, bad: bad['pass'] == true, error: err['pass'] ?? 'Нууц үг хамгийн багадаа 6 тэмдэгттэй байна.',
            autofill: const [AutofillHints.newPassword], onChanged: (_) => setState(() => bad['pass'] = false), action: TextInputAction.go, onSubmit: (_) => busy ? null : submit(),
            suffix: IconButton(tooltip: show ? 'Нууц үг нуух' : 'Нууц үг харуулах', onPressed: () => setState(() => show = !show), icon: Ico(show ? 'eyeOff' : 'eye', color: Z.muted)),
          ),
          const SizedBox(height: 6),
          SwipeButton('Үргэлжлүүлэх', busy: busy, onConfirm: submit),
          const SizedBox(height: 12),
          Center(
            child: GestureDetector(
              onTap: openPrivacy,
              child: Text.rich(
                TextSpan(children: [
                  const TextSpan(text: 'Бүртгүүлснээр та манай '),
                  TextSpan(text: 'нууцлалын бодлого', style: TextStyle(color: Z.pine, fontWeight: FontWeight.w700, decoration: TextDecoration.underline)),
                  const TextSpan(text: '-ыг зөвшөөрч байна.'),
                ]),
                textAlign: TextAlign.center,
                style: Z.ui(size: 12, color: Z.muted),
              ),
            ),
          ),
          TextLink('Бүртгэлтэй юу? ', bold: 'Нэвтрэх', onTap: () => st.go('login')),
        ]),
      ),
    );
  }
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
      if (RegExp('invalid|credentials', caseSensitive: false).hasMatch(m)) return fieldErr('pass', 'Имэйл эсвэл нууц үг буруу байна.');
      if (RegExp('confirm', caseSensitive: false).hasMatch(m)) return fieldErr('email', 'Имэйлээ баталгаажуулаагүй байна. Ирсэн захидлын холбоос дээр дарна уу.');
      if (RegExp('rate|too many|429', caseSensitive: false).hasMatch(m)) return toast('Хэт олон оролдлого боллоо. Хэдэн минутын дараа дахин оролдоно уу.');
      if (RegExp('network|fetch|socket|failed host', caseSensitive: false).hasMatch(m)) return toast('Интернэт холболтоо шалгаад дахин оролдоно уу.');
      return toast('Нэвтэрч чадсангүй: ${ex is AuthException ? ex.message : ex}');
    }
    st.signedInAs(res.user!, st.loadSaved());
    try {
      await st.cloudLoad();
    } catch (_) {
      toast('Сервертэй холбогдож чадсангүй. Утсан дээрх мэдээллээр үргэлжлүүллээ.');
    }
    if (!mounted) return;
    setState(() => busy = false);
    pass.clear();
    st.enterApp();
    Future.delayed(const Duration(milliseconds: 700), () => toast('Тавтай морил, ${st.user?.name ?? ''}!'));
    if (st.pendingCode != null && st.profiles.isNotEmpty) Future.delayed(const Duration(milliseconds: 1200), showIncoming);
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
            const SizedBox(height: 6),
            SwipeButton('Нэвтрэх', busy: busy, onConfirm: submit),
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
                    Text('Сайн уу, ${st.user?.name ?? ''}!', style: Z.ui(size: 14, weight: FontWeight.w700, color: Z.orange)),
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
            decoration: BoxDecoration(color: on ? Z.pine : Colors.white, borderRadius: BorderRadius.circular(24), boxShadow: Z.soft()),
            child: Stack(clipBehavior: Clip.none, children: [
              Column(children: [
                AnimatedScale(
                  scale: on ? 1.08 : 1,
                  duration: const Duration(milliseconds: 500),
                  curve: Z.spring,
                  child: SizedBox(width: 68, height: 60, child: PetTypePic(t.k)),
                ),
                const SizedBox(height: 10),
                Text(t.n, style: Z.ui(size: 13.5, weight: FontWeight.w700, color: on ? Colors.white : Z.pine)),
                if (mine.isNotEmpty) Text(mine.map((x) => x.name).join(', '), maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 11, weight: FontWeight.w600, color: Z.leaf)),
              ]),
              Positioned(
                right: 2, top: -8,
                child: AnimatedScale(
                  scale: on ? 1 : 0,
                  duration: const Duration(milliseconds: 400),
                  curve: Z.spring,
                  child: Container(width: 24, height: 24, decoration: const BoxDecoration(color: Z.orange, shape: BoxShape.circle), alignment: Alignment.center, child: const Ico('check', size: 13, color: Colors.white)),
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
  late final bits = List.generate(46, (i) => (rnd.nextDouble(), 2.2 + rnd.nextDouble() * 2, rnd.nextDouble() * .8, rnd.nextDouble() * 6.28, const [Z.orange, Z.leaf, Color(0xFFFFF4E6), Color(0xFFE7B53B), Color(0xFF6EC6E8)][i % 5]));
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
                Rise(delay: 450, child: Text(st.doneText, textAlign: TextAlign.center, style: Z.ui(size: 14.5, color: const Color(0xFFCFEAC9), height: 1.55))),
                const SizedBox(height: 18),
                Rise(
                  delay: 600,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(99)),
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
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10 * k
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_Tick o) => o.v != v;
}
