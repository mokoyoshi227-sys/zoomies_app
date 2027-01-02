import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'call.dart';
import 'config.dart';
import 'platform/platform.dart';
import 'screens/feed_post.dart' show openPost, postLink;
import 'screens/shell.dart';
import 'screens/org.dart';
import 'screens/call_allow.dart';
import 'screens/call_screen.dart';
import 'screens/habit.dart';
import 'screens/sheets.dart';
import 'screens/start.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets/common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy(); // the part after '#' carries friend codes (#p=) and collar codes (#t=), never a route
  final hash = isWeb ? initialHash() : await startLink(); // on Android: a tapped notification's link
  final p = RegExp(r'^#p=([A-Za-z0-9-]{10,11})$').firstMatch(hash), t = RegExp(r'^#t=([A-Za-z0-9]{10})$').firstMatch(hash);
  if (p != null) st.pendingCode = p[1]!.replaceAll('-', '').toUpperCase();
  if (t != null) st.pendingTag = t[1]!.toUpperCase();
  st.pendingChat = chatLink(hash); // a call's link needs nothing here: a call that is ringing is found once the chats are loaded
  st.pendingPost = postLink(hash);
  st.pendingPet = petLink(hash);
  if (hash.isNotEmpty) clearHash();
  await pushLoad();
  final back = await takeAuthReturn(); // coming back from Google
  // a phone that used the old web app: its login and saved data move over before anything reads them
  migrateOldStorage('sb-${Uri.parse(sbUrl).host.split('.').first}-auth-token');
  await Supabase.initialize(url: sbUrl, publishableKey: sbKey, authOptions: const FlutterAuthClientOptions(detectSessionInUri: false));
  await st.init();
  // dark mode: the saved choice (light until it is switched on)
  Z.dark = st.prefs.getBool('zoomies.dark') ?? false;
  st.onToast = toast;
  onNotificationTap((url) {
    final c = chatLink(url);
    if (c != null && st.cloudOn) showChat(c);
    final post = postLink(url);
    if (post != null && st.cloudOn) openPost(post);
    final pet = petLink(url);
    if (pet != null && st.cloudOn) showPet(pet);
    if (url.contains('#call=')) calls.look();
    final take = answerLink(url);
    if (take != null) calls.take(take);
  });
  calls.show = showCall;
  final take = answerLink(hash);
  if (take != null) calls.take(take);
  st.addListener(() => st.hasPlus && st.cloudOn ? calls.listen() : calls.deaf());
  runApp(const ZoomiesApp());
  unawaited(boot(back).whenComplete(() {
    onAuthReturn(googleBack);
    firstAsk();
  }));
}

/// the first time the app is opened it asks by itself to show notifications, once; whoever allows it gets them all, without
/// turning anything on. Then, also once, what calls need to fill the screen
Future<void> firstAsk() async {
  await Future.delayed(const Duration(milliseconds: 900));
  if (calls.finding || calls.busy) return; // next time
  await pushAsk();
  await st.autoPush();
  await Future.delayed(const Duration(milliseconds: 1500));
  offerCallAllow();
}

/// the chat a notification's link opens (`./#chat=` and the friendship id)
String? chatLink(String url) => RegExp(r'#chat=([0-9a-fA-F-]{36})$').firstMatch(url)?[1]?.toLowerCase();

/// the call that «Авах» on its notification answers (`./#answer=` and its id)
String? answerLink(String url) => RegExp(r'#answer=([0-9a-fA-F-]{36})$').firstMatch(url)?[1]?.toLowerCase();

/// the same start as the web app: catalog + session together, the splash for at least 1.6 s
Future<void> boot([({String code, String error}) back = (code: '', error: '')]) async {
  final t0 = DateTime.now();
  final saved = st.loadSaved();
  final google = st.takeGoogleTry(); // left for Google's page a moment ago
  if (!isWeb && !google) back = (code: '', error: ''); // Android can start the app again with an old link
  final su = saved?['user'];
  final wasIn = su is Map && (su['name'] ?? '').toString().isNotEmpty && saved!['signedIn'] != false;
  if (back.code.isNotEmpty) await st.finishGoogle(back.code);
  final hurry = calls.finding; // somebody is waiting on the line
  // not signed in: the first screen comes next, so its photo is made ready behind the splash (up to 3 s)
  final pic = sb.auth.currentSession == null ? readyWelcomePhoto().timeout(const Duration(seconds: 3), onTimeout: () {}) : null;
  try {
    await Future.wait([st.loadCatalog(), st.probeGoogle()])
        .timeout(Duration(seconds: hurry ? 1 : 6));
  } catch (_) {}
  await pic;
  final left = 1650 - DateTime.now().difference(t0).inMilliseconds;
  if (left > 0 && !hurry) await Future.delayed(Duration(milliseconds: left));
  st.startCatalogLive();
  final session = sb.auth.currentSession;
  if (session != null) {
    // signed in: the phone's copy at once, then the server's in the background
    st.signedInAs(session.user, saved);
    // from Google, with no phone number yet: the server knows whether this person has been here before
    final ask = st.viaGoogle && st.user!.phone.isEmpty;
    if (!ask) st.enterApp();
    try {
      await st.cloudLoad();
    } catch (_) {}
    if (ask) st.noPhone ? st.go('finish') : st.enterApp();
    if (google && back.code.isNotEmpty && !st.noPhone) {
      Future.delayed(const Duration(milliseconds: 700), () => toast(googleHello()));
    }
    if (st.profiles.isNotEmpty && st.screen == 'pets' && !st.editPets) st.enterApp(); // a new phone: pets arrive from the server
    if (st.pendingCode != null && st.profiles.isNotEmpty) Future.delayed(const Duration(milliseconds: 800), showIncoming);
    if (st.pendingChat != null) showChat(st.pendingChat!);
    if (st.pendingPost != null) openPost(st.pendingPost!);
    if (st.pendingPet != null) showPet(st.pendingPet!);
  } else if (wasIn && (su['id'] ?? '').toString().isEmpty) {
    // an account from before the server: choose a password once, everything on the phone is kept
    st.go('signup');
    Future.delayed(const Duration(milliseconds: 600), () => toast('Zoomies шинэчлэгдлээ! Мэдээллээ хадгалахын тулд нууц үг сонгоод "Үргэлжлүүлэх" дарна уу.'));
  } else {
    if (google || back.code.isNotEmpty) {
      st.go('login');
      if (back.code.isNotEmpty || !const ['', 'access_denied'].contains(back.error)) Future.delayed(const Duration(milliseconds: 600), () => toast('Google-ээр нэвтэрч чадсангүй. Дахин оролдоно уу.'));
    } else if (st.resetSent != null) {
      st.go('forgot'); // back from reading the e-mail with the code
    } else if (wasIn) {
      Login.prefill = (su['email'] ?? '').toString();
      st.go('login');
    } else {
      st.go('welcome');
    }
    if (st.pendingCode != null) Future.delayed(const Duration(milliseconds: 1600), showIncoming);
  }
  if (st.pendingTag != null) Future.delayed(const Duration(milliseconds: 900), () => showTagPage(st.pendingTag!));
}

/// back from Google's page while the app was open behind the browser (Android)
Future<void> googleBack(({String code, String error}) back) async {
  if (!st.takeGoogleTry() || sb.auth.currentSession != null) return;
  if (back.code.isNotEmpty) await st.finishGoogle(back.code);
  final u = sb.auth.currentSession?.user;
  if (u != null) return comeIn(u, hello: googleHello);
  if (back.code.isNotEmpty || back.error != 'access_denied') toast('Google-ээр нэвтэрч чадсангүй. Дахин оролдоно уу.');
}

class ZoomiesApp extends StatelessWidget {
  const ZoomiesApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Zoomies',
        debugShowCheckedModeBanner: false,
        navigatorKey: navKey,
        theme: Z.theme(),
        builder: (context, child) => CallCover(child: DarkFade(child: child ?? const SizedBox())),
        home: const Root(),
      );
}

class Root extends StatefulWidget {
  const Root({super.key});
  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> {
  late final AppLifecycleListener life;
  int exitArmed = 0;
  @override
  void initState() {
    super.initState();
    life = AppLifecycleListener(onResume: () {
      st.onResume();
      calls.inFront();
      calls.look();
      pushLoad().then((changed) {
        if (!changed) return;
        st.changed();
        st.autoPush(); // allowed in the phone's settings a moment ago
      });
    }, onHide: () => st.chatHere(false));
  }

  @override
  void dispose() {
    life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (st.stepBack()) return;
        final now = DateTime.now().millisecondsSinceEpoch;
        if (now - exitArmed < 2500) {
          SystemNavigator.pop();
          return;
        }
        exitArmed = now;
        toast('Гарахын тулд дахин "Буцах" дарна уу');
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: (Z.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(statusBarColor: Colors.transparent),
        child: Scaffold(
          backgroundColor: Z.mint,
          resizeToAvoidBottomInset: false,
          body: ListenableBuilder(
            listenable: st,
            builder: (context, _) {
              final s = st.screen;
              final Widget child = switch (s) {
                'splash' => Splash(key: ValueKey('splash')),
                'welcome' => Welcome(key: ValueKey('welcome')),
                'signup' => SignUp(key: ValueKey('signup')),
                'login' => Login(key: ValueKey('login')),
                'forgot' => Forgot(key: ValueKey('forgot')),
                'finish' => Finish(key: ValueKey('finish')),
                'org' => OrgScreen(key: ValueKey('org')),
                'pets' => PetPicker(key: ValueKey('pets')),
                'done' => Done(key: ValueKey('done')),
                _ => Shell(key: ValueKey('app')),
              };
              return ScreenSwitch(back: st.screenBack, child: child);
            },
          ),
        ),
      ),
    );
  }
}

/// slides the next screen in from the right (or from the left when going back), like the web app's screens
class ScreenSwitch extends StatelessWidget {
  const ScreenSwitch({super.key, required this.child, required this.back});
  final Widget child;
  final bool back;
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 560),
        reverseDuration: const Duration(milliseconds: 420),
        switchInCurve: Z.ease,
        switchOutCurve: Curves.easeIn,
        layoutBuilder: (cur, prev) => Stack(fit: StackFit.expand, children: [...prev, ?cur]),
        transitionBuilder: (c, a) {
          final incoming = c.key == child.key;
          final dx = incoming ? (back ? -.12 : .25) : (back ? .25 : -.12);
          return FadeTransition(
            opacity: a,
            child: AnimatedBuilder(
              animation: a,
              builder: (_, ch) => FractionalTranslation(translation: Offset(dx * (1 - a.value), 0), child: ch),
              child: c,
            ),
          );
        },
        child: child,
      );
}

