import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;
import 'package:zoomies/models.dart';
import 'package:zoomies/screens/shell.dart';
import 'package:zoomies/store.dart';
import 'package:zoomies/util.dart';

String? status; // my organisation's; null = I have none
List<Map> asks = [];

Map appt(String id, {String s = 'requested', int day = 1}) => {'id': id, 'clinic_id': 'c1', 'status': s, 'day': addDays(todayStr(), day), 'at': '10:00:00', 'pet_name': 'Хоггий'};

Future<http.Response> server(http.Request r) async {
  http.Response js(Object? o) => http.Response.bytes(utf8.encode(jsonEncode(o)), 200, headers: {'content-type': 'application/json'}, request: r);
  final p = r.url.path;
  if (p.endsWith('/organizations')) return js([if (status != null) {'id': 'o1', 'user_id': 'u1', 'kind': 'clinic', 'status': status, 'clinic_id': 'c1', 'name': 'Эмнэлэг'}]);
  if (p.endsWith('/clinics')) return js([{'id': 'c1', 'name': 'Эмнэлэг', 'active': true}]);
  if (p.endsWith('/appointments')) return js(asks);
  return js([]);
}

void main() {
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
    await st.init();
  });

  Future<void> signIn() async {
    st.stopLive();
    st.clearSession();
    st.user = AppUser(id: 'u1', email: 'a@example.com', name: 'А', address: '');
    st.signedIn = true;
    await st.loadOrg();
  }

  test('what is new on my organisation page, until it is opened', () async {
    status = null;
    await signIn();
    expect(st.org, isNull);
    expect(st.orgNews, 0);

    // just applied: waiting for the admin is not news; the answer is
    status = 'pending';
    await signIn();
    expect(st.orgNews, 0);
    status = 'approved';
    await st.loadOrg();
    expect(st.orgNews, 1);
    st.orgSaw();
    expect(st.orgNews, 0);

    // a booking while the app was closed; an old one, an answered one and yesterday's do not count
    asks = [appt('a1'), appt('a2', s: 'confirmed'), appt('a3', day: -1)];
    await signIn();
    expect(st.orgNews, 1);
    expect(st.orgWaiting, 1);
    st.notes = [Note(id: 'n1', type: 'box', t: '', b: '', action: 'tab:org', time: 1), Note(id: 'n2', type: 'box', t: '', b: '', time: 1)];
    st.orgSaw();
    expect(st.orgNews, 0);
    expect(st.orgWaiting, 1); // seen, but still to be answered
    expect([for (final n in st.notes) n.read], [true, false]);

    // remembered after the next start, and a second booking is new again
    await signIn();
    expect(st.orgNews, 0);
    asks.add(appt('a4'));
    await st.loadOrg();
    expect(st.orgNews, 1);
    expect(st.orgWaiting, 2);
    st.stopLive();
    st.clearSession();
    expect(st.orgNews, 0);
  });

  testWidgets('the button: hidden, calm with a number, shining red', (t) async {
    var taps = 0;
    Future<void> show({bool on = true, int n = 0, bool glow = false, bool still = false}) => t.pumpWidget(MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(size: const Size(390, 844), disableAnimations: still),
            child: Center(child: FloatBtn(show: on, icon: 'clinic', label: 'Байгууллага', count: n, glow: glow, badgeRight: true, onTap: () => taps++)),
          ),
        ));
    Color fill() => (t.widget<AnimatedContainer>(find.byType(AnimatedContainer)).decoration! as BoxDecoration).color!;

    await show(on: false);
    await t.pumpAndSettle();
    await t.tap(find.byType(FloatBtn), warnIfMissed: false);
    expect(taps, 0);

    await show(n: 2);
    await t.pumpAndSettle();
    final calm = fill();
    expect(find.text('2'), findsOneWidget);
    await t.tap(find.byType(FloatBtn));
    expect(taps, 1);

    await show(n: 3, glow: true);
    await t.pump(const Duration(seconds: 2));
    expect(fill(), isNot(calm));
    expect(t.hasRunningAnimations, isTrue);
    await show(n: 3);
    await t.pumpAndSettle(); // it stops once opened
    expect(fill(), calm);
    await show(n: 3, glow: true, still: true);
    await t.pumpAndSettle(); // no movement for those who turned it off
    expect(fill(), isNot(calm));
  });
}
