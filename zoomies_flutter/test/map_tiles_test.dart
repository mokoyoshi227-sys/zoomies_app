// The map of clinics and shelters: once it has moved to its pins, the pictures of that zoom are really asked for.
// (They used to be cancelled right after they were asked for, and the map stayed blurred.)
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
// ignore: implementation_imports
import 'package:flutter_map/src/layer/tile_layer/tile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zoomies/screens/places_map.dart';

void main() {
  late Directory dir;
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    dir = Directory.systemTemp.createTempSync('zoomies_tiles');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => dir.path);
  });

  http.Client server() => MockClient((r) async {
        if (r.url.host.startsWith('nominatim')) return http.Response(jsonEncode([{'lat': r.url.query.contains('A1') ? '47.920' : '47.918', 'lon': '106.915'}]), 200);
        return http.Response.bytes(TileProvider.transparentImage, 200, headers: {'content-type': 'image/png'});
      });

  for (final (what, known) in [('with a saved spot', true), ('looked up by their address', false)]) {
    testWidgets('two places close together, $what', (t) async {
      t.view.physicalSize = const Size(487, 965);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final log = <String>[];
      var zoom = 0.0;
      var waiting = -1, sharp = 0;
      await http.runWithClient(() async {
        final items = [
          for (var i = 0; i < 2; i++) {'id': '$known$i', 'name': 'Эмнэлэг', 'address': 'A$i', 'district': 'Баянзүрх', if (known) ...{'lat': 47.918 + i * .002, 'lng': 106.917 - i * .004}},
        ];
        await t.pumpWidget(MaterialApp(
          home: Scaffold(
            body: SizedBox.expand(child: PlacesMap(items: items, view: (_) => (photo: '', sub: '', score: null, status: null, canGo: false, phone: ''), icon: 'clinic', onOpen: (_) {}, onGo: (_) {}, head: const SizedBox(height: 200), headH: 210, emptyTitle: '', emptyText: '')),
          ),
        ));
        for (var i = 0; i < 90; i++) {
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
          await t.pump(const Duration(milliseconds: 50));
          zoom = MapCamera.of(t.element(find.byType(TileLayer))).zoom;
          final tiles = [for (final e in t.widgetList<Tile>(find.byType(Tile))) e.tileImage];
          waiting = tiles.where((e) => e.loadStarted == null).length;
          sharp = tiles.where((e) => e.coordinates.z == zoom.round() && e.loadStarted != null).length;
          final l = 'zoom ${zoom.toStringAsFixed(2)}: ${tiles.length} pictures, $sharp of this zoom asked for, $waiting never asked for';
          if (log.isEmpty || log.last != l) log.add(l);
        }
        await t.pumpWidget(const SizedBox());
      }, server);
      printOnFailure(log.join('\n'));
      expect(zoom, greaterThan(14));
      expect(sharp, greaterThan(0));
      expect(waiting, 0);
    });
  }
}
