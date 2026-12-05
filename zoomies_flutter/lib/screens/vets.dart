import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../icons.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'map.dart';
import 'places_map.dart';
import 'shell.dart';

/* ---------- the "Малын эмнэлэг, эмч" tab: two lists (clinics / vets), one search over both ---------- */
String _safeImg(Object? u) => RegExp(r'^https://').hasMatch((u ?? '').toString()) ? u.toString() : '';
String _s(Object? v) => (v ?? '').toString();
List<String> _list(Object? v) => v is List ? v.map((e) => e.toString()).toList() : const [];
bool hasPlace(Map c) => (c['lat'] != null && c['lng'] != null) || _s(c['address']).isNotEmpty || _s(c['district']).isNotEmpty;

void placeMap(Map c, {VoidCallback? back}) => openMap(
      title: _s(c['name']).isEmpty ? 'Газрын зураг' : _s(c['name']),
      sub: [c['address'], c['district']].map(_s).where((x) => x.isNotEmpty).join(', '),
      lat: (c['lat'] as num?)?.toDouble(),
      lng: (c['lng'] as num?)?.toDouble(),
      addr: _s(c['address']),
      dist: _s(c['district']),
      call: _s(c['phone']),
      back: back,
    );

class VetsTab extends StatefulWidget {
  const VetsTab({super.key});
  @override
  State<VetsTab> createState() => _VetsTabState();
}

class _VetsTabState extends State<VetsTab> {
  String view = 'clinics', q = '';
  bool mapView = true;

  // the header keeps its place when the tab switches between the map and the list, so the switch slides instead of jumping
  final headKey = GlobalKey();
  final ctl = TextEditingController();

  bool match(List<Object?> parts) => q.isEmpty || parts.map(_s).join(' ').toLowerCase().contains(q);

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: st, builder: (_, _) => body());

  Widget body() {
    final clinics = st.featFirst(st.clinics.where((c) => match([c['name'], c['district'], c['address'], c['phone'], ..._list(c['services']), ...st.vets.where((v) => v['clinic_id'] == c['id']).map((v) => v['name'])])).toList());
    final vets = st.featFirst(st.vets.where((v) => match([v['name'], v['specialty'], v['phone'], st.clinicById(v['clinic_id'])?['name']])).toList());
    final onMap = view == 'clinics' && mapView;
    final t = todayStr();
    final appts = st.appts.where((a) => (a['status'] == 'requested' || a['status'] == 'confirmed') && _s(a['day']).compareTo(t) >= 0).length;
    final head = KeyedSubtree(
      key: headKey,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TabHeader(
        hi: 'Мэргэжлийн тусламж',
        title: 'Малын эмнэлэг, эмч',
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (onMap && appts > 0) ...[
            CircleBtn(icon: 'cal', label: 'Миний захиалсан цаг', badge: appts, onTap: () => openSheet('appts', (_) => ListenableBuilder(listenable: st, builder: (_, _) => const SheetBody(title: 'Миний захиалсан цаг', children: [_Appts(bare: true)])))),
            const SizedBox(width: 8),
          ],
          if (view == 'clinics') CircleBtn(icon: mapView ? 'menu' : 'map', label: mapView ? 'Жагсаалтаар харах' : 'Газрын зургаар харах', onTap: () => setState(() => mapView = !mapView)),
        ]),
      ),
      if (!onMap) _Appts(),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: Column(children: [
          Container(
            height: 54,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(27), border: Border.all(color: Z.line), boxShadow: onMap ? Z.soft(.08) : null),
            child: Row(children: [
              Ico('search', size: 19, color: Z.muted),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: ctl,
                  onChanged: (v) => setState(() => q = v.trim().toLowerCase()),
                  style: Z.ui(size: 15),
                  decoration: InputDecoration.collapsed(hintText: 'Эмнэлэг, эмч, үйлчилгээ хайх…', hintStyle: Z.ui(size: 15, color: Z.muted.withValues(alpha: .7))),
                ),
              ),
              if (q.isNotEmpty)
                GestureDetector(
                  onTap: () => setState(() {
                    ctl.clear();
                    q = '';
                  }),
                  child: Ico('close', size: 16, color: Z.muted),
                ),
            ]),
          ),
          const SizedBox(height: 12),
          Seg(
            items: [('clinics', 'Эмнэлэг${st.clinics.isNotEmpty ? ' · ${clinics.length}' : ''}'), ('vets', 'Эмч${st.vets.isNotEmpty ? ' · ${vets.length}' : ''}')],
            value: view,
            onChanged: (v) {
              setState(() => view = v);
              final c = tabScroll['vets']!;
              if (c.hasClients) c.animateTo(0, duration: const Duration(milliseconds: 450), curve: Z.ease);
            },
          ),
        ]),
      ),
    ]));
    if (onMap) {
      return PlacesMap(
        items: clinics,
        icon: 'clinic',
        head: head,
        headH: MediaQuery.of(context).padding.top + 210,
        emptyTitle: st.clinics.isEmpty ? 'Удахгүй нэмэгдэнэ' : 'Илэрц олдсонгүй',
        emptyText: st.clinics.isEmpty ? 'Малын эмнэлгүүдийн мэдээлэл энд гарч ирнэ.' : 'Өөр үгээр хайж үзээрэй.',
        view: (c) => (photo: _safeImg(c['photo']), sub: _s(c['district']).isNotEmpty ? _s(c['district']) : _s(c['address']), status: openStatus(c), canGo: hasPlace(c), phone: _s(c['phone'])),
        onOpen: (c) => openClinic(c['id']?.toString()),
        onGo: (c) => placeMap(c),
      );
    }
    return TabScroll(
      tab: 'vets',
      onRefresh: () async {
        await Future.wait([st.refreshCatalog(), st.loadAppts()]);
        st.changed();
      },
      children: [
        head,
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: KeyedSubtree(
              key: ValueKey(view),
              child: view == 'clinics'
                  ? (clinics.isEmpty
                      ? (st.clinics.isEmpty
                          ? const EmptyNote(icon: 'clinic', title: 'Удахгүй нэмэгдэнэ', text: 'Малын эмнэлгүүдийн мэдээлэл энд гарч ирнэ.')
                          : const EmptyNote(icon: 'search', title: 'Илэрц олдсонгүй', text: 'Өөр үгээр хайж үзээрэй.'))
                      : Column(children: [for (final (i, c) in clinics.indexed) _ClinicCard(c, i)]))
                  : (vets.isEmpty
                      ? (st.vets.isEmpty
                          ? const EmptyNote(icon: 'steth', title: 'Удахгүй нэмэгдэнэ', text: 'Малын эмч нарын мэдээлэл энд гарч ирнэ.')
                          : const EmptyNote(icon: 'search', title: 'Илэрц олдсонгүй', text: 'Өөр үгээр хайж үзээрэй.'))
                      : Column(children: [for (final (i, v) in vets.indexed) _VetCard(v, i)])),
            ),
          ),
        ),
      ],
    );
  }
}

/// a round photo, or an icon on mint
class _Pic extends StatelessWidget {
  const _Pic(this.url, this.icon, {this.size = 64, this.round = false});
  final String url, icon;
  final double size;
  final bool round;
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(round ? size : 20),
        child: Container(
          width: size, height: size,
          color: Z.blueSoft,
          alignment: Alignment.center,
          child: url.isNotEmpty ? netOrData(url, fallback: Ico(icon, size: size * .45, color: Z.pine)) : Ico(icon, size: size * .45, color: Z.pine),
        ),
      );
}

class _CallBtn extends StatelessWidget {
  const _CallBtn(this.phone, this.who);
  final String phone, who;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: '$who руу залгах',
        child: Press(
          scale: .85,
          onTap: () => openUrl(telHref(phone)),
          child: Container(width: 42, height: 42, decoration: const BoxDecoration(color: Z.leaf, shape: BoxShape.circle), alignment: Alignment.center, child: Ico('phone', size: 19, color: Z.navy)),
        ),
      );
}

class _Card extends StatelessWidget {
  const _Card({required this.i, required this.feat, required this.onTap, required this.children});
  final int i;
  final bool feat;
  final VoidCallback onTap;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Rise(
        delay: min(i, 8) * 50,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Press(
            scale: .98,
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(26), border: feat ? Border.all(color: Z.orange.withValues(alpha: .55), width: 2) : null),
              child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: children),
            ),
          ),
        ),
      );
}

class _ClinicCard extends StatelessWidget {
  const _ClinicCard(this.c, this.i);
  final Map<String, dynamic> c;
  final int i;
  @override
  Widget build(BuildContext context) {
    final where = [c['district'], c['address']].map(_s).where((x) => x.isNotEmpty).join(', ');
    final n = st.vets.where((v) => v['clinic_id'] == c['id']).length;
    final tag = Z.ui(size: 11, weight: FontWeight.w700, color: Z.pine);
    return _Card(i: i, feat: st.featOn(c), onTap: () => openClinic(c['id']?.toString()), children: [
      _Pic(_safeImg(c['photo']), 'clinic', size: 84),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (st.featOn(c)) const FeatPill(),
          Text(_s(c['name']), maxLines: 2, overflow: TextOverflow.ellipsis, style: Z.ui(size: 15.5, weight: FontWeight.w700, color: Z.pine)),
          if (where.isNotEmpty) _Line('pin', where),
          if (_s(c['hours']).isNotEmpty) _Line('clock', _s(c['hours'])),
          const SizedBox(height: 6),
          Wrap(spacing: 5, runSpacing: 5, children: [
            for (final s in _list(c['services']).take(3))
              Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: Z.mint, borderRadius: BorderRadius.circular(99)), child: Text(s, style: tag)),
            Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: Z.leaf, borderRadius: BorderRadius.circular(99)), child: Text('$n эмч', style: tag.copyWith(color: Z.navy))),
          ]),
        ]),
      ),
      if (_s(c['phone']).isNotEmpty) ...[const SizedBox(width: 8), _CallBtn(_s(c['phone']), _s(c['name']))],
    ]);
  }
}

class _Line extends StatelessWidget {
  const _Line(this.icon, this.text);
  final String icon, text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 1), child: Ico(icon, size: 13, color: Z.muted)),
          const SizedBox(width: 4),
          Expanded(child: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: Z.ui(size: 12.5, color: Z.muted, height: 1.3))),
        ]),
      );
}

class _VetCard extends StatelessWidget {
  const _VetCard(this.v, this.i);
  final Map<String, dynamic> v;
  final int i;
  @override
  Widget build(BuildContext context) => _Card(i: i, feat: st.featOn(v), onTap: () => openVet(v['id']?.toString() ?? ''), children: [
        _Pic(_safeImg(v['photo']), 'steth', size: 60, round: true),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (st.featOn(v)) const FeatPill(),
            Text(_s(v['name']), style: Z.ui(size: 15.5, weight: FontWeight.w700, color: Z.pine)),
            if (_s(v['specialty']).isNotEmpty) Text(_s(v['specialty']), style: Z.ui(size: 13, weight: FontWeight.w600, color: Z.orangeDeep)),
            Text(_s(st.clinicById(v['clinic_id'])?['name'] ?? 'Бие даасан эмч'), style: Z.ui(size: 12.5, color: Z.muted)),
          ]),
        ),
        if (_s(v['phone']).isNotEmpty) ...[const SizedBox(width: 8), _CallBtn(_s(v['phone']), _s(v['name']))],
      ]);
}

/* ---------- my booked appointments, on top of the tab ---------- */
class _Appts extends StatefulWidget {
  const _Appts({this.bare = false});
  final bool bare;
  @override
  State<_Appts> createState() => _ApptsState();
}

class _ApptsState extends State<_Appts> {
  final sure = <String>{};
  Future<void> cancel(String id) async {
    if (!sure.contains(id)) {
      setState(() => sure.add(id));
      toast('Дахин дарвал цаг цуцлагдана.');
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted) setState(() => sure.remove(id));
      });
      return;
    }
    try {
      await sb.rpc('cancel_appointment', params: {'p_id': id});
    } catch (_) {
      toast('Цуцалж чадсангүй. Дахин оролдоно уу.');
      return;
    }
    await st.loadAppts();
    st.changed();
    toast('Цаг цуцлагдлаа.');
  }

  @override
  Widget build(BuildContext context) {
    final t = todayStr();
    final up = st.appts.where((a) => (a['status'] == 'requested' || a['status'] == 'confirmed') && _s(a['day']).compareTo(t) >= 0).toList();
    if (up.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: widget.bare ? EdgeInsets.zero : const EdgeInsets.fromLTRB(16, 18, 16, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (!widget.bare) ...[Text('Миний захиалсан цаг', style: Z.h(size: 17)), const SizedBox(height: 10)],
        for (final a in up) _row(a),
      ]),
    );
  }

  Widget _row(Map<String, dynamic> a) {
    final c = st.clinicById(a['clinic_id']), v = st.vetById(a['vet_id']);
    final (lab, col) = apStatus[a['status']] ?? ('', 0xFF070F36);
    final p = parts(_s(a['day']));
    final d = DateTime(p[0], p[1], p[2]);
    final id = _s(a['id']);
    final armed = sure.contains(id);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(24)),
      child: Row(children: [
        Container(
          width: 64,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(color: Z.leaf, borderRadius: BorderRadius.circular(14)),
          child: Column(children: [
            Text('${d.day}', style: Z.ui(size: 22, weight: FontWeight.w800, color: Z.navy, height: 1)),
            Text('${pad2(d.month)}-р сар', style: Z.ui(size: 10.5, weight: FontWeight.w700, color: Z.navy)),
            Text(dayMn[d.weekday - 1], style: Z.ui(size: 10.5, color: Z.navy.withValues(alpha: .65))),
          ]),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${hm(a['at'])} · ${_s(a['pet_name'])}', style: Z.ui(size: 15, weight: FontWeight.w700, color: Z.pine)),
            Text('${_s(c?['name'] ?? 'Эмнэлэг')}${v != null ? ' · ${_s(v['name'])}' : ''}', maxLines: 2, overflow: TextOverflow.ellipsis, style: Z.ui(size: 12.5, color: Z.muted)),
            const SizedBox(height: 5),
            StatusPill(lab, col),
          ]),
        ),
        Semantics(
          button: true,
          label: 'Цаг цуцлах',
          child: Press(
            scale: .85,
            onTap: () => cancel(id),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              width: 36, height: 36,
              decoration: BoxDecoration(color: armed ? Z.danger : Z.mint, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: Ico('close', size: 15, color: armed ? Colors.white : Z.muted),
            ),
          ),
        ),
      ]),
    );
  }
}

/* ---------- a vet ---------- */
void openVet(String id) {
  final v = st.vetById(id);
  if (v == null) return toast('Энэ эмчийн мэдээлэл шинэчлэгдсэн байна.');
  openSheet('vet', (_) => ListenableBuilder(listenable: st, builder: (_, _) => _vetSheet(v)));
}

Widget _vetSheet(Map<String, dynamic> v) {
  final c = st.clinicById(v['clinic_id']);
  return SheetBody(title: 'Малын эмч', children: [
    Container(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      decoration: BoxDecoration(gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Z.leaf, Color(0xFFDCF68F)]), borderRadius: BorderRadius.circular(26)),
      child: Column(children: [
        Container(
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Z.card, width: 4)),
          child: _Pic(_safeImg(v['photo']), 'steth', size: 110, round: true),
        ),
        const SizedBox(height: 12),
        Text(_s(v['name']), textAlign: TextAlign.center, style: Z.logo(size: 24, color: Z.navy)),
        if (_s(v['specialty']).isNotEmpty) Text(_s(v['specialty']), textAlign: TextAlign.center, style: Z.ui(size: 14, weight: FontWeight.w600, color: Z.navy.withValues(alpha: .65))),
        const SizedBox(height: 12),
        Wordmark(size: 16, color: Z.navy, eyeRing: Z.navy),
      ]),
    ),
    if (_s(v['bio']).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 14), child: Text(_s(v['bio']), style: Z.ui(size: 14, color: Z.ink, height: 1.5))),
    if (c != null && st.canBook(c)) Padding(padding: const EdgeInsets.only(top: 16), child: ZButton('Цаг захиалах', icon: 'cal', kind: BtnKind.book, onTap: () => openBooking(_s(c['id']), vet: _s(v['id'])))),
    Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(children: [
        if (_s(v['phone']).isNotEmpty) Expanded(child: ZButton('Залгах', icon: 'phone', onTap: () => openUrl(telHref(_s(v['phone']))))),
        if (_s(v['phone']).isNotEmpty && c != null) const SizedBox(width: 10),
        if (c != null) Expanded(child: ZButton(_s(c['name']), icon: 'clinic', kind: BtnKind.ghost, onTap: () => openClinic(_s(c['id'])))),
      ]),
    ),
  ]);
}

class _VetRow extends StatelessWidget {
  const _VetRow(this.v);
  final Map<String, dynamic> v;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Press(
          scale: .98,
          onTap: () => openVet(_s(v['id'])),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(18)),
            child: Row(children: [
              _Pic(_safeImg(v['photo']), 'steth', size: 48, round: true),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_s(v['name']), style: Z.ui(size: 14.5, weight: FontWeight.w700, color: Z.pine)),
                  if (_s(v['specialty']).isNotEmpty) Text(_s(v['specialty']), style: Z.ui(size: 12.5, color: Z.orangeDeep, weight: FontWeight.w600)),
                  if (_s(v['bio']).isNotEmpty) Text(_s(v['bio']), maxLines: 2, overflow: TextOverflow.ellipsis, style: Z.ui(size: 12, color: Z.muted, height: 1.3)),
                ]),
              ),
              if (_s(v['phone']).isNotEmpty) ...[const SizedBox(width: 8), _CallBtn(_s(v['phone']), _s(v['name']))],
            ]),
          ),
        ),
      );
}

/* ---------- a clinic ---------- */
void openClinic(String? id) {
  if (id == null || id.isEmpty) {
    // vets without a clinic
    final loose = st.vets.where((v) => v['clinic_id'] == null || st.clinicById(v['clinic_id']) == null).toList();
    openSheet('clinic', (_) => SheetBody(title: 'Эмч нар', children: [for (final v in loose) _VetRow(v)]));
    return;
  }
  if (st.clinicById(id) == null) return toast('Энэ эмнэлгийн мэдээлэл шинэчлэгдсэн байна.');
  openSheet('clinic', (_) => ListenableBuilder(
        listenable: st,
        builder: (_, _) {
          final c = st.clinicById(id);
          if (c == null) return const SheetBody(title: 'Эмнэлэг', children: [EmptyNote(icon: 'clinic', title: 'Мэдээлэл шинэчлэгдсэн', text: 'Энэ эмнэлгийн мэдээлэл өөрчлөгдсөн байна.')]);
          return _clinicSheet(c);
        },
      ));
}

Widget _clinicSheet(Map<String, dynamic> c) {
  final vets = st.vets.where((v) => v['clinic_id'] == c['id']).toList();
  final where = [c['address'], c['district']].map(_s).where((x) => x.isNotEmpty).join(', ');
  final services = _list(c['services']);
  Widget info(String icon, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          IconTile(icon: icon, fg: Z.pine, bg: Z.mint, size: 34, radius: 11),
          const SizedBox(width: 12),
          Expanded(child: Padding(padding: const EdgeInsets.only(top: 7), child: Text(text, style: Z.ui(size: 14, height: 1.4)))),
        ]),
      );
  return SheetBody(title: _s(c['name']), children: [
    if (_safeImg(c['photo']).isNotEmpty)
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: ClipRRect(borderRadius: BorderRadius.circular(24), child: AspectRatio(aspectRatio: 16 / 9, child: netOrData(_safeImg(c['photo'])))),
      ),
    if (where.isNotEmpty || _s(c['hours']).isNotEmpty || _s(c['phone']).isNotEmpty)
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(24)),
        child: Column(children: [
          if (where.isNotEmpty) info('pin', where),
          if (_s(c['hours']).isNotEmpty) info('clock', _s(c['hours'])),
          if (_s(c['phone']).isNotEmpty) info('phone', _s(c['phone'])),
        ]),
      ),
    if (st.canBook(c)) Padding(padding: const EdgeInsets.only(top: 14), child: ZButton('Цаг захиалах', icon: 'cal', kind: BtnKind.book, onTap: () => openBooking(_s(c['id'])))),
    if (_s(c['phone']).isNotEmpty || hasPlace(c))
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Row(children: [
          if (_s(c['phone']).isNotEmpty) Expanded(child: ZButton('Залгах', icon: 'phone', onTap: () => openUrl(telHref(_s(c['phone']))))),
          if (_s(c['phone']).isNotEmpty && hasPlace(c)) const SizedBox(width: 10),
          if (hasPlace(c)) Expanded(child: ZButton('Газрын зураг', icon: 'map', kind: BtnKind.ghost, onTap: () => placeMap(c, back: () => openClinic(_s(c['id']))))),
        ]),
      ),
    if (services.isNotEmpty) ...[
      const Lbl('ҮЙЛЧИЛГЭЭ'),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final s in services) Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7), decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(99)), child: Text(s, style: Z.ui(size: 13, weight: FontWeight.w600, color: Z.pine))),
      ]),
    ],
    if (_s(c['description']).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 14), child: Text(_s(c['description']), style: Z.ui(size: 14, height: 1.5))),
    if (vets.isNotEmpty) ...[const Lbl('ЭМЧ НАР'), for (final v in vets) _VetRow(v)],
  ]);
}

/* ---------- booking an appointment ---------- */
void openBooking(String clinicId, {String? vet}) {
  final c = st.clinicById(clinicId);
  if (c == null) return;
  if (!st.canBook(c)) return toast('Цаг захиалахын тулд нэвтэрч, интернэтэд холбогдсон байх хэрэгтэй.');
  openSheet('booking', (_) => _Booking(c: c, vet: vet));
}

class _Booking extends StatefulWidget {
  const _Booking({required this.c, this.vet});
  final Map<String, dynamic> c;
  final String? vet;
  @override
  State<_Booking> createState() => _BookingState();
}

class _BookingState extends State<_Booking> {
  late final pets = st.cloudPets();
  late final vets = st.vets.where((v) => v['clinic_id'] == widget.c['id']).toList();
  late final days = [for (var i = 0; i < 14; i++) addDays(todayStr(), i)];
  late String pet = (pets.where((p) => p.id == st.cur).firstOrNull ?? pets.first).id;
  late String? vet = widget.vet;
  String day = todayStr();
  String? at;
  List<String>? slots; // null = loading
  bool slotErr = false, busy = false, badPhone = false;
  final reason = TextEditingController();
  late final phone = TextEditingController(text: fmtPhone(st.user?.phone ?? ''));

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    reason.dispose();
    phone.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      at = null;
      slots = null;
      slotErr = false;
    });
    final want = '$day|$vet';
    try {
      final r = await sb.rpc('free_slots', params: {'p_clinic': widget.c['id'], 'p_vet': vet, 'p_day': day});
      if (!mounted || want != '$day|$vet') return; // another day was picked meanwhile
      setState(() => slots = [for (final x in (r as List? ?? [])) hm(x is Map ? x['free_slots'] : x)]);
    } catch (_) {
      if (!mounted || want != '$day|$vet') return;
      setState(() {
        slots = const [];
        slotErr = true;
      });
    }
  }

  Future<void> go() async {
    if (!phoneOk(phone.text)) return setState(() => badPhone = true);
    if (at == null) return;
    setState(() => busy = true);
    final c = widget.c;
    try {
      final a = await sb.rpc('book_appointment', params: {'p_clinic': c['id'], 'p_vet': vet, 'p_pet': pet, 'p_day': day, 'p_at': at, 'p_reason': reason.text.trim(), 'p_phone': phone.text.trim()});
      final p = st.profiles.where((x) => x.id == pet).firstOrNull;
      final row = a is Map ? a : (a is List && a.isNotEmpty ? a.first as Map : {'day': day, 'at': at});
      closeSheet();
      toast('Цаг захиалагдлаа. Эмнэлэг баталгаажуулахыг хүлээнэ үү.');
      st.addNote('new', 'Цаг захиалагдлаа', '${p?.name ?? ''} · ${_s(c['name'])} · ${prettyDate(_s(row['day'])).substring(5)} ${hm(row['at'])}. Баталгаажихыг хүлээж байна.', action: 'tab:vets');
      await st.loadAppts();
      st.changed();
    } catch (e) {
      if (!mounted) return;
      setState(() => busy = false);
      final m = e.toString();
      toast(m.contains('slot taken')
          ? 'Энэ цагийг сая өөр хүн авчихлаа. Өөр цаг сонгоно уу.'
          : m.contains('too many')
              ? 'Хүлээгдэж буй 5 захиалга байна. Эхлээд тэдгээрийг баталгаажтал хүлээнэ үү.'
              : 'Захиалж чадсангүй. Дахин оролдоно уу.');
      load();
    }
  }

  Widget pick(String label, bool on, VoidCallback onTap, {Widget? leading}) => ZChip(label: label, on: on, onTap: onTap, leading: leading);

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    return SheetBody(title: 'Цаг захиалах', children: [
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(18)),
        child: Row(children: [
          IconTile(icon: 'clinic', fg: Z.navy, bg: Z.leaf, size: 38),
          const SizedBox(width: 10),
          Expanded(child: Text(_s(c['name']), style: Z.ui(size: 15, weight: FontWeight.w700, color: Z.pine))),
        ]),
      ),
      const Lbl('ТЭЖЭЭВЭР'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final p in pets) pick(p.name, p.id == pet, () => setState(() => pet = p.id), leading: PetPic(photo: p.photo, k: p.k, size: 24)),
      ]),
      if (vets.isNotEmpty) ...[
        const Lbl('ЭМЧ'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          pick('Аль ч эмч', vet == null, () {
            setState(() => vet = null);
            load();
          }),
          for (final v in vets)
            pick(_s(v['name']), vet == _s(v['id']), () {
              setState(() => vet = _s(v['id']));
              load();
            }),
        ]),
      ],
      const Lbl('ӨДӨР'),
      SizedBox(
        height: 84,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: days.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (_, i) {
            final p = parts(days[i]);
            final x = DateTime(p[0], p[1], p[2]);
            final on = days[i] == day;
            return Press(
              scale: .93,
              onTap: () {
                if (on) return;
                setState(() => day = days[i]);
                load();
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                width: 66,
                decoration: BoxDecoration(color: on ? Z.pine : Z.card, borderRadius: BorderRadius.circular(18)),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(i == 0 ? 'Өнөөдөр' : i == 1 ? 'Маргааш' : dayMn[x.weekday - 1], style: Z.ui(size: 10.5, weight: FontWeight.w700, color: on ? (Z.dark ? Z.navy : Z.lime) : Z.muted)),
                  Text('${x.day}', style: Z.ui(size: 22, weight: FontWeight.w800, color: on ? Z.onPine : Z.pine, height: 1.15)),
                  Text('${pad2(x.month)} сар', style: Z.ui(size: 10.5, color: on ? Z.onPine.withValues(alpha: .7) : Z.muted)),
                ]),
              ),
            );
          },
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Row(children: [
          Text('ЦАГ', style: Z.lbl()),
          const Spacer(),
          Text('${hm(c['open_time'] ?? '09:00')}–${hm(c['close_time'] ?? '18:00')}', style: Z.ui(size: 12, weight: FontWeight.w700, color: Z.muted)),
        ]),
      ),
      AnimatedSize(
        duration: const Duration(milliseconds: 300),
        curve: Z.ease,
        alignment: Alignment.topCenter,
        child: slots == null
            ? Padding(padding: EdgeInsets.all(18), child: Center(child: Spinner(color: Z.pine)))
            : slots!.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(slotErr ? 'Сул цагийг ачаалж чадсангүй.' : 'Энэ өдөр сул цаг алга. Өөр өдөр сонгоно уу.', style: Z.ui(size: 13.5, color: Z.muted)),
                  )
                : Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final t in slots!)
                      Press(
                        scale: .92,
                        onTap: () => setState(() => at = t),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          width: 72, height: 42,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: at == t ? Z.pine : Z.card, borderRadius: BorderRadius.circular(14)),
                          child: Text(t, style: Z.ui(size: 14.5, weight: FontWeight.w700, color: at == t ? Z.onPine : Z.pine)),
                        ),
                      ),
                  ]),
      ),
      const SizedBox(height: 16),
      ZField(label: 'Шалтгаан (заавал биш)', controller: reason, hint: 'Жишээ: Вакцин хийлгэх, ходоод өвдөж байна', maxLength: 300, lines: 2),
      ZField(
        label: 'Утас',
        controller: phone,
        keyboard: TextInputType.number,
        formatters: [PhoneFormatter()],
        bad: badPhone,
        error: '8 оронтой дугаар оруулна уу.',
        onChanged: (_) {
          if (badPhone) setState(() => badPhone = false);
        },
      ),
      const SizedBox(height: 8),
      ZButton('Цаг захиалах', icon: 'arrow', kind: BtnKind.book, busy: busy, onTap: at == null || busy ? null : go),
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Text('Эмнэлэг баталгаажуулмагц танд мэдэгдэл ирнэ.', textAlign: TextAlign.center, style: Z.ui(size: 12.5, color: Z.muted)),
      ),
    ]);
  }
}
