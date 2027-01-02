// A complaint about a vet or a clinic: who may write one, what must be filled in, what is sent, and the clinic's answer.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:zoomies/models.dart';
import 'package:zoomies/screens/complaints.dart';
import 'package:zoomies/screens/vets.dart';
import 'package:zoomies/store.dart';
import 'package:zoomies/util.dart';
import 'package:zoomies/widgets/common.dart';
import 'package:zoomies/widgets/hold_button.dart';

void main() {
  final asked = <(String, Map)>[];
  var rows = <Map<String, dynamic>>[], about = <Map<String, dynamic>>[];
  String? fail; // the server's refusal of the next write
  var ready = true;
  final said = <String>[];

  http.Response answer(http.Request r, Object? body, [int code = 200]) => http.Response.bytes(utf8.encode(jsonEncode(body)), code, request: r, headers: {'content-type': 'application/json; charset=utf-8'});
  Future<http.Response> server(http.Request r) async {
    final fn = r.url.pathSegments.last;
    if (!r.url.path.contains('/rpc/')) return answer(r, []);
    if (fn == 'my_complaints' || fn == 'clinic_complaints') {
      if (!ready) return answer(r, {'code': 'PGRST202', 'message': 'no function'}, 404);
      return answer(r, fn == 'my_complaints' ? rows : about);
    }
    final p = jsonDecode(r.body) as Map;
    asked.add((fn, p));
    if (fail != null) return answer(r, {'code': 'P0001', 'message': fail}, 400);
    if (fn == 'complain') {
      rows = [{'id': p['p_id'], 'number': 101, 'clinic_name': 'Хотын эмнэлэг', 'vet_name': '', 'pet_name': 'Хоггий', 'what': p['p_what'], 'day': p['p_day'], 'body': p['p_body'], 'phone': p['p_phone'], 'photos': [], 'status': 'new', 'reached': true, 'created_at': '2027-01-02T03:00:00Z'}];
      return answer(r, 'sent');
    }
    return answer(r, null);
  }

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://example.supabase.co', publishableKey: 'x', httpClient: MockClient(server),
      authOptions: const FlutterAuthClientOptions(localStorage: EmptyLocalStorage(), autoRefreshToken: false, detectSessionInUri: false),
    );
    await st.init();
    // the live channel is opened once, here, so that no test is left with its timer
    st.user = AppUser(id: 'u1', email: 'a.com', name: 'А', address: '');
    st.signedIn = true;
    await st.loadComplaints();
  });

  setUp(() {
    asked.clear();
    said.clear();
    rows = [];
    about = [];
    fail = null;
    ready = true;
    ComplainPage.drafts.clear();
    st.onToast = said.add;
    st.user = AppUser(id: 'u1', email: 'a@example.com', name: 'А', address: '', phone: '99112233');
    st.signedIn = true;
    st.hasSvc = st.hasRatings = st.hasComplaints = true;
    st.scores = {};
    st.notes = [];
    st.complaints = [];
    st.clinicComplaints = [];
    st.org = null;
    st.appts = [];
    st.profiles = [Pet(id: 'd1', k: 'dog', name: 'Хоггий', cloud: true), Pet(id: 'k1', k: 'cat', name: 'Коко', cloud: true)];
    st.cur = 'd1';
    st.clinics = [{'id': 'c1', 'name': 'Хотын эмнэлэг', 'phone': '77001122'}];
    st.vets = [{'id': 'v1', 'clinic_id': 'c1', 'name': 'Болормаа'}, {'id': 'v2', 'clinic_id': null, 'name': 'Бат'}];
  });

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> host(WidgetTester t, {double w = 390, double h = 844}) async {
    t.view.physicalSize = Size(w, h);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(key: UniqueKey(), navigatorKey: navKey, home: const Scaffold(body: Text('нүүр'))));
  }

  Future<void> tapText(WidgetTester t, String s) async {
    await t.ensureVisible(find.text(s).last);
    await settle(t);
    await t.tap(find.text(s).last);
    await settle(t);
  }

  const words = 'Мэс заслын дараа биеийн байдал нь муудсан.';

  testWidgets('offered on a vet\'s and a clinic\'s page, but not on my own, nor before the server is ready', (t) async {
    await host(t);
    openVet('v1');
    await settle(t);
    expect(find.text('Гомдол гаргах'), findsOneWidget);
    st.scores = {'vet:v1': const PlaceScore(own: true)};
    st.changed();
    await settle(t);
    expect(find.text('Гомдол гаргах'), findsNothing);
    openClinic('c1');
    await settle(t);
    expect(find.text('Гомдол гаргах'), findsOneWidget);
    ready = false;
    await st.loadComplaints();
    await settle(t);
    expect(st.hasComplaints, isFalse);
    expect(find.text('Гомдол гаргах'), findsNothing);
  });

  testWidgets('nothing is sent until everything is filled in; then all of it is', (t) async {
    await host(t);
    openComplain('clinic', 'c1');
    await settle(t);
    await tapText(t, 'Гомдол илгээх');
    expect(asked, isEmpty);
    for (final s in ['Амьтнаа сонгоно уу.', 'Нэгийг нь сонгоно уу.', 'Арай дэлгэрэнгүй бичнэ үү (20-иос дээш тэмдэгт).']) {
      expect(find.text(s), findsOneWidget, reason: s);
    }
    await tapText(t, 'Болормаа');
    await tapText(t, 'Хоггий');
    await tapText(t, 'Нас барсан');
    await t.enterText(find.byType(TextField).first, words);
    await tapText(t, 'Гомдол илгээх');
    final (fn, p) = asked.single;
    expect(fn, 'complain');
    expect([p['p_kind'], p['p_place'], p['p_pet'], p['p_what'], p['p_day'], p['p_body'], p['p_phone'], p['p_photos']], ['vet', 'v1', 'd1', 'death', todayStr(), words, '9911 2233', []]);
    expect(isUUID(p['p_id'] as String), isTrue);
    // it opens at once, and what I have just sent is not news
    expect(find.byType(ComplainPage), findsNothing);
    expect(find.text('Гомдол №101'), findsOneWidget);
    expect(find.text('Илгээсэн'), findsOneWidget);
    expect(st.complaintNews, 0);
    expect(ComplainPage.drafts, isEmpty);
  });

  testWidgets('a refusal keeps the page and the words; sending again uses the same id', (t) async {
    await host(t);
    openComplain('vet', 'v2');
    await settle(t);
    await tapText(t, 'Өөр амьтан');
    await t.enterText(find.byType(TextField).at(0), 'Бор');
    await tapText(t, 'Бусад');
    await t.enterText(find.byType(TextField).at(1), words);
    fail = 'boom';
    await tapText(t, 'Гомдол илгээх');
    expect(find.byType(ComplainPage), findsOneWidget);
    expect(said.last, 'Илгээж чадсангүй. Дахин оролдоно уу.');
    expect(find.text(words), findsOneWidget);
    fail = null;
    await tapText(t, 'Гомдол илгээх');
    expect(asked.length, 2);
    expect(asked[0].$2['p_id'], asked[1].$2['p_id']);
    expect([asked[1].$2['p_kind'], asked[1].$2['p_pet'], asked[1].$2['p_pet_name']], ['vet', null, 'Бор']);
  });

  testWidgets('what was written stays when the page is left by mistake', (t) async {
    await host(t);
    openComplain('clinic', 'c1');
    await settle(t);
    await t.enterText(find.byType(TextField).first, words);
    navKey.currentState!.pop();
    await settle(t);
    expect(find.text(words), findsNothing);
    openComplain('clinic', 'c1');
    await settle(t);
    expect(find.text(words), findsOneWidget);
  });

  testWidgets('my last visit there fills in the pet, the vet and the day', (t) async {
    st.appts = [{'id': 'a1', 'clinic_id': 'c1', 'vet_id': 'v1', 'pet_id': 'k1', 'day': addDays(todayStr(), -3), 'at': '10:00', 'status': 'done'}, {'id': 'a2', 'clinic_id': 'c1', 'vet_id': null, 'pet_id': 'd1', 'day': addDays(todayStr(), 3), 'at': '10:00', 'status': 'confirmed'}];
    await host(t);
    openComplain('clinic', 'c1');
    await settle(t);
    await tapText(t, 'Гэмтэж бэртсэн');
    await t.enterText(find.byType(TextField).first, words);
    await tapText(t, 'Гомдол илгээх');
    final p = asked.single.$2;
    expect([p['p_kind'], p['p_place'], p['p_pet'], p['p_day']], ['vet', 'v1', 'k1', addDays(todayStr(), -3)]);
  });

  Map<String, dynamic> one({String status = 'new', String? reply, String? note}) => {
        'id': 'x1', 'number': 105, 'clinic_name': 'Хотын эмнэлэг', 'vet_name': 'Болормаа', 'pet_name': 'Хоггий', 'customer': 'Ану', 'what': 'injury', 'day': '2026-12-20', 'body': words, 'phone': '9911 2233', 'photos': [],
        'status': status, 'reply': reply, 'reply_at': reply == null ? null : '2027-01-01T03:00:00Z', 'note': note, 'note_at': note == null ? null : '2027-01-01T05:00:00Z', 'reached': true, 'created_at': '2026-12-21T03:00:00Z',
      };

  testWidgets('an answer is told once and is read when opened', (t) async {
    await host(t);
    rows = [one()];
    await st.loadComplaints();
    st.complaintSaw(st.complaints.first);
    rows = [one(status: 'answered', reply: 'Уучлаарай, төлбөрийг буцаая.')];
    await st.complaintsMoved();
    await settle(t);
    expect(st.notes.single.t, 'Гомдолд тань хариу ирлээ');
    expect(st.notes.single.action, 'complaint:x1');
    expect(st.complaintNews, 1);
    await st.complaintsMoved();
    expect(st.notes.length, 1);
    openComplaint('x1');
    await settle(t);
    expect(find.text('Уучлаарай, төлбөрийг буцаая.'), findsOneWidget);
    expect(st.complaintNews, 0);
    expect(st.notes.single.read, isTrue);
    await tapText(t, 'Асуудал шийдэгдсэн');
    expect(asked.single.$1, 'close_complaint');
    expect(asked.single.$2, {'p_id': 'x1', 'p_status': 'solved'});
  });

  testWidgets('a closed one can no longer be changed; the admin\'s words are shown', (t) async {
    await host(t);
    rows = [one(status: 'declined', note: 'Баримт хангалтгүй байна.')];
    await st.loadComplaints();
    openComplaint('x1');
    await settle(t);
    expect(find.text('Баримт хангалтгүй байна.'), findsOneWidget);
    expect(find.text('Асуудал шийдэгдсэн'), findsNothing);
    expect(find.byType(HoldButton), findsNothing);
  });

  testWidgets('the clinic sees what waits, answers, and has no button to close or delete', (t) async {
    await host(t);
    st.org = {'id': 'o1', 'kind': 'clinic', 'status': 'approved', 'clinic_id': 'c1'};
    about = [one()];
    await st.loadComplaints();
    expect(st.complaintsWaiting, 1);
    openComplaints(clinic: true);
    await settle(t);
    await tapText(t, 'Хоггий · Гэмтэж бэртсэн');
    expect(find.text('Ану'), findsOneWidget);
    expect(find.byType(HoldButton), findsNothing);
    await tapText(t, 'Хариу илгээх');
    expect(asked, isEmpty);
    await t.enterText(find.byType(TextField), 'Бид хянаж үзээд маргааш залгая.');
    about = [one(status: 'answered', reply: 'Бид хянаж үзээд маргааш залгая.')];
    await tapText(t, 'Хариу илгээх');
    expect(asked.single.$1, 'answer_complaint');
    expect(asked.single.$2, {'p_id': 'x1', 'p_text': 'Бид хянаж үзээд маргааш залгая.'});
    expect(st.complaintsWaiting, 0);
    expect(find.text('Танай хариу'), findsOneWidget);
    expect(find.text('Хариу илгээх'), findsNothing);
  });

  testWidgets('fits small and wide screens', (t) async {
    rows = [one(status: 'answered', reply: words * 4, note: words)];
    await st.loadComplaints();
    for (final (w, h) in [(280.0, 560.0), (360.0, 640.0), (1200.0, 800.0)]) {
      await host(t, w: w, h: h);
      openComplain('clinic', 'c1');
      await settle(t);
      await tapText(t, 'Гомдол илгээх');
      expect(t.takeException(), isNull);
      openComplaints();
      await settle(t);
      openComplaint('x1');
      await settle(t);
      expect(t.takeException(), isNull, reason: '$w');
    }
  });
}
