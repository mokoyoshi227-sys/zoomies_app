// The pages of a vet, a clinic and a shelter: what is on them, where the buttons lead, and that going back does not pile pages up.
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:zoomies/models.dart';
import 'package:zoomies/screens/adopt.dart';
import 'package:zoomies/screens/vets.dart';
import 'package:zoomies/store.dart';
import 'package:zoomies/widgets/common.dart';
import 'package:zoomies/widgets/photo_page.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://example.supabase.co',
      publishableKey: 'x',
      httpClient: MockClient((r) async => http.Response('[]', 200, request: r, headers: {'content-type': 'application/json'})),
      authOptions: const FlutterAuthClientOptions(localStorage: EmptyLocalStorage(), autoRefreshToken: false, detectSessionInUri: false),
    );
  });

  setUp(() {
    st.onToast = (_) {};
    st.user = AppUser(id: 'u1', email: 'a@example.com', name: 'А', address: '');
    st.signedIn = true;
    st.hasSvc = st.hasRatings = true;
    st.scores = {};
    st.profiles = [Pet(id: 'd1', k: 'dog', name: 'Хоггий', cloud: true)];
    st.cur = 'd1';
    st.clinics = [
      {'id': 'c1', 'name': 'Хотын амьтны эмнэлэг', 'phone': '77001122', 'district': 'Сүхбаатар дүүрэг', 'address': '1-р хороо', 'hours': 'Өдөр бүр 09:00–21:00', 'services': ['Вакцин', 'Шүд'], 'description': 'Тайлбар'},
      {'id': 'c2', 'name': 'Хоосон', 'booking': false},
    ];
    st.vets = [
      {'id': 'v1', 'clinic_id': 'c1', 'name': 'Б. Болормаа', 'specialty': 'Малын их эмч', 'phone': '99110022', 'bio': '12 жил'},
      {'id': 'v2', 'clinic_id': null, 'name': 'Бат-Эрдэнийн Энхжаргалсайхан', 'specialty': ''},
    ];
    st.shelters = [{'id': 's1', 'name': 'Дулаан гэр', 'phone': '88110033', 'district': 'Баянзүрх дүүрэг', 'address': '20-р хороо'}];
    st.adopt = [{'id': 'a1', 'shelter_id': 's1', 'name': 'Бобби', 'kind': 'dog', 'status': 'available'}];
  });

  Future<void> host(WidgetTester t, {double w = 390, double h = 844}) async {
    t.view.physicalSize = Size(w, h);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(key: UniqueKey(), navigatorKey: navKey, home: const Scaffold(body: Text('нүүр'))));
  }

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> back(WidgetTester t) async {
    await t.tap(find.byWidgetPredicate((w) => w is Semantics && w.properties.label == 'Буцах').last);
    await settle(t);
  }

  Future<void> tapText(WidgetTester t, String s) async {
    await t.ensureVisible(find.text(s).last);
    await settle(t);
    await t.tap(find.text(s).last);
    await settle(t);
  }

  testWidgets('a clinic: its words, its vets, and booking over the page', (t) async {
    await host(t);
    openClinic('c1');
    await settle(t);
    for (final s in ['Малын эмнэлэг · Сүхбаатар дүүрэг', '1-р хороо, Сүхбаатар дүүрэг', 'Өдөр бүр 09:00–21:00', 'Вакцин', 'Тайлбар', 'Б. Болормаа', 'Үнэлэх']) {
      expect(find.text(s), findsOneWidget, reason: s);
    }
    await t.tap(find.text('Цаг захиалах'));
    await settle(t);
    expect(sheetMode, 'booking');
    closeSheet();
    await settle(t);
    expect(find.byType(ClinicPage), findsOneWidget);
    await back(t);
    expect(find.byType(PhotoPage), findsNothing);
  });

  testWidgets('clinic → vet → the same clinic goes back instead of opening it again', (t) async {
    await host(t);
    openClinic('c1');
    await settle(t);
    await tapText(t, 'Б. Болормаа');
    expect(find.byType(VetPage), findsOneWidget);
    await tapText(t, 'Хотын амьтны эмнэлэг');
    expect(find.byType(VetPage), findsNothing);
    expect(find.byType(ClinicPage), findsOneWidget);
    await back(t);
    expect(find.byType(PhotoPage), findsNothing);

    openVet('v1');
    await settle(t);
    await tapText(t, 'Хотын амьтны эмнэлэг');
    await tapText(t, 'Б. Болормаа');
    expect(find.byType(ClinicPage), findsNothing);
    await back(t);
    expect(find.byType(PhotoPage), findsNothing);
  });

  testWidgets('a shelter: its animals open over the page', (t) async {
    await host(t);
    openShelter('s1');
    await settle(t);
    expect(find.text('Асрамжийн газар · Баянзүрх дүүрэг'), findsOneWidget);
    expect(find.text('Залгах'), findsOneWidget);
    await tapText(t, 'Бобби');
    expect(sheetMode, 'adopt');
    closeSheet();
    await settle(t);
    await back(t);
    expect(find.byType(PhotoPage), findsNothing);
  });

  testWidgets('a place that disappears while its page is open says so', (t) async {
    await host(t);
    openClinic('c1');
    await settle(t);
    st.clinics = [];
    st.changed();
    await settle(t);
    expect(find.text('Мэдээлэл шинэчлэгдсэн'), findsOneWidget);
    expect(find.text('Цаг захиалах'), findsNothing);
    await back(t);
    expect(find.byType(PhotoPage), findsNothing);
  });

  testWidgets('fits small and wide screens, also with almost nothing filled in', (t) async {
    for (final (w, h) in [(280.0, 560.0), (360.0, 640.0), (1200.0, 800.0)]) {
      for (final open in [() => openClinic('c1'), () => openClinic('c2'), () => openVet('v1'), () => openVet('v2'), () => openShelter('s1')]) {
        await host(t, w: w, h: h);
        open();
        await settle(t);
        expect(t.takeException(), isNull, reason: '$w');
        expect(find.byType(PhotoPage), findsOneWidget);
      }
    }
    openVet('v2');
    await settle(t);
    expect(find.byType(WideBtn), findsNothing); // no number and no clinic: nothing to press
  });
}
