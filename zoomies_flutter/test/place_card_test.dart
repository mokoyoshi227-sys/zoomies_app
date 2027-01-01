import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;
import 'package:zoomies/models.dart';
import 'package:zoomies/store.dart';
import 'package:zoomies/widgets/place_card.dart';

const vet = {'id': 'v1', 'name': 'Б. Сараа', 'specialty': 'Мэс заслын эмч', 'active': true};

/// what the two functions in supabase/ratings.sql answer
int mine = 0;
final sent = <Map>[];
String refuse = '';
bool ready = true;

Future<http.Response> server(http.Request r) async {
  http.Response js(Object? o, [int code = 200]) => http.Response.bytes(utf8.encode(jsonEncode(o)), code, headers: {'content-type': 'application/json'}, request: r);
  if (r.url.path.endsWith('/rpc/place_scores')) {
    if (!ready) return js({'code': 'PGRST202', 'message': 'no function'}, 404);
    return js([
      {'kind': 'vet', 'id': 'v1', 'score': mine == 0 ? 4.5 : (9 + mine) / 3, 'votes': mine == 0 ? 2 : 3, 'mine': mine == 0 ? null : mine, 'own': false},
      {'kind': 'clinic', 'id': 'c1', 'score': null, 'votes': 0, 'mine': null, 'own': true},
    ]);
  }
  if (r.url.path.endsWith('/rpc/rate_place')) {
    final p = jsonDecode(r.body) as Map;
    sent.add(p);
    if (refuse.isNotEmpty) return js({'code': 'P0001', 'message': refuse}, 400);
    mine = (p['p_stars'] as int?) ?? 0;
    return js(null);
  }
  return js([]);
}

void main() {
  final said = <String>[];

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://example.supabase.co',
      publishableKey: 'x',
      httpClient: MockClient(server),
      authOptions: const FlutterAuthClientOptions(localStorage: EmptyLocalStorage(), autoRefreshToken: false, detectSessionInUri: false),
    );
  });

  setUp(() async {
    mine = 0;
    refuse = '';
    ready = true;
    sent.clear();
    said.clear();
    st.onToast = said.add;
    st.user = AppUser(id: 'u1', email: 'a@example.com', name: 'А', address: '');
    st.signedIn = true;
    st.scores = {};
  });

  Future<void> show(WidgetTester t, {String kind = 'vet', Map<String, dynamic> row = vet, double width = 350}) async {
    t.view.physicalSize = Size(width, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(st.loadScores);
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ListenableBuilder(listenable: st, builder: (_, _) => PlaceCard(kind: kind, row: row, photo: '', icon: 'steth', about: 'Мэс заслын эмч', extra: ('steth', 3, 'эмч'))),
        ),
      ),
    ));
    await t.pump(const Duration(milliseconds: 400));
  }

  /// taps, then lets the made-up server answer
  Future<void> send(WidgetTester t, Finder f) async {
    await t.tap(f);
    for (var i = 0; i < 18; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await t.pump(const Duration(milliseconds: 60));
    }
  }

  Future<void> tapStar(WidgetTester t, int n) => send(t, find.byWidgetPredicate((w) => w is Semantics && w.properties.label == '$n од'));

  testWidgets('a rating is given, changed and taken back', (t) async {
    await show(t);
    expect(find.text('4.5'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('Хэдэн од өгөх вэ?'), findsNothing);
    // 4.5: four whole stars and a half one
    expect([for (final a in t.widgetList<Align>(find.descendant(of: find.byType(StarRow), matching: find.byType(Align)))) a.widthFactor], [1, 1, 1, 1, .5]);

    await t.tap(find.text('Үнэлэх'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('Хэдэн од өгөх вэ?'), findsOneWidget);
    await tapStar(t, 3);
    expect(sent.single, {'p_kind': 'vet', 'p_id': 'v1', 'p_stars': 3});
    expect(find.text('4.0'), findsOneWidget);
    expect(find.text('3 · Өөрчлөх'), findsOneWidget);
    expect(find.text('Таны үнэлгээ'), findsNothing); // closed again

    await t.tap(find.text('3 · Өөрчлөх'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    await tapStar(t, 5);
    expect(find.text('5 · Өөрчлөх'), findsOneWidget);

    await t.tap(find.text('5 · Өөрчлөх'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    await tapStar(t, 5); // the chosen star again: taken back
    expect(sent.last['p_stars'], isNull);
    expect(find.text('Үнэлэх'), findsOneWidget);

    await t.tap(find.text('Үнэлэх'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    await tapStar(t, 4);
    await t.tap(find.text('4 · Өөрчлөх'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    await send(t, find.textContaining('Үнэлгээгээ буцаах', findRichText: true));
    expect(sent.last['p_stars'], isNull);
    expect(find.text('Үнэлэх'), findsOneWidget);
    expect(said, ['Үнэлгээ өгсөнд баярлалаа!', 'Үнэлгээ өгсөнд баярлалаа!', 'Үнэлгээгээ буцаалаа.', 'Үнэлгээ өгсөнд баярлалаа!', 'Үнэлгээгээ буцаалаа.']);
  });

  testWidgets('a finger slides along the stars, and the word for the one under it shows', (t) async {
    await show(t);
    await t.tap(find.text('Үнэлэх'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    Finder star(int n) => find.byWidgetPredicate((w) => w is Semantics && w.properties.label == '$n од');
    final g = await t.startGesture(t.getCenter(star(1)));
    await t.pump(const Duration(milliseconds: 150));
    expect(find.text('Муу'), findsOneWidget);
    await g.moveTo(t.getCenter(star(2)));
    await g.moveTo(t.getCenter(star(4)));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Маш сайн'), findsOneWidget);
    expect(sent, isEmpty); // nothing is sent until the finger lets go
    await g.up();
    await send(t, find.text('Мэс заслын эмч').first);
    expect(sent.single['p_stars'], 4);
    expect(find.text('4 · Өөрчлөх'), findsOneWidget);
  });

  testWidgets('nobody rates their own page, and a signed-out visitor is asked to sign in', (t) async {
    await show(t, kind: 'clinic', row: {'id': 'c1', 'name': 'Эмнэлэг'});
    expect(find.text('Үнэлгээгүй'), findsOneWidget);
    expect(find.text('Үнэлэх'), findsNothing);

    st.signedIn = false;
    await show(t);
    await t.tap(find.text('Үнэлэх'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('Хэдэн од өгөх вэ?'), findsNothing);
    expect(said.single, contains('нэвтэрч'));
  });

  testWidgets('a refusal from the server is told and nothing changes', (t) async {
    refuse = 'own page';
    await show(t);
    await t.tap(find.text('Үнэлэх'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    await tapStar(t, 5);
    expect(said.single, 'Өөртөө үнэлгээ өгөх боломжгүй.');
    expect(find.text('4.5'), findsOneWidget);
  });

  testWidgets('before ratings.sql is run there are no stars', (t) async {
    ready = false;
    await show(t);
    expect(st.hasRatings, isFalse);
    expect(find.text('Үнэлэх'), findsNothing);
    expect(find.textContaining('Б. Сараа', findRichText: true), findsOneWidget);
  });

  testWidgets('fits a narrow phone with a long name', (t) async {
    mine = 4;
    await show(t, row: {...vet, 'name': 'Бат-Эрдэнийн Энхжаргалсайхан малын их эмч'}, width: 280);
    await t.tap(find.text('4 · Өөрчлөх'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(t.takeException(), isNull);
  });
}
