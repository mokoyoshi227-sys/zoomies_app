import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../icons.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../week.dart';
import '../widgets/common.dart';
import '../widgets/hold_button.dart';
import '../widgets/schedule.dart';
import 'account.dart' show openProfile;
import 'adopt.dart' show openShelter;
import 'complaints.dart' show ComplaintsRow;
import 'home.dart' show pickPhoto;
import 'map.dart';
import 'vets.dart' show openClinic;

/* "Миний байгууллага": a clinic or a shelter applies here, waits for the admin, then runs its own page:
   bookings or adoption requests, vets or animals, and its details. The database (supabase/orgs.sql) decides
   what may be changed; the admin panel shows and edits the same rows. */

String _s(Object? v) => (v ?? '').toString();
String _err(Object e) => RegExp('network|fetch|socket|failed host', caseSensitive: false).hasMatch('$e') ? 'Интернэт холболтоо шалгаад дахин оролдоно уу.' : 'Хадгалж чадсангүй. Дахин оролдоно уу.';

class OrgScreen extends StatefulWidget {
  const OrgScreen({super.key});
  @override
  State<OrgScreen> createState() => _OrgScreenState();
}

class _OrgScreenState extends State<OrgScreen> {
  String tab = 'in';
  bool failed = false, editing = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      await st.loadOrg();
      if (st.hasComplaints) await st.loadComplaints();
      if (mounted && failed) setState(() => failed = false);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: st, builder: (context, _) => _page(context));

  Widget _page(BuildContext context) {
    if (st.screen == 'org') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && st.screen == 'org') st.orgSaw();
      });
    }
    final pad = MediaQuery.paddingOf(context), kb = MediaQuery.viewInsetsOf(context).bottom;
    final o = st.org, place = st.orgPlace;
    final name = _s(place?['name'] ?? o?['name']);
    final list = <Widget>[
      Row(children: [
        if (st.pets.isNotEmpty) ...[CircleBtn(icon: 'back', label: 'Буцах', onTap: () => st.go('home', back: true)), const SizedBox(width: 12)],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Миний байгууллага', style: Z.ui(size: 13, weight: FontWeight.w600, color: Z.muted)),
            Text(name.isEmpty ? 'Бүртгүүлэх' : name, maxLines: 2, overflow: TextOverflow.ellipsis, style: Z.ui(size: 24, weight: FontWeight.w800, color: Z.pine, spacing: -.8, height: 1.15)),
          ]),
        ),
        const SizedBox(width: 10),
        const DarkBtn(size: 46),
        const SizedBox(width: 6),
        CircleBtn(icon: 'user', label: 'Профайл', onTap: openProfile),
      ]),
      const SizedBox(height: 18),
      ..._body(o, place),
      if (st.pets.isEmpty && !editing) ...[
        const SizedBox(height: 22),
        Center(child: TextLink('Тэжээвэр амьтантай юу? ', bold: 'Хэрэглэгчийн хэсэг рүү', onTap: () {
          st.editPets = false;
          st.openPets();
        })),
      ],
    ];
    return ColoredBox(
      color: Z.mint,
      child: RefreshIndicator(
        color: Z.pine,
        onRefresh: load,
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, pad.top + 16, 16, 30 + pad.bottom + kb),
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          children: [for (final w in list) Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: SizedBox(width: double.infinity, child: w)))],
        ),
      ),
    );
  }

  List<Widget> _body(Map<String, dynamic>? o, Map<String, dynamic>? place) {
    if (!st.orgLoaded) {
      if (failed) {
        return [
          const EmptyNote(icon: 'alert', title: 'Мэдээлэл ачаалагдсангүй', text: 'Интернэт холболтоо шалгаад дахин оролдоно уу.'),
          const SizedBox(height: 12),
          ZButton('Дахин оролдох', onTap: load),
        ];
      }
      if (!st.hasOrgs) return const [EmptyNote(icon: 'clinic', title: 'Удахгүй нээгдэнэ', text: 'Байгууллагын хэсгийг сервер дээр бэлдэж байна. Дараа дахин орж үзээрэй.')];
      return [Padding(padding: const EdgeInsets.all(60), child: Center(child: Spinner(color: Z.pine, size: 28)))];
    }
    if (o == null) {
      return [
        const _Info(icon: 'clinic', title: 'Байгууллагаа бүртгүүлэх', text: 'Мэдээллээ илгээсний дараа админ шалгаж баталгаажуулна. Батлагдмагц хуудас тань апп дээр гарч, та бүх мэдээллээ эндээс өөрөө засна.'),
        const SizedBox(height: 14),
        _ApplyForm(key: const ValueKey('new'), onSent: () {}),
      ];
    }
    switch (st.orgStatus) {
      case 'pending':
      case 'declined':
        final no = st.orgStatus == 'declined';
        return [
          no
              ? _Info(icon: 'alert', bad: true, title: 'Хүсэлт буцаагдсан', text: _s(o['note']).isEmpty ? 'Мэдээллээ шалгаж засаад дахин илгээнэ үү.' : '${_s(o['note'])}\n\nМэдээллээ засаад дахин илгээнэ үү.')
              : const _Info(icon: 'clock', title: 'Баталгаажуулалт хүлээгдэж байна', text: 'Хүсэлтийг тань хүлээн авлаа. Админ шалгаж баталгаажуулмагц танд мэдэгдэнэ.'),
          const SizedBox(height: 14),
          _PhotoRow(url: _s(o['photo']), hint: 'Лого эсвэл байгууллагын зураг', onChanged: (url) async {
            final old = o['photo'];
            await sb.rpc('org_set_photo', params: {'p_photo': url});
            st.orgDropPhoto(old);
            await st.loadOrg();
          }),
          const SizedBox(height: 14),
          if (no || editing)
            _ApplyForm(key: ValueKey('edit${o['id']}'), from: o, onSent: () => setState(() => editing = false))
          else ...[
            _Facts([
              ('Төрөл', st.isClinicOrg ? 'Малын эмнэлэг' : 'Асрамжийн газар'),
              ('Регистр', _s(o['reg_no'])),
              ('Утас', _s(o['phone'])),
              ('Хариуцсан хүн', _s(o['contact'])),
              ('Хаяг', [_s(o['district']), _s(o['address'])].where((x) => x.isNotEmpty).join(', ')),
              ('Тайлбар', _s(o['description'])),
            ]),
            const SizedBox(height: 12),
            ZButton('Мэдээллээ засах', icon: 'edit', kind: BtnKind.ghost, onTap: () => setState(() => editing = true)),
          ],
        ];
      case 'blocked':
        return [
          _Info(icon: 'alert', bad: true, title: 'Хуудсыг түр хаасан байна', text: '${_s(o['note']).isEmpty ? '' : '${_s(o['note'])}\n\n'}Асуух зүйл байвал zoomiesapp55@gmail.com хаягаар холбогдоно уу.'),
        ];
    }
    if (place == null) {
      return const [_Info(icon: 'alert', bad: true, title: 'Хуудас олдсонгүй', text: 'Байгууллагын хуудас устгагдсан байна. zoomiesapp55@gmail.com хаягаар холбогдоно уу.')];
    }
    final clinic = st.isClinicOrg, live = place['active'] == true;
    final waiting = st.orgWaiting;
    return [
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(24)),
        child: Row(children: [
          _Thumb(_s(place['photo']), clinic ? 'clinic' : 'home', size: 64),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(live ? 'Апп дээр харагдаж байна' : 'Апп дээр түр нуугдсан', style: Z.ui(size: 14.5, weight: FontWeight.w800, color: Z.pine)),
              const SizedBox(height: 2),
              Text(live ? 'Хадгалсан өөрчлөлт шууд гарна.' : 'Админ хуудсыг түр нуусан байна.', style: Z.ui(size: 12.5, color: Z.muted, height: 1.35)),
              if (live) _link('Хуудсаа харах', () => clinic ? openClinic(_s(place['id'])) : openShelter(_s(place['id']))),
            ]),
          ),
        ]),
      ),
      if (clinic && st.clinicComplaints.isNotEmpty) ...[const SizedBox(height: 10), const ComplaintsRow(clinic: true)],
      const SizedBox(height: 14),
      Seg(
        items: [('in', '${clinic ? 'Захиалга' : 'Хүсэлт'}${waiting > 0 ? ' · $waiting' : ''}'), ('list', clinic ? 'Эмч нар' : 'Амьтад'), ('info', 'Мэдээлэл')],
        value: tab,
        onChanged: (v) => setState(() => tab = v),
      ),
      const SizedBox(height: 16),
      ...switch (tab) {
        'list' => clinic ? _vets() : _animals(),
        'info' => [_PlaceForm(key: ValueKey('place${place['id']}'), place: place, clinic: clinic)],
        _ => clinic ? _bookings() : _requests(),
      },
    ];
  }

  /* ---------- a clinic's bookings ---------- */
  List<Widget> _bookings() {
    final t = todayStr();
    bool past(Map a) => _s(a['day']).compareTo(t) < 0;
    final ask = st.orgAppts.where((a) => a['status'] == 'requested' && !past(a)).toList();
    final ok = st.orgAppts.where((a) => a['status'] == 'confirmed').toList();
    final old = st.orgAppts.where((a) => !ask.contains(a) && !ok.contains(a)).toList().reversed.take(20).toList();
    final blocks = st.orgBlocks;
    return [
      if (blocks != null) ...[
        ZButton('Цаг хаах', icon: 'lock', onTap: () => openSheet('orgblock', (_) => const _BlockSheet())),
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 16),
          child: Text('Утсаар авсан цаг, завсарлага, эмчийн чөлөөг энд бүртгэвэл хэрэглэгч тэр цагийг сонгох боломжгүй болно.', textAlign: TextAlign.center, style: Z.ui(size: 12.5, color: Z.muted, height: 1.4)),
        ),
        if (blocks.isNotEmpty) ...[const Lbl('Хаасан цаг', top: 0), for (final b in blocks) _BlockCard(b, key: ValueKey(b['id'])), const SizedBox(height: 14)],
      ],
      if (ask.isEmpty && ok.isEmpty && old.isEmpty) const EmptyNote(icon: 'cal', title: 'Цаг захиалга алга', text: 'Хэрэглэгч таны эмнэлэгт цаг захиалахад энд гарч ирнэ.'),
      if (ask.isNotEmpty) ...[const Lbl('Хариу хүлээж буй', top: 0), for (final a in ask) _ApptCard(a, key: ValueKey(a['id']))],
      if (ok.isNotEmpty) ...[Lbl('Баталгаажсан', top: ask.isEmpty ? 0 : 14), for (final a in ok) _ApptCard(a, key: ValueKey(a['id']))],
      if (old.isNotEmpty) ...[Lbl('Өмнөх', top: ask.isEmpty && ok.isEmpty ? 0 : 14), for (final a in old) _ApptCard(a, key: ValueKey(a['id']))],
    ];
  }

  /* ---------- a shelter's adoption requests ---------- */
  List<Widget> _requests() {
    final open = st.orgReqs.where((r) => r['status'] == 'new' || r['status'] == 'contacted').toList();
    final old = st.orgReqs.where((r) => !open.contains(r)).take(20).toList();
    if (open.isEmpty && old.isEmpty) return const [EmptyNote(icon: 'heart', title: 'Үрчлэх хүсэлт алга', text: 'Хэрэглэгч таны амьтныг үрчлэх хүсэлт илгээхэд энд гарч ирнэ.')];
    return [
      if (open.isNotEmpty) ...[const Lbl('Хариу хүлээж буй', top: 0), for (final r in open) _ReqCard(r, key: ValueKey(r['id']))],
      if (old.isNotEmpty) ...[Lbl('Өмнөх', top: open.isEmpty ? 0 : 14), for (final r in old) _ReqCard(r, key: ValueKey(r['id']))],
    ];
  }

  List<Widget> _vets() => [
        ZButton('Эмч нэмэх', icon: 'plus', onTap: () => _openVet(null)),
        const SizedBox(height: 12),
        if (st.orgVets.isEmpty) const EmptyNote(icon: 'steth', title: 'Эмч нэмээгүй байна', text: 'Эмч нараа нэмбэл хэрэглэгч тухайн эмчид цаг захиалах боломжтой болно.'),
        for (final v in st.orgVets) _Item(photo: _s(v['photo']), icon: 'steth', title: _s(v['name']), sub: _s(v['specialty']), hidden: v['active'] != true, onTap: () => _openVet(v)),
      ];

  List<Widget> _animals() => [
        ZButton('Амьтан нэмэх', icon: 'plus', onTap: () => _openAnimal(null)),
        const SizedBox(height: 12),
        if (st.orgPets.isEmpty) const EmptyNote(icon: 'paw', title: 'Амьтан нэмээгүй байна', text: 'Шинэ эзэн хайж буй амьтдаа энд нэмээрэй.'),
        for (final a in st.orgPets)
          _Item(
            photo: _s(a['photo']), icon: 'paw', title: _s(a['name']),
            sub: [st.petBy(_s(a['kind'])).n, _s(a['age']), _adStatus[a['status']] ?? ''].where((x) => x.isNotEmpty).join(' · '),
            hidden: a['active'] != true, onTap: () => _openAnimal(a),
          ),
      ];
}

const _adStatus = {'available': 'Үрчлүүлэхэд бэлэн', 'reserved': 'Захиалгатай', 'adopted': 'Үрчлэгдсэн'};

/* ---------- small pieces ---------- */
// navy text would vanish on the dark card
Widget _pill(String t, int c) => StatusPill(t, Z.dark && c == 0xFF070F36 ? 0xFFBEF0FF : c);

/// a text link that starts at the edge of the text above it
Widget _link(String t, VoidCallback onTap, {Color? color}) => Transform.translate(offset: const Offset(-6, 0), child: TextLink('', bold: t, color: color, onTap: onTap));
class _Info extends StatelessWidget {
  const _Info({required this.icon, required this.title, required this.text, this.bad = false});
  final String icon, title, text;
  final bool bad;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(24)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 46, height: 46,
            decoration: BoxDecoration(color: bad ? Z.danger.withValues(alpha: .12) : Z.limeSoft, borderRadius: BorderRadius.circular(15)),
            alignment: Alignment.center,
            child: Ico(icon, size: 24, color: bad ? Z.danger : Z.pine),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: Z.ui(size: 16, weight: FontWeight.w800, color: Z.pine)),
              const SizedBox(height: 4),
              Text(text, style: Z.ui(size: 13.5, color: Z.muted, height: 1.45)),
            ]),
          ),
        ]),
      );
}

class _Facts extends StatelessWidget {
  const _Facts(this.rows);
  final List<(String, String)> rows;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
        decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(24)),
        child: Column(children: [
          for (final (k, v) in rows)
            if (v.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 116, child: Text(k, style: Z.ui(size: 13, color: Z.muted))),
                  Expanded(child: Text(v, style: Z.ui(size: 13.5, weight: FontWeight.w700, color: Z.pine, height: 1.4))),
                ]),
              ),
        ]),
      );
}

class _Thumb extends StatelessWidget {
  const _Thumb(this.url, this.icon, {this.size = 56});
  final String url, icon;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size, height: size,
        decoration: BoxDecoration(color: Z.limeSoft, borderRadius: BorderRadius.circular(size * .3)),
        clipBehavior: Clip.antiAlias,
        alignment: Alignment.center,
        child: url.isEmpty ? Ico(icon, size: size * .45, color: Z.pine) : SizedBox.expand(child: netOrData(webUrlOf(url), fallback: Center(child: Ico(icon, size: size * .45, color: Z.pine)))),
      );
}

/// only pictures from the web or just picked; anything else falls back to the icon
String webUrlOf(String u) => u.startsWith('https://') || u.startsWith('data:') ? u : '';

class _Item extends StatelessWidget {
  const _Item({required this.photo, required this.icon, required this.title, required this.sub, required this.hidden, required this.onTap});
  final String photo, icon, title, sub;
  final bool hidden;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Press(
          onTap: onTap,
          scale: .98,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(22)),
            child: Row(children: [
              Opacity(opacity: hidden ? .5 : 1, child: _Thumb(photo, icon)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 15, weight: FontWeight.w700, color: Z.pine)),
                  if (sub.isNotEmpty) Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: Z.ui(size: 12.5, color: Z.muted)),
                  if (hidden) Text('Апп дээр нуусан', style: Z.ui(size: 12, weight: FontWeight.w700, color: Z.danger)),
                ]),
              ),
              Ico('edit', size: 18, color: Z.muted),
              const SizedBox(width: 6),
            ]),
          ),
        ),
      );
}

/// a photo with its own upload: the new one is saved at once through [onChanged]
class _PhotoRow extends StatefulWidget {
  const _PhotoRow({required this.url, required this.hint, required this.onChanged});
  final String url, hint;
  final Future<void> Function(String? url) onChanged;
  @override
  State<_PhotoRow> createState() => _PhotoRowState();
}

class _PhotoRowState extends State<_PhotoRow> {
  bool busy = false;
  Future<void> run(Future<String?> Function() next) async {
    setState(() => busy = true);
    try {
      await widget.onChanged(await next());
    } catch (e) {
      toast(_err(e));
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(24)),
        child: Row(children: [
          _Thumb(widget.url, 'image', size: 72),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.hint, style: Z.ui(size: 13, color: Z.muted, height: 1.35)),
              const SizedBox(height: 4),
              if (busy)
                Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Spinner(color: Z.pine, size: 20))
              else
                Wrap(spacing: 14, children: [
                  _link(widget.url.isEmpty ? 'Зураг нэмэх' : 'Зураг солих', () async {
                    final src = await pickPhoto(max: 1200);
                    if (src != null) run(() => st.orgUpload(src));
                  }),
                  if (widget.url.isNotEmpty) _link('Устгах', () => run(() async => null), color: Z.danger),
                ]),
            ]),
          ),
        ]),
      );
}

/// back to the first field of a long form, where the marked ones start
void _toTop(BuildContext c) => Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 350), curve: Z.ease);

/* ---------- the application ---------- */
class _ApplyForm extends StatefulWidget {
  const _ApplyForm({super.key, this.from, required this.onSent});
  final Map<String, dynamic>? from;
  final VoidCallback onSent;
  @override
  State<_ApplyForm> createState() => _ApplyFormState();
}

class _ApplyFormState extends State<_ApplyForm> {
  late final f = widget.from ?? const <String, dynamic>{};
  late String kind = f['kind'] == 'shelter' ? 'shelter' : 'clinic';
  late final name = TextEditingController(text: _s(f['name'])),
      reg = TextEditingController(text: _s(f['reg_no'])),
      phone = TextEditingController(text: f.isEmpty ? fmtPhone(st.user?.phone ?? '') : _s(f['phone'])),
      contact = TextEditingController(text: f.isEmpty ? (st.user?.name ?? '') : _s(f['contact'])),
      district = TextEditingController(text: _s(f['district'])),
      address = TextEditingController(text: _s(f['address'])),
      about = TextEditingController(text: _s(f['description']));
  late LatLng? spot = f['lat'] != null && f['lng'] != null ? LatLng((f['lat'] as num).toDouble(), (f['lng'] as num).toDouble()) : null;
  String lastAuto = '';
  final bad = <String>{};
  int tries = 0;
  bool busy = false;

  @override
  void dispose() {
    for (final c in [name, reg, phone, contact, district, address, about]) {
      c.dispose();
    }
    super.dispose();
  }

  void ok(String k) {
    if (bad.contains(k)) setState(() => bad.remove(k));
  }

  Future<void> send() async {
    final r = reg.text.trim();
    setState(() {
      tries++;
      bad
        ..clear()
        ..addAll([
          if (name.text.trim().length < 2) 'name',
          if (!(kind == 'shelter' && r.isEmpty) && !RegExp(r'^\d{7}$').hasMatch(r)) 'reg',
          if (!phoneOk(phone.text)) 'phone',
          if (contact.text.trim().length < 2) 'contact',
          if (address.text.trim().length < 3) 'address',
        ]);
    });
    if (bad.isNotEmpty) {
      toast('Улаанаар тэмдэглэсэн хэсгийг засна уу.');
      _toTop(context);
      return;
    }
    setState(() => busy = true);
    try {
      await sb.rpc('org_apply', params: {
        'p_kind': kind, 'p_name': name.text.trim(), 'p_reg_no': r, 'p_phone': phone.text.trim(), 'p_contact': contact.text.trim(),
        'p_district': district.text.trim(), 'p_address': address.text.trim(), 'p_description': about.text.trim(), 'p_lat': spot?.latitude, 'p_lng': spot?.longitude,
      });
      await st.loadOrg();
      toast('Хүсэлт илгээгдлээ. Админ шалгаад танд мэдэгдэнэ.');
      widget.onSent();
    } catch (e) {
      toast('$e'.contains('already decided') ? 'Хүсэлтийн төлөв өөрчлөгдсөн байна. Доош татаж шинэчилнэ үү.' : _err(e));
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Seg(items: const [('clinic', 'Малын эмнэлэг'), ('shelter', 'Асрамжийн газар')], value: kind, onChanged: (v) => setState(() => kind = v)),
        const SizedBox(height: 16),
        ZField(key: ValueKey('n$tries'), label: 'Байгууллагын нэр', controller: name, hint: kind == 'clinic' ? 'Энэрэл амьтны эмнэлэг' : 'Найдвар асрамжийн газар', maxLength: 80, bad: bad.contains('name'), error: 'Байгууллагынхаа нэрийг оруулна уу.', onChanged: (_) => ok('name')),
        ZField(
          key: ValueKey('r$tries'), label: 'Байгууллагын регистр${kind == 'shelter' ? ' (байвал)' : ''}', controller: reg, hint: '1234567', keyboard: TextInputType.number, maxLength: 7,
          bad: bad.contains('reg'), error: 'Байгууллагын 7 оронтой регистрийг оруулна уу. Иргэний регистр бичихгүй.', onChanged: (_) => ok('reg'),
        ),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: ZField(key: ValueKey('p$tries'), label: 'Утас', controller: phone, hint: '7711 2233', keyboard: TextInputType.number, maxLength: 9, formatters: [PhoneFormatter()], bad: bad.contains('phone'), error: '8 оронтой дугаар.', onChanged: (_) => ok('phone'))),
          const SizedBox(width: 10),
          Expanded(child: ZField(key: ValueKey('c$tries'), label: 'Хариуцсан хүн', controller: contact, hint: 'Болормаа', maxLength: 60, bad: bad.contains('contact'), error: 'Нэрээ оруулна уу.', onChanged: (_) => ok('contact'))),
        ]),
        ZField(label: 'Дүүрэг', controller: district, hint: 'Баянзүрх дүүрэг', maxLength: 60),
        ZField(key: ValueKey('a$tries'), label: 'Хаяг', controller: address, hint: 'Хороо, гудамж, байр', maxLength: 200, lines: 2, bad: bad.contains('address'), error: 'Хаягаа оруулна уу.', onChanged: (_) => ok('address')),
        _spotLabel(),
        SpotMap(at: spot, onPick: (p, a) {
          spot = p;
          if (a.isNotEmpty && (address.text.trim().isEmpty || address.text == lastAuto)) {
            address.text = lastAuto = a.length > 200 ? a.substring(0, 200) : a;
            ok('address');
          }
        }),
        ZField(label: 'Танилцуулга', controller: about, hint: 'Ямар үйлчилгээтэй вэ? Юугаараа онцлог вэ?', maxLength: 800, lines: 4),
        const SizedBox(height: 4),
        ZButton(widget.from == null ? 'Хүсэлт илгээх' : 'Засаад илгээх', busy: busy, onTap: send),
        if (widget.from != null && st.orgStatus == 'pending') ...[const SizedBox(height: 10), ZButton('Болих', kind: BtnKind.ghost, onTap: widget.onSent)],
      ]);
}

Widget _spotLabel() => Padding(padding: const EdgeInsets.only(left: 2, bottom: 6), child: Text('Газрын зураг дээрх байршил', style: Z.ui(size: 12, weight: FontWeight.w700, color: Z.muted)));

/* ---------- the page's own details ---------- */
class _PlaceForm extends StatefulWidget {
  const _PlaceForm({super.key, required this.place, required this.clinic});
  final Map<String, dynamic> place;
  final bool clinic;
  @override
  State<_PlaceForm> createState() => _PlaceFormState();
}

class _PlaceFormState extends State<_PlaceForm> {
  final name = TextEditingController(), phone = TextEditingController(), district = TextEditingController(), address = TextEditingController(), about = TextEditingController(), hours = TextEditingController(), services = TextEditingController();
  LatLng? spot;
  bool booking = true, dirty = false, busy = false;
  String open = '09:00', close = '18:00', wheel = '';
  int slot = 30, tries = 0;
  Week? week; // null = not set yet
  bool get hasWeek => widget.place.containsKey('week'); // schedule.sql has been run
  final bad = <String>{};

  @override
  void initState() {
    super.initState();
    fill();
  }

  @override
  void didUpdateWidget(_PlaceForm old) {
    super.didUpdateWidget(old);
    // the admin saved the same page: show it, unless something here is half-typed
    if (!dirty && !busy && old.place['updated_at'] != widget.place['updated_at']) fill();
  }

  void fill() {
    final p = widget.place;
    name.text = _s(p['name']);
    phone.text = _s(p['phone']);
    district.text = _s(p['district']);
    address.text = _s(p['address']);
    about.text = _s(p['description']);
    hours.text = _s(p['hours']);
    services.text = p['services'] is List ? (p['services'] as List).join(', ') : '';
    spot = p['lat'] != null && p['lng'] != null ? LatLng((p['lat'] as num).toDouble(), (p['lng'] as num).toDouble()) : null;
    booking = p['booking'] != false;
    open = hm(p['open_time']).isEmpty ? '09:00' : hm(p['open_time']);
    close = hm(p['close_time']).isEmpty ? '18:00' : hm(p['close_time']);
    slot = (p['slot_minutes'] as num?)?.toInt() ?? 30;
    week = weekOf(p);
  }

  @override
  void dispose() {
    for (final c in [name, phone, district, address, about, hours, services]) {
      c.dispose();
    }
    super.dispose();
  }

  void touch([String k = '']) => setState(() {
        dirty = true;
        bad.remove(k);
      });

  Future<void> put(Map<String, dynamic> row) async {
    final r = await sb.from(widget.clinic ? 'clinics' : 'shelters').update(row).eq('id', widget.place['id']).select();
    if (r.isEmpty) throw Exception('not allowed');
  }

  Future<void> save() async {
    setState(() {
      tries++;
      bad
        ..clear()
        ..addAll([
          if (name.text.trim().isEmpty) 'name',
          if (widget.clinic && booking && !hasWeek && close.compareTo(open) <= 0) 'close',
          if (week != null && (week!.nonNulls.isEmpty || week!.nonNulls.any((d) => d.$1.compareTo(d.$2) >= 0))) 'week',
        ]);
    });
    if (bad.isNotEmpty) {
      if (bad.contains('name')) _toTop(context);
      toast(bad.contains('name') || bad.contains('close') ? 'Улаанаар тэмдэглэсэн хэсгийг засна уу.' : week!.nonNulls.isEmpty ? 'Дор хаяж нэг ажлын өдөр сонгоно уу.' : 'Хаах цаг нээх цагаас хойш байх ёстой.');
      return;
    }
    setState(() => busy = true);
    String? t(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    try {
      await put({
        'name': name.text.trim(), 'phone': t(phone), 'district': t(district), 'address': t(address), 'description': about.text.trim(), 'lat': spot?.latitude, 'lng': spot?.longitude,
        if (week != null) 'week': weekJson(week!),
        if (widget.clinic) ...{
          if (week == null) 'hours': t(hours), 'services': services.text.split(RegExp(r'[,\n]')).map((x) => x.trim()).where((x) => x.isNotEmpty).take(20).toList(),
          'booking': booking, if (week == null) ...{'open_time': open, 'close_time': close}, 'slot_minutes': slot,
        },
      });
      dirty = false;
      await Future.wait([st.loadOrg(), st.refreshCatalog()]);
      final out = widget.clinic ? _outside(widget.place) : 0;
      toast(out == 0 ? 'Хадгаллаа. Апп дээр шинэчлэгдлээ.' : 'Хадгаллаа. Өмнө авсан $out захиалга шинэ хуваариас гадуур байна, шалгаарай.');
    } catch (e) {
      toast(_err(e));
    }
    if (mounted) setState(() => busy = false);
  }

  /// bookings still to come that fall outside the working hours: they stay, and the clinic is told
  int _outside(Map c) => st.orgAppts.where((a) {
        final d = _s(a['day']), t = hm(a['at']);
        if (!const ['requested', 'confirmed'].contains(a['status']) || d.compareTo(todayStr()) < 0) return false;
        final p = parts(d), h = hoursOn(st.orgPlace ?? c, DateTime(p[0], p[1], p[2]).weekday);
        return h == null || t.compareTo(h.$1) < 0 || plusMin(t, (a['minutes'] as num?)?.toInt() ?? 0).compareTo(h.$2) > 0;
      }).length;

  /// the working days: how it stands until they are set, then the seven days
  List<Widget> _week() {
    final w = week;
    return [
      Padding(padding: const EdgeInsets.only(left: 2, bottom: 6), child: Text('Ажлын өдөр, цаг', style: Z.ui(size: 12, weight: FontWeight.w700, color: Z.muted))),
      if (w == null)
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(24)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(widget.clinic ? 'Одоогоор өдөр бүр $open–$close цаг авч байна. Амардаг өдөр, өдөр бүрийн цагаа тохируулаарай.' : 'Аль өдөр, хэдээс хэдэн цагт ажилладгаа тохируулаарай. Хуудсан дээр тань харагдана.', style: Z.ui(size: 13.5, color: Z.muted, height: 1.45)),
            const SizedBox(height: 12),
            ZButton('Хуваарь тохируулах', icon: 'clock', kind: BtnKind.ghost, onTap: () {
              week = List.filled(7, widget.clinic ? (open, close) : ('09:00', '18:00'));
              touch('week');
            }),
          ]),
        )
      else ...[
        WeekEditor(week: w, onChanged: (v) {
          week = v;
          touch('week');
        }),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
          child: Text('Амардаг өдрөө унтраана. Цагийг нь өөрчлөх бол өдрөн дээрээ дарна.', style: Z.ui(size: 12.5, color: Z.muted, height: 1.4)),
        ),
      ],
      const SizedBox(height: 14),
    ];
  }

  Widget time(String k, String label, String v, ValueChanged<String> set) {
    final p = v.split(':'), h = int.parse(p[0]), m = int.parse(p[1]);
    String at(int h, int m) => '${pad2(h)}:${pad2(m)}';
    return FieldBox(
      key: ValueKey('$k$tries'), label: label, bad: bad.contains(k), error: 'Эхлэх цагаас хойш байх ёстой.',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PillButton(text: v, open: wheel == k, bad: bad.contains(k), onTap: () => setState(() => wheel = wheel == k ? '' : k)),
        WheelPanel(open: wheel == k, sep: ':', onDone: () => setState(() => wheel = ''), wheels: [
          WheelSpec(count: 24, index: h, label: pad2, onPick: (i) => {set(at(i, m)), touch(k)}),
          WheelSpec(count: 12, index: m ~/ 5, label: (i) => pad2(i * 5), onPick: (i) => {set(at(h, i * 5)), touch(k)}),
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.place;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _PhotoRow(url: _s(p['photo']), hint: 'Хуудасны зураг эсвэл лого', onChanged: (url) async {
        final old = p['photo'];
        await put({'photo': url});
        st.orgDropPhoto(old);
        await Future.wait([st.loadOrg(), st.refreshCatalog()]);
      }),
      const SizedBox(height: 14),
      ZField(key: ValueKey('n$tries'), label: 'Нэр', controller: name, maxLength: 80, bad: bad.contains('name'), error: 'Нэрээ оруулна уу.', onChanged: (_) => touch('name')),
      ZField(label: 'Утас', controller: phone, hint: '7711 2233', maxLength: 40, keyboard: TextInputType.phone, onChanged: (_) => touch()),
      ZField(label: 'Дүүрэг', controller: district, hint: 'Баянзүрх дүүрэг', maxLength: 60, onChanged: (_) => touch()),
      ZField(label: 'Хаяг', controller: address, hint: 'Хороо, гудамж, байр', maxLength: 200, lines: 2, onChanged: (_) => touch()),
      _spotLabel(),
      SpotMap(key: ValueKey('m${p['lat']}${p['lng']}'), at: spot, onPick: (s, _) {
        spot = s;
        touch();
      }),
      ZField(label: 'Танилцуулга', controller: about, maxLength: 800, lines: 4, onChanged: (_) => touch()),
      if (hasWeek) ..._week(),
      if (widget.clinic) ...[
        if (week == null) ZField(label: 'Ажлын цаг (хуудсан дээр харагдана)', controller: hours, hint: 'Даваа–Баасан 09:00–20:00', maxLength: 100, onChanged: (_) => touch()),
        ZField(label: 'Үйлчилгээ (таслалаар тусгаарлана)', controller: services, hint: 'Вакцин, Мэс засал, Шүд', lines: 2, onChanged: (_) => touch()),
        SwitchRow(icon: const Ico('cal', size: 20), title: 'Онлайн цаг захиалга', sub: booking ? 'Хэрэглэгчид апп-аас цаг захиална' : 'Одоогоор цаг авахгүй байна', value: booking, onChanged: (v) {
          booking = v;
          touch();
        }),
        if (booking) ...[
          const SizedBox(height: 14),
          if (!hasWeek) ...[
            time('open', 'Цаг авч эхлэх', open, (v) => open = v),
            time('close', 'Цаг авч дуусах', close, (v) => close = v),
          ],
          Padding(padding: const EdgeInsets.only(left: 2, bottom: 6), child: Text('Нэг үзлэгийн хугацаа', style: Z.ui(size: 12, weight: FontWeight.w700, color: Z.muted))),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final m in {15, 20, 30, 45, 60, slot}.toList()..sort())
              Opt(label: '$m мин', on: slot == m, onTap: () {
                slot = m;
                touch();
              }),
          ]),
        ],
      ],
      const SizedBox(height: 18),
      ZButton('Хадгалах', busy: busy, onTap: dirty ? save : null),
    ]);
  }
}

/* ---------- a booking: confirm, turn down with a reason, or mark as done ---------- */
class _ApptCard extends StatefulWidget {
  const _ApptCard(this.a, {super.key});
  final Map<String, dynamic> a;
  @override
  State<_ApptCard> createState() => _ApptCardState();
}

class _ApptCardState extends State<_ApptCard> {
  bool busy = false;
  Future<void> set(String status, [String note = '']) async {
    setState(() => busy = true);
    try {
      await sb.rpc('org_set_appointment', params: {'p_id': widget.a['id'], 'p_status': status, 'p_note': note});
      await st.loadOrg();
      toast(status == 'confirmed' ? 'Баталгаажууллаа. Хэрэглэгчид мэдэгдлээ.' : status == 'done' ? 'Үзлэг болсон гэж тэмдэглэлээ.' : 'Цуцаллаа. Хэрэглэгчид мэдэгдлээ.');
    } catch (e) {
      toast('$e'.contains('status changed') ? 'Энэ цагийн төлөв аль хэдийн өөрчлөгдсөн байна.' : _err(e));
      st.loadOrg().catchError((_) {});
    }
    if (mounted) setState(() => busy = false);
  }

  /// a longer visit takes the times after it too
  Future<void> setLength(int m) async {
    setState(() => busy = true);
    try {
      await sb.rpc('org_set_minutes', params: {'p_id': widget.a['id'], 'p_minutes': m});
      await st.loadOrg();
      toast('Үзлэгийн хугацаа ${minText(m)} боллоо.');
    } catch (e) {
      toast('$e'.contains('slot taken') ? 'Дараагийн захиалга эсвэл хаасан цагтай давхцаж байна.' : _err(e));
      st.loadOrg().catchError((_) {});
    }
    if (mounted) setState(() => busy = false);
  }

  void pickLength(int now) => openSheet('orglen', (_) => SheetBody(title: 'Үзлэгийн хугацаа', children: [
        Text('${_s(widget.a['pet_name'])} · ${hm(widget.a['at'])}-д эхэлнэ. Мэс засал зэрэг урт үзлэгийн хугацааг сунгавал дараагийн цагийг өөр хүн авахгүй.', style: Z.ui(size: 13.5, color: Z.muted, height: 1.45)),
        const SizedBox(height: 14),
        _Lengths(value: now, onPick: (m) {
          closeSheet();
          if (m != now) setLength(m);
        }),
      ]));

  void turnDown() {
    final why = TextEditingController();
    openSheet('orgno', (_) => SheetBody(title: 'Цаг цуцлах', children: [
          ZField(label: 'Шалтгаан (хэрэглэгчид харагдана)', controller: why, hint: 'Энэ цаг боломжгүй боллоо. Өөр цаг сонгоно уу.', maxLength: 300, lines: 3),
          const SizedBox(height: 6),
          HoldButton('Цаг цуцлах', onHold: () {
            closeSheet();
            set('cancelled', why.text);
          }),
        ]));
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.a, s = _s(a['status']);
    final (lab, col) = apStatus[s] ?? ('', 0xFF070F36);
    final p = parts(_s(a['day']));
    final d = DateTime(p[0], p[1], p[2]);
    final vet = st.orgVets.where((v) => v['id'] == a['vet_id']).firstOrNull;
    final past = _s(a['day']).compareTo(todayStr()) < 0;
    final min = (a['minutes'] as num?)?.toInt(); // null until schedule.sql has been run
    return _Card(children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 60,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(color: Z.lime, borderRadius: BorderRadius.circular(14)),
          child: Column(children: [
            Text('${d.day}', style: Z.ui(size: 21, weight: FontWeight.w800, color: Z.navy, height: 1)),
            Text('${pad2(d.month)}-р сар', style: Z.ui(size: 10.5, weight: FontWeight.w700, color: Z.navy)),
            Text(dayMn[d.weekday - 1], style: Z.ui(size: 10.5, color: Z.navy.withValues(alpha: .65))),
          ]),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${hm(a['at'])}${min == null ? '' : '–${plusMin(hm(a['at']), min)}'} · ${_s(a['pet_name'])}', style: Z.ui(size: 15.5, weight: FontWeight.w800, color: Z.pine)),
            Text([if (_s(a['pet_kind']).isNotEmpty) st.petBy(_s(a['pet_kind'])).n, _s(a['customer']), if (vet != null) _s(vet['name'])].join(' · '), style: Z.ui(size: 13, color: Z.muted)),
            if (s != 'requested') Padding(padding: const EdgeInsets.only(top: 5), child: _pill(lab, col)),
          ]),
        ),
        CircleBtn(icon: 'phone', size: 42, label: 'Залгах', onTap: () => openUrl(telHref(_s(a['phone'])))),
      ]),
      if (_s(a['reason']).isNotEmpty) _Quote(_s(a['reason'])),
      if (min != null && !past && !busy && (s == 'requested' || s == 'confirmed'))
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(children: [
            Ico('clock', size: 16, color: Z.muted),
            const SizedBox(width: 6),
            Expanded(child: Text('Үзлэг ${minText(min)}', style: Z.ui(size: 13, color: Z.muted))),
            TextLink('', bold: 'Хугацаа өөрчлөх', onTap: () => pickLength(min)),
          ]),
        ),
      if (busy)
        const _Busy()
      else if (s == 'requested' && !past)
        _Two('Баталгаажуулах', () => set('confirmed'), 'Цуцлах', turnDown)
      else if (s == 'confirmed')
        _Two('Үзлэг болсон', () => set('done'), 'Цуцлах', turnDown),
    ]);
  }
}

/* ---------- time the clinic takes out itself ---------- */
class _Lengths extends StatelessWidget {
  const _Lengths({required this.value, required this.onPick, this.allDay = false});
  final int value;
  final bool allDay;
  final ValueChanged<int> onPick;
  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final m in {15, 20, 30, 45, 60, 90, 120, 180, 240, if (value < 1440) value, if (allDay) 1440}.toList()..sort()) Opt(label: m == 1440 ? 'Өдөржин' : minText(m), on: value == m, onTap: () => onPick(m)),
      ]);
}

class _BlockSheet extends StatefulWidget {
  const _BlockSheet();
  @override
  State<_BlockSheet> createState() => _BlockSheetState();
}

class _BlockSheetState extends State<_BlockSheet> {
  final note = TextEditingController();
  final days = [for (var i = 0; i < 60; i++) addDays(todayStr(), i)];
  late String day = days.first, at = hoursOn(st.orgPlace ?? {}, DateTime.now().weekday)?.$1 ?? '09:00';
  late int min = (st.orgPlace?['slot_minutes'] as num?)?.toInt() ?? 30;
  String? vet;
  bool wheel = false, busy = false;

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  Future<void> save() async {
    setState(() => busy = true);
    try {
      await sb.from('clinic_blocks').insert({'clinic_id': st.orgPlace!['id'], 'vet_id': vet, 'day': day, 'at': min == 1440 ? '00:00' : at, 'minutes': min, 'note': note.text.trim()});
      closeSheet();
      toast('Цагийг хаалаа. Хэрэглэгч сонгох боломжгүй.');
      await st.loadOrg();
    } catch (e) {
      toast('$e'.contains('slot taken') ? 'Энэ хугацаанд захиалга эсвэл хаасан цаг байна.' : _err(e));
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vets = st.orgVets;
    return SheetBody(title: 'Цаг хаах', children: [
      if (vets.isNotEmpty) ...[
        const Lbl('ЭМЧ', top: 0),
        Wrap(spacing: 8, runSpacing: 8, children: [
          ZChip(label: 'Бүх эмч', on: vet == null, onTap: () => setState(() => vet = null)),
          for (final v in vets) ZChip(label: _s(v['name']), on: vet == _s(v['id']), onTap: () => setState(() => vet = _s(v['id']))),
        ]),
      ],
      const Lbl('ӨДӨР'),
      DayStrip(days: days, day: day, onPick: (d) => setState(() => day = d)),
      const Lbl('ХУГАЦАА'),
      _Lengths(value: min, allDay: true, onPick: (m) => setState(() => min = m)),
      const SizedBox(height: 16),
      if (min < 1440) ...[
        TimePick(label: 'Эхлэх цаг', value: at, open: wheel, onToggle: () => setState(() => wheel = !wheel), onChanged: (v) => setState(() => at = v)),
        Padding(padding: const EdgeInsets.only(top: 6, left: 2, bottom: 14), child: Text('$at–${plusMin(at, min)} хаагдана.', style: Z.ui(size: 12.5, color: Z.muted))),
      ],
      ZField(label: 'Тэмдэглэл (зөвхөн танд харагдана)', controller: note, hint: 'Болд, 9911 2233, вакцин', maxLength: 120),
      const SizedBox(height: 8),
      ZButton('Цаг хаах', icon: 'lock', busy: busy, onTap: busy ? null : save),
    ]);
  }
}

class _BlockCard extends StatefulWidget {
  const _BlockCard(this.b, {super.key});
  final Map<String, dynamic> b;
  @override
  State<_BlockCard> createState() => _BlockCardState();
}

class _BlockCardState extends State<_BlockCard> {
  bool busy = false;
  Future<void> free() async {
    setState(() => busy = true);
    try {
      await sb.from('clinic_blocks').delete().eq('id', widget.b['id']);
      await st.loadOrg();
      toast('Цагийг нээлээ. Хэрэглэгч дахин сонгох боломжтой.');
    } catch (e) {
      toast(_err(e));
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.b, at = hm(b['at']), m = (b['minutes'] as num).toInt(), p = parts(_s(b['day'])), d = DateTime(p[0], p[1], p[2]);
    final vet = st.orgVets.where((v) => v['id'] == b['vet_id']).firstOrNull;
    return _Card(children: [
      Row(children: [
        Container(
          width: 42, height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: Z.mint, borderRadius: BorderRadius.circular(14)),
          child: Ico('lock', size: 19, color: Z.pine),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${pad2(d.month)}.${pad2(d.day)} ${dayMn[d.weekday - 1]} · ${at == '00:00' && m == 1440 ? 'өдөржин' : '$at–${plusMin(at, m)}'}', style: Z.ui(size: 14.5, weight: FontWeight.w800, color: Z.pine)),
            Text([vet == null ? 'Бүх эмч' : _s(vet['name']), _s(b['note'])].where((x) => x.isNotEmpty).join(' · '), style: Z.ui(size: 13, color: Z.muted)),
          ]),
        ),
        busy ? Padding(padding: const EdgeInsets.all(8), child: Spinner(color: Z.pine)) : TextLink('', bold: 'Нээх', onTap: free),
      ]),
    ]);
  }
}

class _ReqCard extends StatefulWidget {
  const _ReqCard(this.r, {super.key});
  final Map<String, dynamic> r;
  @override
  State<_ReqCard> createState() => _ReqCardState();
}

class _ReqCardState extends State<_ReqCard> {
  bool busy = false, sure = false;
  Future<void> put(String table, Object? id, String status, String done) async {
    setState(() => busy = true);
    try {
      final r = await sb.from(table).update({'status': status}).eq('id', id!).select();
      if (r.isEmpty) throw Exception('not allowed');
      await st.loadOrg();
      if (table == 'adoptions') await st.refreshCatalog();
      toast(done);
    } catch (e) {
      toast(_err(e));
    }
    if (mounted) setState(() => busy = false);
  }

  void no() {
    if (!sure) {
      setState(() => sure = true);
      toast('Дахин дарвал хүсэлтээс татгалзана.');
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted) setState(() => sure = false);
      });
      return;
    }
    put('adoption_requests', widget.r['id'], 'declined', 'Татгалзлаа. Хүсэлт илгээгчид мэдэгдлээ.');
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.r, s = _s(r['status']);
    final a = st.orgPets.where((x) => x['id'] == r['adoption_id']).firstOrNull;
    final (lab, col) = s == 'new' ? ('Шинэ', 0xFF899DFE) : (reqStatus[s] ?? ('', 0xFF070F36));
    return _Card(children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _Thumb(_s(a?['photo']), 'paw'),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_s(r['name']), style: Z.ui(size: 15.5, weight: FontWeight.w800, color: Z.pine)),
            Text('${_s(a?['name'])} · ${_s(r['phone'])}', style: Z.ui(size: 13, color: Z.muted)),
            const SizedBox(height: 5),
            _pill(lab, col),
          ]),
        ),
        CircleBtn(icon: 'phone', size: 42, label: 'Залгах', onTap: () => openUrl(telHref(_s(r['phone'])))),
      ]),
      if (_s(r['message']).isNotEmpty) _Quote(_s(r['message'])),
      if (busy)
        const _Busy()
      else if (s == 'new')
        _Two('Холбогдсон', () => put('adoption_requests', r['id'], 'contacted', 'Холбогдсон гэж тэмдэглэлээ.'), sure ? 'Дахин дарна уу' : 'Татгалзах', no)
      else if (s == 'contacted')
        _Two('Зөвшөөрөх', () => put('adoption_requests', r['id'], 'approved', 'Зөвшөөрлөө. Хүсэлт илгээгчид мэдэгдлээ.'), sure ? 'Дахин дарна уу' : 'Татгалзах', no)
      else if (s == 'approved' && a != null && a['status'] != 'adopted')
        Padding(padding: const EdgeInsets.only(top: 12), child: ZButton('Үрчлэгдсэн гэж тэмдэглэх', height: 46, kind: BtnKind.ghost, onTap: () => put('adoptions', a['id'], 'adopted', 'Баяр хүргэе! ${_s(a['name'])} шинэ эзэнтэй боллоо.'))),
    ]);
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(24)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );
}

class _Quote extends StatelessWidget {
  const _Quote(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(color: Z.mint, borderRadius: BorderRadius.circular(14)),
        child: Text(text, style: Z.ui(size: 13.5, color: Z.ink, height: 1.4)),
      );
}

class _Busy extends StatelessWidget {
  const _Busy();
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(top: 14, bottom: 6), child: Center(child: Spinner(color: Z.pine)));
}

class _Two extends StatelessWidget {
  const _Two(this.yes, this.onYes, this.no, this.onNo);
  final String yes, no;
  final VoidCallback onYes, onNo;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Row(children: [
          Expanded(flex: 3, child: ZButton(yes, height: 46, onTap: onYes)),
          const SizedBox(width: 8),
          Expanded(flex: 2, child: ZButton(no, height: 46, kind: BtnKind.ghost, onTap: onNo)),
        ]),
      );
}

/* ---------- a vet or an animal: add, edit, hide, delete ---------- */
void _openVet(Map<String, dynamic>? v) => openSheet('orgvet', (_) => _RowSheet(table: 'vets', row: v));
void _openAnimal(Map<String, dynamic>? a) => openSheet('orgpet', (_) => _RowSheet(table: 'adoptions', row: a));

class _RowSheet extends StatefulWidget {
  const _RowSheet({required this.table, this.row});
  final String table;
  final Map<String, dynamic>? row;
  @override
  State<_RowSheet> createState() => _RowSheetState();
}

class _RowSheetState extends State<_RowSheet> {
  late final r = widget.row ?? const <String, dynamic>{};
  late final bool vet = widget.table == 'vets';
  late final name = TextEditingController(text: _s(r['name'])),
      spec = TextEditingController(text: _s(r['specialty'])),
      phone = TextEditingController(text: _s(r['phone'])),
      age = TextEditingController(text: _s(r['age'])),
      breed = TextEditingController(text: _s(r['breed'])),
      about = TextEditingController(text: _s(r[vet ? 'bio' : 'description']));
  late String kind = _s(r['kind']).isEmpty ? (st.petTypes.isEmpty ? 'dog' : st.petTypes.first.k) : _s(r['kind']);
  late String sex = _s(r['sex']), status = _s(r['status']).isEmpty ? 'available' : _s(r['status']);
  late bool vac = r['vaccinated'] == true, ster = r['sterilized'] == true, active = r['active'] != false;
  late String photo = _s(r['photo']); // the saved address, or a data: picture not sent yet
  bool bad = false, busy = false;
  int tries = 0;

  @override
  void dispose() {
    for (final c in [name, spec, phone, age, breed, about]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (name.text.trim().isEmpty) {
      setState(() {
        bad = true;
        tries++;
      });
      return;
    }
    setState(() => busy = true);
    String? t(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    try {
      final url = photo.startsWith('data:') ? await st.orgUpload(photo) : photo;
      final row = {
        'name': name.text.trim(), 'photo': url.isEmpty ? null : url, 'active': active,
        if (vet) ...{'specialty': t(spec), 'phone': t(phone), 'bio': about.text.trim()}
        else ...{'kind': kind, 'sex': sex.isEmpty ? null : sex, 'age': t(age), 'breed': t(breed), 'description': about.text.trim(), 'vaccinated': vac, 'sterilized': ster, 'status': status},
      };
      final q = sb.from(widget.table);
      final res = widget.row == null ? await q.insert({...row, vet ? 'clinic_id' : 'shelter_id': st.orgPlace!['id']}).select() : await q.update(row).eq('id', r['id']).select();
      if (res.isEmpty) throw Exception('not allowed');
      if (_s(r['photo']) != url) st.orgDropPhoto(r['photo']);
      await Future.wait([st.loadOrg(), st.refreshCatalog()]);
      closeSheet();
      toast(widget.row == null ? 'Нэмлээ. Апп дээр гарлаа.' : 'Хадгаллаа. Апп дээр шинэчлэгдлээ.');
    } catch (e) {
      toast(_err(e));
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> remove() async {
    setState(() => busy = true);
    try {
      final res = await sb.from(widget.table).delete().eq('id', r['id']).select();
      if (res.isEmpty) throw Exception('not allowed');
      st.orgDropPhoto(r['photo']);
      await Future.wait([st.loadOrg(), st.refreshCatalog()]);
      closeSheet();
      toast('Устгалаа.');
    } catch (e) {
      toast(_err(e));
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SheetBody(title: vet ? (widget.row == null ? 'Эмч нэмэх' : 'Эмч засах') : (widget.row == null ? 'Амьтан нэмэх' : 'Амьтан засах'), children: [
        Row(children: [
          _Thumb(photo, vet ? 'steth' : 'paw', size: 84),
          const SizedBox(width: 14),
          Expanded(
            child: Wrap(spacing: 14, children: [
              _link(photo.isEmpty ? 'Зураг нэмэх' : 'Зураг солих', () async {
                final src = await pickPhoto(max: 1000);
                if (src != null && mounted) setState(() => photo = src);
              }),
              if (photo.isNotEmpty) HoldButton('Барьж устгах', small: true, onHold: () => setState(() => photo = '')),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        ZField(key: ValueKey('n$tries'), label: 'Нэр', controller: name, hint: vet ? 'Б. Болормаа' : 'Бөмбөг', maxLength: vet ? 80 : 40, bad: bad, error: 'Нэрийг оруулна уу.', onChanged: (_) {
          if (bad) setState(() => bad = false);
        }),
        if (vet) ...[
          ZField(label: 'Мэргэжил', controller: spec, hint: 'Мэс заслын эмч', maxLength: 80),
          ZField(label: 'Утас', controller: phone, hint: '9911 2233', maxLength: 40, keyboard: TextInputType.phone),
        ] else ...[
          _lab('Төрөл'),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final p in st.petTypes) Opt(label: p.n, on: kind == p.k, onTap: () => setState(() => kind = p.k))]),
          const SizedBox(height: 14),
          _lab('Хүйс'),
          Wrap(spacing: 8, children: [for (final x in const ['Эр', 'Эм']) Opt(label: x, on: sex == x, onTap: () => setState(() => sex = sex == x ? '' : x))]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: ZField(label: 'Нас', controller: age, hint: '2 нас', maxLength: 30)),
            const SizedBox(width: 10),
            Expanded(child: ZField(label: 'Үүлдэр', controller: breed, hint: 'Эрлийз', maxLength: 40)),
          ]),
        ],
        ZField(label: vet ? 'Танилцуулга' : 'Зан төлөв, түүх', controller: about, maxLength: vet ? 800 : 1000, lines: 4),
        if (!vet) ...[
          _lab('Төлөв'),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final e in _adStatus.entries) Opt(label: e.value, on: status == e.key, onTap: () => setState(() => status = e.key))]),
          const SizedBox(height: 8),
          SwitchRow(icon: const Ico('syringe', size: 20), title: 'Вакцинжуулсан', sub: vac ? 'Тийм' : 'Үгүй', value: vac, onChanged: (v) => setState(() => vac = v)),
          SwitchRow(icon: const Ico('check', size: 20), title: 'Ариутгасан', sub: ster ? 'Тийм' : 'Үгүй', value: ster, onChanged: (v) => setState(() => ster = v)),
        ],
        SwitchRow(icon: const Ico('eye', size: 20), title: 'Апп дээр харагдах', sub: active ? 'Хэрэглэгчдэд харагдана' : 'Нуусан', value: active, onChanged: (v) => setState(() => active = v)),
        const SizedBox(height: 18),
        ZButton('Хадгалах', busy: busy, onTap: save),
        if (widget.row != null && !busy) ...[
          const SizedBox(height: 10),
          HoldButton(vet ? 'Эмчийг устгах' : 'Амьтныг устгах', note: vet ? null : 'Энэ амьтантай холбоотой үрчлэх хүсэлтүүд мөн устна.', onHold: remove),
        ],
      ]);
}

Widget _lab(String t) => Padding(padding: const EdgeInsets.only(left: 2, bottom: 6), child: Text(t, style: Z.ui(size: 12, weight: FontWeight.w700, color: Z.muted)));
