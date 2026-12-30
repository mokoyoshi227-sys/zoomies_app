import 'dart:async';
import 'dart:convert';

import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../icons.dart';
import '../platform/platform.dart';
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';

/* Maps are OpenStreetMap inside the app: the delivery spot picker, clinics / shelters / a finder's spot, and directions.
   Addresses come from Nominatim, routes from the OpenStreetMap routing service (FOSSGIS). */
final ub = LatLng(ubCenter.$1, ubCenter.$2);

Future<dynamic> _osm(String url) async {
  final r = await http.get(Uri.parse(url), headers: {'Accept': 'application/json', if (!isWeb) 'User-Agent': 'Zoomies/1.0 (pet care app)'});
  if (r.statusCode != 200) throw Exception(r.statusCode);
  return jsonDecode(utf8.decode(r.bodyBytes));
}

Future<String> addrOf(double lat, double lng) async {
  final j = await _osm('https://nominatim.openstreetmap.org/reverse?format=jsonv2&lat=${lat.toStringAsFixed(6)}&lon=${lng.toStringAsFixed(6)}&zoom=18&addressdetails=1&accept-language=mn');
  final a = (j is Map ? j['address'] : null) as Map? ?? {};
  return [a['city_district'] ?? a['district'] ?? a['county'], a['suburb'] ?? a['quarter'] ?? a['neighbourhood'], a['road'], a['house_number']].where((x) => x != null && '$x'.isNotEmpty).join(', ');
}

final _spotCache = <String, (LatLng, bool)?>{};

/// a place with no saved spot: looked up by its address, then by its district (shown as approximate)
Future<(LatLng, bool)?> findSpot(String addr, String dist) async {
  final tries = <String>{};
  for (final p in [
    [addr, dist],
    [dist]
  ]) {
    final q = [...p.where((x) => x.isNotEmpty)];
    if (q.isNotEmpty) tries.add([...q, 'Улаанбаатар'].join(', '));
  }
  var i = 0;
  for (final q in tries) {
    if (_spotCache.containsKey(q)) {
      final c = _spotCache[q];
      if (c != null) return c;
      i++;
      continue;
    }
    final j = await _osm('https://nominatim.openstreetmap.org/search?format=jsonv2&limit=1&countrycodes=mn&accept-language=mn&q=${Uri.encodeQueryComponent(q)}');
    final a = j is List && j.isNotEmpty ? j.first as Map : null;
    final c = a == null ? null : (LatLng(double.parse('${a['lat']}'), double.parse('${a['lon']}')), addr.isEmpty || i > 0);
    _spotCache[q] = c;
    if (c != null) return c;
    i++;
  }
  return null;
}

/// where the phone is now; the message says why when it cannot
Future<LatLng> myPlace() async {
  if (!await Geolocator.isLocationServiceEnabled()) throw 'Энэ төхөөрөмж байршил тодорхойлж чадахгүй байна.';
  var p = await Geolocator.checkPermission();
  if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
  if (p == LocationPermission.denied || p == LocationPermission.deniedForever) {
    throw 'Байршлын зөвшөөрөл өгөөгүй байна. Утасныхаа тохиргооноос Zoomies-д байршил ашиглахыг зөвшөөрнө үү.';
  }
  try {
    final pos = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)));
    return LatLng(pos.latitude, pos.longitude);
  } catch (_) {
    throw 'Таны байршлыг тодорхойлж чадсангүй. Дахин оролдоно уу.';
  }
}

TileLayer osmTiles() => TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'mn.zoomies.zoomies', maxZoom: 19);

/// the map credit OpenStreetMap asks for, small in the bottom-left corner
Widget osmCredit() => Align(
      alignment: Alignment.bottomLeft,
      child: GestureDetector(
        onTap: () => openUrl('https://www.openstreetmap.org/copyright'),
        child: Container(
          margin: const EdgeInsets.all(6),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(color: Z.card.withValues(alpha: .85), borderRadius: BorderRadius.circular(6)),
          child: Text('© OpenStreetMap', style: Z.ui(size: 10, weight: FontWeight.w600, color: Z.muted)),
        ),
      ),
    );

class MapPin extends StatelessWidget {
  const MapPin({super.key, this.size = 42});
  final double size;
  @override
  Widget build(BuildContext context) => Ico('pin', size: size, color: Z.orange);
}

class _ZoomBtns extends StatelessWidget {
  const _ZoomBtns(this.c);
  final MapController c;
  @override
  Widget build(BuildContext context) => Positioned(
        right: 10, bottom: 10,
        child: Column(children: [
          for (final (i, d) in [('plus', 1.0), ('minus', -1.0)]) ...[
            Press(
              onTap: () => c.move(c.camera.center, (c.camera.zoom + d).clamp(3, 19)),
              child: Container(width: 38, height: 38, decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(12), boxShadow: Z.soft(.15)), alignment: Alignment.center, child: Ico(i, size: 18, color: Z.pine)),
            ),
            const SizedBox(height: 6),
          ],
        ]),
      );
}

/* ---------- the delivery spot: move the map so the pin sits on the door ---------- */
void openLoc({VoidCallback? back}) => openSheet('addr', (_) => _LocSheet(back: back), drag: false);

class _LocSheet extends StatefulWidget {
  const _LocSheet({this.back});
  final VoidCallback? back;
  @override
  State<_LocSheet> createState() => _LocSheetState();
}

class _LocSheetState extends State<_LocSheet> {
  final map = MapController();
  late final ta = TextEditingController(text: (st.user?.address.isNotEmpty ?? false) ? st.user!.address : st.coAddr);
  late final LatLng? had = st.user?.addrLat != null ? LatLng(st.user!.addrLat!, st.user!.addrLng!) : (st.coLat != null ? LatLng(st.coLat!, st.coLng!) : null);
  late LatLng? spot = had;
  late String hint = had != null ? 'Тэмдэглэсэн цэг. Өөрчлөх бол газрын зургийг хөдөлгөнө үү.' : 'Газрын зургийг хөдөлгөж, тэмдэглэгээг хаалган дээрээ тааруулна уу.';
  String lastAuto = '';
  Timer? timer;
  bool bad = false;
  int tries = 0;

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> lookup(LatLng p) async {
    setState(() => hint = 'Хаягийг хайж байна…');
    try {
      final a = await addrOf(p.latitude, p.longitude);
      if (!mounted) return;
      setState(() {
        hint = a.isNotEmpty ? a : 'Энэ цэгийн хаяг олдсонгүй. Хаягаа доор бичнэ үү.';
        if (a.isNotEmpty && (ta.text.trim().isEmpty || ta.text.trim() == lastAuto)) {
          ta.text = a;
          lastAuto = a;
          bad = false;
        }
      });
    } catch (_) {
      if (mounted) setState(() => hint = 'Цэг тэмдэглэгдлээ. Хаягаа доор бичнэ үү.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return SheetBody(title: 'Хүргүүлэх хаяг', children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: SizedBox(
          height: 260,
          child: Stack(children: [
            FlutterMap(
              mapController: map,
              options: MapOptions(
                initialCenter: had ?? ub,
                initialZoom: had != null ? 17 : 13,
                interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
                onPositionChanged: (cam, gesture) {
                  if (!gesture) return;
                  spot = cam.center;
                  timer?.cancel();
                  timer = Timer(const Duration(milliseconds: 700), () => lookup(cam.center));
                },
              ),
              children: [osmTiles(), osmCredit()],
            ),
            // the pin stays in the middle; the map moves under it
            const IgnorePointer(child: Center(child: Padding(padding: EdgeInsets.only(bottom: 40), child: MapPin()))),
            Positioned(
              left: 10, top: 10,
              child: Press(
                onTap: () async {
                  setState(() => hint = 'Таны байршлыг тодорхойлж байна…');
                  try {
                    final me = await myPlace();
                    spot = me;
                    map.move(me, 17);
                    await lookup(me);
                  } catch (e) {
                    if (mounted) setState(() => hint = '$e');
                  }
                },
                child: Container(
                  height: 38,
                  padding: const EdgeInsets.fromLTRB(10, 0, 14, 0),
                  decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(19), boxShadow: Z.soft(.15)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [Ico('nav', size: 16, color: Z.pine), const SizedBox(width: 6), Text('Миний байршил', style: Z.ui(size: 12.5, weight: FontWeight.w700, color: Z.pine))]),
                ),
              ),
            ),
            _ZoomBtns(map),
          ]),
        ),
      ),
      Padding(padding: const EdgeInsets.fromLTRB(4, 10, 4, 12), child: AnimatedSwitcher(duration: const Duration(milliseconds: 250), child: Text(hint, key: ValueKey(hint), style: Z.ui(size: 12.5, weight: FontWeight.w600, color: Z.muted, height: 1.45)))),
      ZField(key: ValueKey('l$tries'), label: 'Хаяг · байр, орц, давхар, тоот', controller: ta, hint: 'Дүүрэг, хороо, байр, орц, тоот', lines: 3, maxLength: 300, bad: bad, error: 'Хаягаа оруулна уу.', onChanged: (_) {
        if (bad) setState(() => bad = false);
      }),
      const SizedBox(height: 6),
      ZButton('Хадгалах', onTap: () {
        final v = ta.text.trim();
        if (v.length < 3) {
          setState(() {
            bad = true;
            tries++;
          });
          return;
        }
        double? r6(double? x) => x == null ? null : double.parse(x.toStringAsFixed(6));
        final lat = r6(spot?.latitude), lng = r6(spot?.longitude);
        if (st.user != null) {
          st.user!.address = v;
          if (spot != null) {
            st.user!
              ..addrLat = lat
              ..addrLng = lng;
          }
        }
        st.coAddr = v;
        if (spot != null) {
          st.coLat = lat;
          st.coLng = lng;
        }
        st.save();
        st.changed();
        toast('Хүргүүлэх хаяг хадгалагдлаа.');
        if (widget.back != null) {
          widget.back!();
        } else {
          closeSheet();
        }
      }),
    ]);
  }
}

/* ---------- a place on the map, with directions from here ---------- */
void openMap({required String title, String sub = '', double? lat, double? lng, String addr = '', String dist = '', VoidCallback? back, String call = ''}) =>
    openSheet('map', (_) => _MapSheet(title: title, sub: sub, lat: lat, lng: lng, addr: addr, dist: dist, back: back, call: call), drag: false);

class _MapSheet extends StatefulWidget {
  const _MapSheet({required this.title, this.sub = '', this.lat, this.lng, this.addr = '', this.dist = '', this.back, this.call = ''});
  final String title, sub, addr, dist, call;
  final double? lat, lng;
  final VoidCallback? back;
  @override
  State<_MapSheet> createState() => _MapSheetState();
}

class _MapSheetState extends State<_MapSheet> {
  final map = MapController();
  LatLng? p, me;
  bool exact = false, wide = false, loading = true, locating = false, routing = false;
  String hint = '', mode = 'car';
  List<LatLng>? line;
  Map? ro;
  int run = 0;

  @override
  void initState() {
    super.initState();
    _find();
  }

  Future<void> _find() async {
    if (widget.lat != null && widget.lng != null) {
      p = LatLng(widget.lat!, widget.lng!);
      exact = true;
    } else if (widget.addr.isNotEmpty || widget.dist.isNotEmpty) {
      try {
        final s = await findSpot(widget.addr, widget.dist);
        if (s != null) {
          p = s.$1;
          wide = s.$2;
        }
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      loading = false;
      hint = placeHint;
    });
  }

  String get placeHint => p == null
      ? 'Энэ газрын байршил газрын зураг дээр тэмдэглэгдээгүй байна. Дээрх хаягаар хайна уу.'
      : exact
          ? ''
          : wide
              ? 'Байршил тэмдэглээгүй тул дүүргийнх нь төвийг харуулж байна.'
              : 'Хаягаар нь тооцсон ойролцоо байршил.';

  Future<void> route() async {
    final n = ++run;
    setState(() => routing = true);
    Map? r;
    try {
      final base = mode == 'car' ? 'https://routing.openstreetmap.de/routed-car/route/v1/driving/' : 'https://routing.openstreetmap.de/routed-foot/route/v1/driving/';
      final j = await _osm('$base${me!.longitude.toStringAsFixed(6)},${me!.latitude.toStringAsFixed(6)};${p!.longitude.toStringAsFixed(6)},${p!.latitude.toStringAsFixed(6)}?overview=full&geometries=geojson');
      if (j is Map && j['code'] == 'Ok' && (j['routes'] as List).isNotEmpty) r = j['routes'][0] as Map;
    } catch (_) {}
    if (n != run || !mounted) return;
    final pts = r != null ? [for (final c in r['geometry']['coordinates'] as List) LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble())] : [me!, p!];
    setState(() {
      ro = r;
      line = pts;
      routing = false;
    });
    map.fitCamera(CameraFit.bounds(bounds: LatLngBounds.fromPoints([...pts, me!, p!]), padding: const EdgeInsets.all(36), maxZoom: 17));
  }

  @override
  Widget build(BuildContext context) {
    final far = exact ? '' : ' Очих газрын байршил ойролцоо тул зай, хугацаа ч ойролцоо.';
    return SheetBody(title: widget.title, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: SizedBox(
          height: 300,
          child: loading
              ? ColoredBox(color: Z.card, child: Center(child: Text('Газрын зураг ачаалж байна…', style: Z.ui(size: 13, color: Z.muted))))
              : Stack(children: [
                  FlutterMap(
                    mapController: map,
                    options: MapOptions(initialCenter: p ?? ub, initialZoom: p == null ? 12 : exact ? 17 : wide ? 13 : 16, interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate)),
                    children: [
                      osmTiles(),
                      if (line != null)
                        PolylineLayer(polylines: [
                          Polyline(points: line!, color: Colors.white.withValues(alpha: .9), strokeWidth: 9),
                          Polyline(points: line!, color: const Color(0xFF070F36), strokeWidth: 5, pattern: ro == null ? StrokePattern.dotted(spacingFactor: 2.5) : const StrokePattern.solid()),
                        ]),
                      MarkerLayer(markers: [
                        if (p != null) Marker(point: p!, width: 42, height: 42, alignment: Alignment.topCenter, child: const MapPin()),
                        if (me != null)
                          Marker(
                            point: me!, width: 22, height: 22,
                            child: Tooltip(message: 'Та энд байна', child: Container(decoration: BoxDecoration(color: const Color(0xFF070F36), shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3), boxShadow: Z.soft(.2)))),
                          ),
                      ]),
                      osmCredit(),
                    ],
                  ),
                  _ZoomBtns(map),
                ]),
        ),
      ),
      if (me != null && p != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Seg(items: const [('car', 'Машинаар'), ('foot', 'Явганаар')], value: mode, onChanged: (m) {
              if (m == mode) return;
              setState(() => mode = m);
              route();
            }),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(18)),
              child: routing && line == null
                  ? Text('Зам тооцоолж байна…', style: Z.ui(size: 13, color: Z.muted))
                  : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Text(ro != null ? fmtDist((ro!['distance'] as num).toDouble()) : fmtDist(crowM(me!.latitude, me!.longitude, p!.latitude, p!.longitude)), style: Z.ui(size: 22, weight: FontWeight.w800, color: Z.pine)),
                        const SizedBox(width: 10),
                        if (ro != null) ...[Ico(mode == 'car' ? 'car' : 'walk', size: 16, color: Z.muted), const SizedBox(width: 4)],
                        Expanded(child: Text(ro != null ? 'ойролцоогоор ${fmtDur((ro!['duration'] as num).toDouble())}' : 'шулуун зай', style: Z.ui(size: 13.5, weight: FontWeight.w700, color: Z.muted))),
                      ]),
                      const SizedBox(height: 4),
                      Text(ro != null ? '${mode == 'car' ? 'Замын түгжрэлийг тооцоогүй.' : 'Явган хүний замаар.'}$far' : 'Замыг одоо тооцоолж чадсангүй. Интернэтээ шалгаад дахин оролдоно уу.$far', style: Z.ui(size: 11.5, color: Z.muted, height: 1.4)),
                    ]),
            ),
          ]),
        ),
      if (widget.sub.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Ico('pin', size: 16, color: Z.muted), const SizedBox(width: 6), Expanded(child: Text(widget.sub, style: Z.ui(size: 13, weight: FontWeight.w600, color: Z.muted, height: 1.4)))]),
        ),
      if (hint.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(4, 10, 4, 0), child: Text(hint, style: Z.ui(size: 12.5, weight: FontWeight.w600, color: Z.muted, height: 1.45))),
      const SizedBox(height: 14),
      Wrap(spacing: 10, runSpacing: 10, children: [
        if (widget.back != null) SizedBox(width: 130, child: ZButton('← Буцах', kind: BtnKind.ghost, onTap: widget.back)),
        if (widget.call.isNotEmpty) SizedBox(width: 130, child: ZButton('Залгах', icon: 'phone', kind: BtnKind.ghost, onTap: () => openUrl(widget.call))),
        if (p != null && me == null)
          SizedBox(
            width: 170,
            child: ZButton(locating ? 'Байршлыг тодорхойлж байна…' : 'Чиглэл', icon: locating ? null : 'nav', kind: BtnKind.book, busy: locating, onTap: () async {
              setState(() => locating = true);
              try {
                final m = await myPlace();
                if (!mounted) return;
                setState(() {
                  me = m;
                  locating = false;
                  hint = placeHint;
                  // a short trip is a walk, a longer one a drive
                  mode = crowM(m.latitude, m.longitude, p!.latitude, p!.longitude) < 1500 ? 'foot' : 'car';
                });
                await route();
              } catch (e) {
                if (mounted) {
                  setState(() {
                    locating = false;
                    hint = '$e';
                  });
                }
              }
            }),
          ),
      ]),
      if (p != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Center(
            child: TextLink('', bold: 'OpenStreetMap-д томоор нээх ↗', onTap: () => openUrl('https://www.openstreetmap.org/?mlat=${p!.latitude.toStringAsFixed(6)}&mlon=${p!.longitude.toStringAsFixed(6)}#map=${exact ? 18 : 16}/${p!.latitude.toStringAsFixed(5)}/${p!.longitude.toStringAsFixed(5)}')),
          ),
        ),
    ]);
  }
}

/* ---------- a place's exact spot (clinic or shelter): the map moves under the pin ---------- */
class SpotMap extends StatefulWidget {
  const SpotMap({super.key, this.at, required this.onPick});
  final LatLng? at;

  /// the chosen spot and its address (empty when it could not be found)
  final void Function(LatLng spot, String addr) onPick;
  @override
  State<SpotMap> createState() => _SpotMapState();
}

class _SpotMapState extends State<SpotMap> {
  final map = MapController();
  Timer? timer;
  late String hint = widget.at != null ? 'Тэмдэглэсэн цэг. Өөрчлөх бол газрын зургийг хөдөлгөнө үү.' : 'Газрын зургийг хөдөлгөж, тэмдэглэгээг хаалган дээрээ тааруулна уу.';

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> pick(LatLng p) async {
    final spot = LatLng(double.parse(p.latitude.toStringAsFixed(6)), double.parse(p.longitude.toStringAsFixed(6)));
    widget.onPick(spot, '');
    try {
      final a = await addrOf(spot.latitude, spot.longitude);
      if (!mounted) return;
      if (a.isNotEmpty) widget.onPick(spot, a);
      setState(() => hint = a.isNotEmpty ? a : 'Цэг тэмдэглэгдлээ.');
    } catch (_) {
      if (mounted) setState(() => hint = 'Цэг тэмдэглэгдлээ.');
    }
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: SizedBox(
            height: 220,
            child: Stack(children: [
              FlutterMap(
                mapController: map,
                options: MapOptions(
                  initialCenter: widget.at ?? ub,
                  initialZoom: widget.at != null ? 17 : 12,
                  // one finger scrolls the page's form everywhere else, so the wheel does not zoom here
                  interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate & ~InteractiveFlag.scrollWheelZoom),
                  onPositionChanged: (cam, gesture) {
                    if (!gesture) return;
                    timer?.cancel();
                    timer = Timer(const Duration(milliseconds: 700), () => pick(cam.center));
                  },
                ),
                children: [osmTiles(), osmCredit()],
              ),
              const IgnorePointer(child: Center(child: Padding(padding: EdgeInsets.only(bottom: 40), child: MapPin()))),
              Positioned(
                left: 10, top: 10,
                child: Press(
                  onTap: () async {
                    setState(() => hint = 'Байршлыг тодорхойлж байна…');
                    try {
                      final me = await myPlace();
                      map.move(me, 17);
                      await pick(me);
                    } catch (e) {
                      if (mounted) setState(() => hint = '$e');
                    }
                  },
                  child: Container(
                    height: 38,
                    padding: const EdgeInsets.fromLTRB(10, 0, 14, 0),
                    decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(19), boxShadow: Z.soft(.15)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [Ico('nav', size: 16, color: Z.pine), const SizedBox(width: 6), Text('Би энд байна', style: Z.ui(size: 12.5, weight: FontWeight.w700, color: Z.pine))]),
                  ),
                ),
              ),
              _ZoomBtns(map),
            ]),
          ),
        ),
        Padding(padding: const EdgeInsets.fromLTRB(4, 8, 4, 12), child: Text(hint, style: Z.ui(size: 12.5, weight: FontWeight.w600, color: Z.muted, height: 1.45))),
      ]);
}
