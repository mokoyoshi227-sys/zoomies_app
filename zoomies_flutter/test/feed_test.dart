import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;
import 'package:zoomies/feed.dart';
import 'package:zoomies/models.dart';
import 'package:zoomies/screens/feed.dart';
import 'package:zoomies/screens/feed_new.dart';
import 'package:zoomies/screens/feed_pet.dart';
import 'package:zoomies/screens/feed_post.dart';
import 'package:zoomies/screens/share.dart' show openFriendCloud;
import 'package:zoomies/screens/shell.dart';
import 'package:zoomies/store.dart';
import 'package:zoomies/widgets/common.dart';
import 'package:zoomies/widgets/bell_toggle.dart';

/// a server in the phone's memory: answers what supabase/feed.sql would
class Fake {
  final asked = <(String, Map)>[];
  List<Map<String, dynamic>> posts = [], comments = [];
  final Map<String, Object?> say = {}; // answers that differ from the usual
  int status = 200;
  Map<String, Completer<void>> wait = {}; // these answers come late
  final follows = <String>{};
  String own = ''; // the @name of my pet
  bool noNames = false; // the earlier feed.sql

  Future<http.Response> call(http.Request r) async {
    http.Response js(Object? o, [int code = 200]) => http.Response.bytes(utf8.encode(jsonEncode(o)), code, headers: {'content-type': 'application/json; charset=utf-8'}, request: r);
    final p = r.url.path;
    if (!p.contains('/rpc/')) {
      asked.add(('${r.method} $p', const {}));
      return js(p.contains('/storage/') ? {'Key': 'feed/x', 'Id': 'x'} : []);
    }
    final f = p.split('/').last, a = r.body.isEmpty ? {} : jsonDecode(r.body) as Map;
    asked.add((f, a));
    if (status != 200) return js({'code': status == 404 ? 'PGRST202' : '500', 'message': 'no'}, status);
    if (say.containsKey(f)) return js(say[f]);
    final m = a['p_mode'];
    final late = wait[f]?.future;
    final said = js(switch (f) {
      'feed' => [
          for (final x in posts)
            if (m == 'all' || (m == 'one' && x['id'] == a['p_post']) || (m == 'pet' && x['pet'] == a['p_pet']) || (m == 'saved' && x['saved'] == true) || (m == 'follow' && x['followed'] == true))
              if (a['p_before'] == null || (x['created_at'] as String).compareTo(a['p_before'] as String) < 0)
                if (a['p_q'] == null || '${x['body']}${x['pet_name']}'.toLowerCase().contains((a['p_q'] as String).toLowerCase())) {...x, 'followed': x['followed'] == true || follows.contains(x['pet'])}
        ].take(15).toList(),
      'feed_comments_of' => comments,
      'feed_like' => (posts.firstWhere((x) => x['id'] == a['p_post'])['likes'] as int) + (a['p_on'] == true ? 1 : 0),
      'feed_comment' || 'feed_post' || 'feed_report' => 'sent',
      'feed_find' => [for (final x in posts.take(1)) {'id': x['pet'], 'name': x['pet_name'], 'kind': 'dog', 'breed': '', 'followers': 7, 'followed': false, 'mine': false}],
      'feed_pet' => [{'id': a['p_pet'], 'name': 'Тарзан', 'kind': 'dog', 'breed': 'Самоед', 'sex': 'Эр', 'birth': '2022-04-01', 'bio': 'Цаснаас бусдад хайргүй.', 'posts': 2, 'followers': 1240 + (follows.contains(a['p_pet']) ? 1 : 0), 'following': 3, 'followed': follows.contains(a['p_pet']), 'mine': a['p_pet'] == 'd1', if (!noNames) 'handle': a['p_pet'] == 'd1' ? own : 'tarzan'}],
      'my_feed_trash' => [],
      'feed_follow' => () {
          a['p_on'] == true ? follows.add(a['p_pet'] as String) : follows.remove(a['p_pet']);
          return true;
        }(),
      'feed_name' => a['p_name'] == 'taken' ? 'taken' : () {
          own = a['p_name'] as String;
          return 'ok';
        }(),
      _ => true,
    });
    if (late != null) await late; // what was true when it was asked
    return said;
  }

  Map last(String f) => asked.lastWhere((x) => x.$1 == f).$2;
  int times(String f) => asked.where((x) => x.$1 == f).length;
}

late Fake srv;
Map<String, dynamic> post(String id, {String pet = 'x1', String name = 'Тарзан', String body = 'Сайхан өдөр #нар', int likes = 5, bool mine = false, int min = 0}) => {
      'id': id, 'pet': pet, 'pet_name': name, 'pet_kind': 'dog', 'breed': 'Самоед', 'photo_path': null, 'mine': mine, 'body': body, 'media': [], 'likes': likes, 'comments': 2, 'liked': false, 'saved': false, 'followed': false, 'handle': 'tarzan',
      'created_at': DateTime.utc(2027, 1, 1, 12).subtract(Duration(minutes: min)).toIso8601String(),
    };

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(url: 'http://localhost', publishableKey: 'k', httpClient: MockClient((r) => srv(r)), authOptions: const FlutterAuthClientOptions(localStorage: EmptyLocalStorage(), autoRefreshToken: false, detectSessionInUri: false));
    st.prefs = await SharedPreferences.getInstance();
    st.onToast = toast;
  });
  setUp(() {
    srv = Fake();
    feed.clear();
    feed.ready = null;
    st.user = AppUser(id: 'u1', email: 'a@b.mn', name: 'Туршилт');
    st.signedIn = true;
    st.profiles = [Pet(id: 'd1', k: 'dog', name: 'Хоггий')];
    st.cur = 'd1';
    st.tab = 'feed';
    st.screen = 'app';
  });

  Future<void> wait(WidgetTester t, [int n = 8]) async {
    for (var i = 0; i < n; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> show(WidgetTester t, Widget w, {Size size = const Size(390, 1200)}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(navigatorKey: navKey, home: Scaffold(body: w)));
    await wait(t);
  }

  Future<void> end(WidgetTester t) async {
    await t.pump(const Duration(seconds: 4)); // a toast leaves
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  }

  test('an @name made from a name, and what it may be', () {
    expect(handleFrom('Хоггий'), 'khoggii');
    expect(handleFrom('Цагаан Сувд 2'), 'tsagaan_suvd_2');
    expect(handleFrom('Бо'), 'bo_pet');
    for (final n in ['Хоггий', 'Бо', 'КОКО', 'Ө', 'Цагаан-Сувд', 'Урт урт урт нэртэй амьтан', 'Rex']) {
      expect(handleOk(handleFrom(n)), isTrue, reason: n);
    }
    expect(['ab', '.abc', 'abc.', 'a..b', 'коко', 'Abc', 'a b'].any(handleOk), isFalse);
    expect(['koko', 'koko_1', 'k.o.k.o'].every(handleOk), isTrue);
  });

  testWidgets('like: at once, the server\'s number after; back when it did not go', (t) async {
    srv.posts = [post('p1')];
    await show(t, const FeedTab());
    expect(find.text('Сайхан өдөр #нар'), findsOneWidget);
    srv.say['feed_like'] = 9;
    final p = feed.posts['p1']!;
    feed.like(p);
    expect((p.liked, p.likes), (true, 6)); // before the server has said anything
    await wait(t);
    expect(find.bySemanticsLabel(RegExp(r'9 таалагдсан$')), findsOneWidget);
    srv.status = 500;
    await t.tap(find.bySemanticsLabel(RegExp(r'9 таалагдсан$')));
    await wait(t);
    expect(find.bySemanticsLabel(RegExp(r'9 таалагдсан$')), findsOneWidget);
    expect(feed.posts['p1']!.liked, isTrue);
    await end(t);
  });

  testWidgets('save, and the page of saved posts', (t) async {
    srv.posts = [post('p1')];
    await show(t, const FeedTab());
    await t.tap(find.bySemanticsLabel('Хадгалах'));
    await wait(t);
    expect(srv.last('feed_save'), {'p_post': 'p1', 'p_on': true});
    srv.posts = [post('p1')..['saved'] = true];
    await t.tap(find.bySemanticsLabel('Хадгалсан постууд'));
    await wait(t);
    expect(find.byType(SavedPage), findsOneWidget);
    expect(find.descendant(of: find.byType(SavedPage), matching: find.text('Сайхан өдөр #нар')), findsOneWidget);
    await end(t);
  });

  testWidgets('a comment is written and its count grows; the post\'s owner can delete it by holding', (t) async {
    srv.posts = [post('p1', mine: true)];
    await show(t, const FeedTab());
    await t.tap(find.bySemanticsLabel(RegExp(r'2 сэтгэгдэл$')));
    await wait(t);
    expect(find.byType(PostPage), findsOneWidget);
    await t.enterText(find.byType(TextField).last, '  Хөөрхөн!  ');
    await t.pump();
    srv.comments = [{'id': 'c1', 'pet': 'x2', 'pet_name': 'Коко', 'pet_kind': 'cat', 'body': 'Хөөрхөн!', 'created_at': DateTime.now().toIso8601String(), 'mine': false, 'can_drop': true}];
    await t.tap(find.bySemanticsLabel('Илгээх'));
    await wait(t);
    expect(srv.last('feed_comment')['p_body'], 'Хөөрхөн!');
    expect(srv.last('feed_comment')['p_pet'], 'd1');
    expect(find.text('Хөөрхөн!'), findsOneWidget);
    expect(find.descendant(of: find.byType(PostPage), matching: find.bySemanticsLabel(RegExp(r'3 сэтгэгдэл$'))), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Сэтгэгдлийн цэс'));
    await wait(t);
    await t.tap(find.text('Устгах')); // a tap is enough here
    await wait(t);
    expect(srv.last('feed_comment_drop'), {'p_id': 'c1'});
    expect(find.text('Хөөрхөн!'), findsNothing);
    await end(t);
  });

  testWidgets('a new comment is there at once and grows in; one that did not go is taken back with its words kept', (t) async {
    srv.posts = [post('p1')];
    srv.comments = [{'id': 'c1', 'pet': 'x2', 'pet_name': 'Коко', 'pet_kind': 'cat', 'body': 'Эхний', 'created_at': DateTime.now().toIso8601String(), 'mine': false, 'can_drop': false}];
    await show(t, const FeedTab());
    openPost('p1');
    await wait(t);
    double tall(String s) => t.getSize(find.ancestor(of: find.text(s), matching: find.byType(SizeTransition)).first).height;
    final whole = tall('Эхний');
    srv.say['feed_comment'] = 'slow';
    await t.enterText(find.byType(TextField).last, 'Шинэ');
    await t.pump();
    await t.tap(find.bySemanticsLabel('Илгээх'));
    await t.pump();
    final sent = srv.last('feed_comment')['p_id'];
    expect(sent, isNotNull);
    await wait(t);
    expect(find.descendant(of: find.byType(SingleChildScrollView), matching: find.text('Шинэ')), findsNothing);
    expect(t.widget<TextField>(find.byType(TextField).last).controller!.text, 'Шинэ');
    expect(feed.posts['p1']!.comments, 2);
    srv.say.remove('feed_comment');
    srv.comments = [...srv.comments, {...srv.comments.first, 'id': 'c2', 'body': 'Шинэ хариу', 'mine': false}];
    await feed.loadComments('p1'); // somebody else wrote
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    await t.pump(const Duration(milliseconds: 60));
    final early = tall('Шинэ хариу');
    await wait(t);
    expect(early, lessThan(whole * .8));
    expect(tall('Шинэ хариу'), closeTo(whole, 1));
    await end(t);
  });

  testWidgets('an answer goes under its comment, with whom it is for', (t) async {
    Map<String, dynamic> c(String id, String n, String s, {String? root, String to = ''}) => {'id': id, 'pet': 'x$n', 'pet_name': n, 'pet_kind': 'cat', 'body': s, 'created_at': DateTime.now().toIso8601String(), 'mine': false, 'can_drop': false, 'handle': '', 'root': root, 'reply_name': to};
    srv.posts = [post('p1')];
    srv.comments = [c('c1', 'Коко', 'Нэг'), for (var i = 0; i < 5; i++) c('r$i', 'Бор', 'Хариу $i', root: 'c1', to: i == 4 ? '@koko' : ''), c('c2', 'Дөл', 'Хоёр')];
    await show(t, const FeedTab());
    openPost('p1');
    await wait(t);
    expect(find.text('Хариу 0'), findsNothing); // the last two only
    expect(find.text('Хариу 3'), findsOneWidget);
    expect(find.text('@koko Хариу 4', findRichText: true), findsOneWidget);
    expect(t.getTopLeft(find.text('Хариу 3')).dx, greaterThan(t.getTopLeft(find.text('Нэг')).dx + 30));
    await t.tap(find.text('Өмнөх 3 хариултыг харах'));
    await wait(t);
    expect(find.text('Хариу 0'), findsOneWidget);
    await t.ensureVisible(find.text('Хариулах').last);
    await t.pump();
    await t.tap(find.text('Хариулах').last); // under the second comment
    await wait(t);
    expect(find.text('Хариулж байна: Дөл', findRichText: true), findsOneWidget);
    await t.enterText(find.byType(TextField).last, 'Баярлалаа');
    await t.pump();
    await t.tap(find.bySemanticsLabel('Илгээх'));
    await wait(t);
    expect(srv.last('feed_comment')['p_reply'], 'c2');
    expect(find.text('Хариулж байна: Дөл', findRichText: true), findsNothing);
    await t.tap(find.text('Хариулах').at(1)); // an answer itself
    await wait(t);
    await t.enterText(find.byType(TextField).last, 'Тийм');
    await t.pump();
    await t.tap(find.bySemanticsLabel('Илгээх'));
    await wait(t);
    expect(srv.last('feed_comment')['p_reply'], 'r0');
    await end(t);
  });

  testWidgets('who sees a post and the colour behind its words are chosen', (t) async {
    own() => srv.last('feed_post');
    srv.own = 'khoggii';
    await show(t, const FeedTab());
    openCompose();
    await wait(t);
    await t.enterText(find.byType(TextField).last, 'Сайн уу');
    await t.pump();
    await t.tap(find.text('Нийтлэх'));
    await wait(t, 14);
    expect(own().containsKey('p_aud') || own().containsKey('p_back'), isFalse); // as it was before, for everybody
    openCompose();
    await wait(t);
    await t.enterText(find.byType(TextField).last, 'Сайн уу');
    await t.pump();
    await t.tap(find.text('Олон нийтэд'));
    await wait(t);
    await t.tap(find.text('Зөвхөн дагагчдад'));
    await wait(t);
    await t.tap(find.bySemanticsLabel('Өнгө 3'));
    await wait(t);
    await t.tap(find.text('Нийтлэх'));
    await wait(t, 14);
    expect((own()['p_aud'], own()['p_back']), ('follow', '2'));
    openCompose();
    await wait(t);
    await t.enterText(find.byType(TextField).last, 'Өөртөө');
    await t.pump();
    await t.tap(find.bySemanticsLabel('Өөр өнгө сонгох'));
    await wait(t);
    expect(find.byType(Slider), findsNWidgets(2));
    await t.tapAt(t.getCenter(find.byType(Slider).first) - const Offset(60, 0));
    await wait(t);
    await t.tap(find.text('Нийтлэх'));
    await wait(t, 14);
    expect(own()['p_back'], matches(RegExp(r'^#[0-9a-f]{6}$')));
    await end(t);
  });

  test('colours: the app\'s own, any other, and dark words on a light one', () {
    expect(wordsBack('', 'p1'), wordsBack('${autoBack('p1')}', 'zzz'));
    expect(wordsBack('#ffe680', 'p1').first, const Color(0xFFFFE680));
    expect(wordsInk(wordsBack('#ffe680', 'p1')), isNot(Colors.white));
    expect(wordsInk(wordsBack('#16161d', 'p1')), Colors.white);
    expect(wordsBack('<svg>', 'p1'), wordsBack('', 'p1'));
  });

  testWidgets('a post being written stays when the pet is deleted on another phone', (t) async {
    await show(t, const FeedTab());
    openCompose();
    await wait(t);
    final pets = st.profiles, cur = st.cur;
    st.profiles = [];
    st.cur = null;
    st.changed();
    await wait(t);
    expect(t.takeException(), isNull);
    expect(find.byType(ComposePage), findsOneWidget);
    st.profiles = pets;
    st.cur = cur;
    await end(t);
  });

  testWidgets('a friend opens the same page, with the chat and since when', (t) async {
    st.hasChat = true;
    st.frReqs = [{'id': 't1', 'from_pet': 'x1', 'to_pet': 'd1', 'status': 'accepted', 'created_at': '2026-12-31T05:00:00Z', 'responded_at': '2026-12-31T06:00:00Z'}];
    st.frCards = {'x1': {'id': 'x1', 'name': 'Тарзан', 'kind': 'dog', 'owner_name': 'Ану'}};
    addTearDown(() {
      st.frReqs = [];
      st.frCards = {};
      st.hasChat = false;
    });
    srv.posts = [post('p1')];
    await show(t, const FeedTab());
    openFriendCloud('t1');
    await wait(t);
    expect(find.byType(PetPage), findsOneWidget);
    expect(find.text('1.2К'), findsOneWidget);
    expect(find.textContaining('Хоггий, Тарзан хоёр 2026.12.31-нд найз болсон'), findsOneWidget);
    expect(find.text('Чатлах'), findsOneWidget);
    // the name begins right under the edge of the sheet, also when nothing has been posted
    srv.posts = [];
    await feed.load('pet:x1');
    await wait(t);
    final name = t.getTopLeft(find.descendant(of: find.byType(PetPage), matching: find.text('Тарзан'))).dy;
    final sheet = t.getTopLeft(find.ancestor(of: find.textContaining('найз болсон'), matching: find.byWidgetPredicate((w) => w is Container && w.constraints != null)).last).dy;
    expect(name - sheet, lessThan(40));
    await t.tap(find.bySemanticsLabel('Цэс').last);
    await wait(t);
    expect(find.text('Блоклох'), findsOneWidget);
    await t.tap(find.text('Найзаас хасах'));
    await wait(t);
    expect(find.text('Тарзан-г найзаас хасах уу?'), findsOneWidget);
    expect(find.byType(ZButton), findsNWidgets(2)); // tapped, not held
    closeSheet();
    await wait(t);
    await end(t);
  });

  testWidgets('search finds pets and posts, and empties again', (t) async {
    srv.posts = [post('p1'), post('p2', name: 'Мишээл', body: 'Нойрмог')];
    await show(t, const FeedTab());
    expect(find.byType(TextField), findsNothing); // only a round button beside the saved posts
    final a = t.getCenter(find.bySemanticsLabel('Хайх')), b = t.getCenter(find.bySemanticsLabel('Хадгалсан постууд'));
    expect((b.dy - a.dy).abs(), lessThan(1));
    expect(b.dx - a.dx, inInclusiveRange(40, 60));
    await t.tap(find.bySemanticsLabel('Хайх'));
    await wait(t);
    await t.enterText(find.byType(TextField).first, 'тарз');
    await wait(t, 10);
    expect(srv.last('feed')['p_q'], 'тарз');
    expect(find.text('7 дагагч'), findsOneWidget);
    expect(find.text('Нойрмог'), findsNothing);
    expect(find.byType(ComposeCard), findsNothing);
    await t.tap(find.bySemanticsLabel('Хайлтыг хаах'));
    await wait(t);
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(ComposeCard), findsOneWidget);
    await end(t);
  });

  testWidgets('the next page is asked for once, and only while there is more', (t) async {
    srv.posts = [for (var i = 0; i < 20; i++) post('p$i', min: i, body: 'Пост $i')];
    await feed.load('all');
    expect(feed.of('all').length, 15);
    await Future.wait([feed.load('all', more: true), feed.load('all', more: true)]);
    expect(feed.of('all').length, 20);
    expect(srv.times('feed'), 2);
    await feed.load('all', more: true);
    expect(srv.times('feed'), 2);
  });

  testWidgets('following is taken back with a second tap, also when an older answer comes in between', (t) async {
    srv.posts = [post('p1')];
    await show(t, const FeedTab());
    openPetPage('x1');
    await wait(t);
    Finder on(String s) => find.descendant(of: find.byType(PetPage), matching: find.text(s));
    final old = srv.wait['feed'] = Completer();
    unawaited(feed.load('all')); // asked before following
    await t.pump();
    await t.tap(on('Дагах'));
    await t.pump(const Duration(milliseconds: 300));
    srv.wait.clear();
    old.complete(); // it says: not followed
    await wait(t);
    expect(on('Дагалаа'), findsOneWidget);
    expect(feed.follows('x1'), isTrue);
    await t.tap(on('Дагалаа'));
    await wait(t);
    expect(srv.last('feed_follow'), {'p_pet': 'x1', 'p_on': false});
    expect(on('Дагах'), findsOneWidget);
    expect(feed.pets['x1']!.followers, 1240);
    // two quick taps go one after the other, so the last one counts
    final slow = srv.wait['feed_follow'] = Completer(), n = srv.times('feed_follow');
    await t.tap(on('Дагах'));
    await t.pump(const Duration(milliseconds: 50));
    await t.tap(on('Дагалаа'));
    await t.pump(const Duration(milliseconds: 50));
    expect(srv.times('feed_follow'), n + 1);
    srv.wait.clear();
    slow.complete();
    await wait(t);
    expect(srv.times('feed_follow'), n + 2);
    expect(srv.last('feed_follow')['p_on'], isFalse);
    expect(on('Дагах'), findsOneWidget);
    await end(t);
  });

  testWidgets('a pet\'s page: counts, line, follow', (t) async {
    srv.posts = [post('p1'), post('p2', body: 'Хоёр дахь')];
    await show(t, const FeedTab());
    await t.tap(find.text('Тарзан').first);
    await wait(t);
    expect(find.byType(PetPage), findsOneWidget);
    expect(find.text('1.2К'), findsOneWidget);
    expect(find.text('Цаснаас бусдад хайргүй.'), findsOneWidget);
    await t.tap(find.descendant(of: find.byType(PetPage), matching: find.text('Дагах')));
    await wait(t);
    expect(srv.last('feed_follow'), {'p_pet': 'x1', 'p_on': true});
    expect(find.descendant(of: find.byType(PetPage), matching: find.text('Дагалаа')), findsOneWidget);
    expect(feed.pets['x1']!.followers, 1241);
    await end(t);
  });

  testWidgets('the first post asks for an @name once; the words go with their #hashtag', (t) async {
    await show(t, const FeedTab());
    openCompose();
    await wait(t);
    await t.enterText(find.byType(TextField).last, 'Паркт тоглолоо #уулын_аялал');
    await t.pump();
    await t.tap(find.text('Нийтлэх'));
    await wait(t);
    expect(srv.times('feed_post'), 0);
    expect(find.text('khoggii'), findsOneWidget); // a first idea
    await t.enterText(find.byType(TextField).last, 'Taken');
    await t.tap(find.text('Хадгалаад нийтлэх'));
    await wait(t);
    expect(find.textContaining('авсан байна'), findsOneWidget);
    expect(srv.times('feed_post'), 0);
    await t.enterText(find.byType(TextField).last, 'Khoggii 1');
    await t.tap(find.text('Хадгалаад нийтлэх'));
    await wait(t, 14);
    expect(srv.last('feed_name'), {'p_pet': 'd1', 'p_name': 'khoggii_1'});
    expect(srv.last('feed_post')['p_body'], 'Паркт тоглолоо #уулын_аялал');
    expect(find.byType(ComposePage), findsNothing);
    openCompose();
    await wait(t);
    await t.enterText(find.byType(TextField).last, 'Хоёр дахь');
    await t.pump();
    await t.tap(find.text('Нийтлэх'));
    await wait(t);
    expect(srv.times('feed_post'), 2);
    expect(srv.times('feed_name'), 2);
    await end(t);
  });

  testWidgets('a post: a square, @name, follow beside the dots, a menu by the dots', (t) async {
    srv.posts = [
      post('p1')..['media'] = [{'kind': 'image', 'path': 'x.jpg', 'w': 1600, 'h': 900}],
      post('p2', pet: 'd1', name: 'Хоггий', mine: true, body: 'Урт бичвэр ' * 80, min: 5),
    ];
    await show(t, const FeedTab(), size: const Size(390, 1700));
    for (final f in [find.byType(PostMedia), find.byType(LikeTap).last]) {
      final s = t.getSize(f);
      expect(s.width, closeTo(s.height, .5));
    }
    expect(find.textContaining('@tarzan · '), findsNWidgets(2));
    expect(find.byType(FollowBtn), findsOneWidget); // not on my own
    await t.tap(find.text('Дагах'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 80)); // the bell swings
    expect(t.widgetList<Transform>(find.descendant(of: find.byType(BellToggle), matching: find.byType(Transform))).any((w) => w.transform.storage[1].abs() > .01), isTrue);
    await wait(t);
    expect(srv.last('feed_follow'), {'p_pet': 'x1', 'p_on': true});
    expect(find.text('Дагалаа'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Цэс').first);
    await wait(t);
    for (final s in ['Дагахаа болих', 'Хадгалах', 'Гомдол мэдүүлэх', 'Блоклох']) {
      expect(find.text(s), findsOneWidget);
    }
    await t.tap(find.text('Хадгалах'));
    await wait(t);
    expect(srv.last('feed_save'), {'p_post': 'p1', 'p_on': true});
    await t.tap(find.bySemanticsLabel('Цэс').last);
    await wait(t);
    expect(find.text('Блоклох'), findsNothing);
    await t.tap(find.text('Устгах'));
    await wait(t);
    expect(find.text('Постыг устгах уу?'), findsOneWidget);
    expect(srv.times('feed_drop'), 0);
    await t.tap(find.text('Устгах').last);
    await wait(t);
    expect(find.text('Постыг устгах уу?'), findsNothing);
    expect(srv.last('feed_drop'), {'p_post': 'p2'});
    await end(t);
  });

  testWidgets('on a photo a #hashtag opens its posts, the other words open the post', (t) async {
    srv.posts = [post('p1', body: '#нар')..['media'] = [{'kind': 'image', 'path': 'x.jpg', 'w': 900, 'h': 900}]];
    await show(t, const FeedTab());
    await t.tapAt(t.getTopLeft(find.text('#нар')) + const Offset(12, 10));
    await wait(t);
    expect(srv.last('feed')['p_q'], '#нар');
    expect(find.byType(PostPage), findsNothing);
    srv.posts = [post('p1', body: 'Өглөө')..['media'] = [{'kind': 'image', 'path': 'x.jpg', 'w': 900, 'h': 900}]];
    await t.tap(find.bySemanticsLabel('Хайлтыг хаах'));
    await feed.load('all');
    await wait(t);
    await t.tapAt(t.getTopLeft(find.text('Өглөө')) + const Offset(12, 10));
    await wait(t);
    expect(find.byType(PostPage), findsOneWidget);
    await end(t);
  });

  testWidgets('the picture at the top opens my pet\'s page; photo, camera and video stand without words', (t) async {
    await show(t, const FeedTab());
    for (final s in ['Зураг', 'Камер', 'Бичлэг']) {
      expect(find.text(s), findsNothing);
      expect(find.bySemanticsLabel(s), findsOneWidget);
    }
    await t.tap(find.bySemanticsLabel('Хоггий-ийн профайл'));
    await wait(t);
    expect(find.byType(PetPage), findsOneWidget);
    expect(find.text('@нэр сонгох'), findsOneWidget);
    await end(t);
  });

  testWidgets('photos that were sent are taken away again when the post is refused', (t) async {
    srv.say['feed_post'] = 'banned';
    final bad = await feed.post(st.profiles.first, 'x', [(kind: 'image', bytes: Uint8List(4), name: 'a', ext: 'jpg', mime: 'image/jpeg', info: const {'w': 10, 'h': 10})]);
    expect(bad, contains('админ'));
    expect(srv.asked.where((x) => x.$1.startsWith('POST /storage')), hasLength(1));
    expect(srv.asked.where((x) => x.$1.startsWith('DELETE /storage')), hasLength(1));
  });

  testWidgets('with the earlier feed.sql, without @names, posting still works', (t) async {
    srv.posts = [post('p1')..remove('handle')];
    srv.noNames = true;
    await show(t, const FeedTab());
    expect(find.textContaining('@tarzan'), findsNothing);
    openCompose();
    await wait(t);
    await t.enterText(find.byType(TextField).last, 'Сайн уу');
    await t.pump();
    await t.tap(find.text('Нийтлэх'));
    await wait(t, 14);
    expect(srv.times('feed_post'), 1);
    openPetPage('d1');
    await wait(t);
    expect(find.text('@нэр сонгох'), findsNothing);
    await end(t);
  });

  testWidgets('before feed.sql has been run the page says so', (t) async {
    srv.status = 404;
    await show(t, const FeedTab());
    expect(find.text('Сарвуу удахгүй нээгдэнэ'), findsOneWidget);
    expect(feed.ready, isFalse);
    await end(t);
  });

  testWidgets('everything fits on small and wide screens, and Home stays in the middle of the bar', (t) async {
    srv.posts = [post('p1', likes: 12689, body: 'Урт урт нэртэй амьтны урт пост #уулын_аялал #нар_жаргах #хамтдаа'), post('p2', body: 'Бичлэг ' * 60)];
    for (final s in const [Size(320, 568), Size(360, 740), Size(844, 390), Size(1280, 800)]) {
      await show(t, const Stack(children: [FeedTab(), Positioned(left: 0, right: 0, bottom: 0, child: NavBar())]), size: s);
      expect(t.takeException(), isNull, reason: '$s');
      for (final (open, type) in [(() => openPost('p1'), PostPage), (() => openPetPage('x1'), PetPage), (openCompose, ComposePage)]) {
        open();
        await wait(t);
        expect(find.byType(type), findsOneWidget);
        expect(t.takeException(), isNull, reason: '$type $s');
        navKey.currentState!.popUntil((r) => r.isFirst);
        await wait(t, 5);
      }
    }
    expect(find.text('Сарвуу'), findsNWidgets(2));
    final home = t.getCenter(find.bySemanticsLabel(RegExp('^Нүүр')));
    expect(home.dx, closeTo(640, 1));
    await end(t);
  });

  testWidgets('a comment under my post rings the bell once per post', (t) async {
    st.notes.clear();
    feed.signal({'what': 'comment', 'pet': 'Коко', 'text': 'Сайхан', 'post': 'p9'});
    feed.signal({'what': 'comment', 'pet': 'Бор', 'text': 'Гоё', 'post': 'p9'});
    expect(st.notes.where((n) => n.action == 'post:p9'), hasLength(1));
    expect(st.notes.first.b, 'Гоё');
    await wait(t);
  });
}
