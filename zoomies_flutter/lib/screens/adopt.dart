import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../icons.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../week.dart';
import '../widgets/common.dart';
import '../widgets/hold_button.dart';
import '../widgets/place_card.dart';
import 'shell.dart';
import 'places_map.dart';
import 'vets.dart' show hasPlace, placeMap;

/* ---------- the "Үрчлэлт" tab: one search over animals and shelters, and a switch between the two lists ---------- */
String _s(Object? v) => (v ?? '').toString();
String _safeImg(Object? u) => RegExp(r'^https://').hasMatch(_s(u)) ? _s(u) : '';
Map<String, dynamic> shelterOf(Map a) => st.shelters.where((s) => s['id'] == a['shelter_id']).firstOrNull ?? const {};
List<Map<String, dynamic>> animalsOf(Map s) => st.adopt.where((a) => a['shelter_id'] == s['id']).toList();
Map<String, dynamic>? _myReq(Map a) => st.myReqs.where((r) => r['adoption_id'] == a['id'] && r['status'] != 'declined').firstOrNull;
String _where(Map s) => [s['district'], s['address']].map(_s).where((x) => x.isNotEmpty).join(', ');

class AdoptTab extends StatefulWidget {
  const AdoptTab({super.key});
  @override
  State<AdoptTab> createState() => _AdoptTabState();
}

class _AdoptTabState extends State<AdoptTab> {
  String view = 'animals', q = '', filter = 'all';
  bool mapView = true;

  // the header keeps its place when the tab switches between the map and the list, so the switch slides instead of jumping
  final headKey = GlobalKey();
  final ctl = TextEditingController();

  bool hit(List<Object?> parts) => q.isEmpty || parts.map(_s).join(' ').toLowerCase().contains(q);

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: st, builder: (_, _) => body());

  Widget body() {
    final animals = st.adopt.where((a) => hit([a['name'], a['breed'], a['age'], a['sex'], st.petBy(_s(a['kind'])).n, shelterOf(a)['name']])).toList();
    final shelters = st.shelters.where((s) => hit([s['name'], s['district'], s['address'], s['description'], ...animalsOf(s).map((a) => a['name'])])).toList();
    final kinds = st.petTypes.where((p) => animals.any((a) => a['kind'] == p.k)).toList();
    if (filter != 'all' && !kinds.any((k) => k.k == filter)) filter = 'all';
    // animals of a featured shelter come first
    final list = st.featFirst(animals.where((a) => filter == 'all' || a['kind'] == filter).toList(), (a) => shelterOf(a));
    final onMap = view == 'shelters' && mapView;
    final head = KeyedSubtree(
      key: headKey,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TabHeader(
        hi: 'Асрамжийн газраас',
        title: 'Үрчлэлт',
        trailing: view == 'shelters' ? CircleBtn(icon: mapView ? 'menu' : 'map', label: mapView ? 'Жагсаалтаар харах' : 'Газрын зургаар харах', onTap: () => setState(() => mapView = !mapView)) : null,
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
                  decoration: InputDecoration.collapsed(hintText: 'Амьтан, асрамжийн газар хайх…', hintStyle: Z.ui(size: 15, color: Z.muted.withValues(alpha: .7))),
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
            items: [('animals', 'Амьтан${st.adopt.isNotEmpty ? ' · ${animals.length}' : ''}'), ('shelters', 'Асрамжийн газар${st.shelters.isNotEmpty ? ' · ${shelters.length}' : ''}')],
            value: view,
            onChanged: (v) {
              setState(() => view = v);
              final c = tabScroll['adopt']!;
              if (c.hasClients) c.animateTo(0, duration: const Duration(milliseconds: 450), curve: Z.ease);
            },
          ),
        ]),
      ),
    ]));
    if (onMap) {
      return PlacesMap(
        items: st.featFirst(shelters),
        icon: 'home',
        head: head,
        headH: MediaQuery.of(context).padding.top + 210,
        emptyTitle: st.shelters.isEmpty ? 'Удахгүй нэмэгдэнэ' : 'Илэрц олдсонгүй',
        emptyText: st.shelters.isEmpty ? 'Асрамжийн газруудын мэдээлэл энд гарч ирнэ.' : 'Өөр үгээр хайж үзээрэй.',
        view: (s) => (photo: _safeImg(s['photo']), sub: _where(s), score: ScoreLine('shelter', s['id'], top: 0), status: placePill('${animalsOf(s).length} амьтан үрчлүүлнэ'), canGo: hasPlace(s), phone: _s(s['phone'])),
        onOpen: (s) => openShelter(_s(s['id'])),
        onGo: (s) => placeMap(s),
      );
    }
    return TabScroll(
      tab: 'adopt',
      onRefresh: () async {
        await Future.wait([st.refreshCatalog(), st.loadMyReqs()]);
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
              child: view == 'animals'
                  ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      if (animals.isNotEmpty)
                        SizedBox(
                          height: 38,
                          child: ListView(scrollDirection: Axis.horizontal, children: [
                            ZChip(label: 'Бүгд · ${animals.length}', on: filter == 'all', onTap: () => setState(() => filter = 'all')),
                            for (final p in kinds) ...[const SizedBox(width: 8), ZChip(label: p.n, on: filter == p.k, leading: PetTypePic(p.k), onTap: () => setState(() => filter = p.k))],
                          ]),
                        ),
                      const SizedBox(height: 14),
                      if (list.isEmpty)
                        st.adopt.isEmpty
                            ? const EmptyNote(icon: 'paw', title: 'Одоогоор үрчлүүлэх амьтан алга', text: 'Асрамжийн газрууд шинэ гэр хайж буй амьтдаа нэмэхэд энд гарч ирнэ.')
                            : const EmptyNote(icon: 'search', title: 'Илэрц олдсонгүй', text: 'Өөр үгээр хайж үзээрэй.')
                      else
                        AdGrid(list),
                    ])
                  : shelters.isEmpty
                      ? (st.shelters.isEmpty
                          ? const EmptyNote(icon: 'home', title: 'Удахгүй нэмэгдэнэ', text: 'Асрамжийн газруудын мэдээлэл энд гарч ирнэ.')
                          : const EmptyNote(icon: 'search', title: 'Илэрц олдсонгүй', text: 'Өөр үгээр хайж үзээрэй.'))
                      : Column(children: [for (final (i, s) in st.featFirst(shelters).indexed) _ShelterCard(s, i)]),
            ),
          ),
        ),
      ],
    );
  }
}

/// two animal cards a row (the adoption grid and a shelter's own page use the same one)
class AdGrid extends StatelessWidget {
  const AdGrid(this.list, {super.key});
  final List<Map<String, dynamic>> list;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, c) {
        final w = (c.maxWidth - 12) / 2;
        return Wrap(spacing: 12, runSpacing: 12, children: [for (final (i, a) in list.indexed) SizedBox(width: w, child: _AdCard(a, i))]);
      });
}

class _AdPic extends StatelessWidget {
  _AdPic(this.a, {Color? bg}) : bg = bg ?? Z.limeSoft;
  final Map a;
  final Color bg;
  @override
  Widget build(BuildContext context) {
    final url = _safeImg(a['photo']);
    return Container(
      color: bg,
      alignment: Alignment.center,
      child: url.isNotEmpty ? SizedBox.expand(child: netOrData(url)) : FractionallySizedBox(widthFactor: .62, heightFactor: .7, child: PetTypePic(_s(a['kind']))),
    );
  }
}

Widget _badge(String t, Color c) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(99)),
      child: Text(t, style: Z.ui(size: 10.5, weight: FontWeight.w800, color: Z.onPine)),
    );

class _AdCard extends StatelessWidget {
  const _AdCard(this.a, this.i);
  final Map<String, dynamic> a;
  final int i;
  @override
  Widget build(BuildContext context) {
    final sh = shelterOf(a), feat = st.featOn(sh), mine = _myReq(a);
    return Rise(
      delay: min(i, 10) * 50,
      child: Press(
        scale: .97,
        onTap: () => openAdopt(_s(a['id'])),
        // white card; the photo sits on a pastel panel, the facts are small pills under the name
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(26), border: feat ? Border.all(color: Z.orange.withValues(alpha: .55), width: 2) : null),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: AspectRatio(
                aspectRatio: 1,
                child: Stack(fit: StackFit.expand, children: [
                  _AdPic(a, bg: (i ~/ 2 + i % 2).isEven ? Z.limeSoft : Z.blueSoft),
                  Positioned(
                    left: 8, top: 8,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (a['status'] == 'reserved') _badge('Захиалгатай', Z.orangeDeep),
                      if (mine != null) ...[const SizedBox(height: 4), _badge('Хүсэлт илгээсэн', Z.pine)],
                    ]),
                  ),
                ]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 10, 6, 4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_s(a['name']), maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 16, weight: FontWeight.w800, color: Z.pine, spacing: -.3)),
                const SizedBox(height: 6),
                Wrap(spacing: 5, runSpacing: 5, children: [
                  for (final x in [st.petBy(_s(a['kind'])).n, _s(a['sex']), _s(a['age'])].where((x) => x.isNotEmpty))
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(color: Z.mint, borderRadius: BorderRadius.circular(99)),
                      child: Text(x, style: Z.ui(size: 11, weight: FontWeight.w700, color: Z.pine)),
                    ),
                ]),
                const SizedBox(height: 6),
                Row(children: [
                  Ico('home', size: 12, color: Z.muted),
                  const SizedBox(width: 4),
                  Expanded(child: Text(_s(sh['name']), maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 11.5, weight: FontWeight.w600, color: Z.muted))),
                ]),
                if (feat) const Padding(padding: EdgeInsets.only(top: 6), child: FeatPill()),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _ShelterCard extends StatelessWidget {
  const _ShelterCard(this.s, this.i);
  final Map<String, dynamic> s;
  final int i;
  @override
  Widget build(BuildContext context) {
    final where = _where(s), url = _safeImg(s['photo']), feat = st.featOn(s);
    return Rise(
      delay: min(i, 8) * 50,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Press(
          scale: .98,
          onTap: () => openShelter(_s(s['id'])),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(26), border: feat ? Border.all(color: Z.orange.withValues(alpha: .55), width: 2) : null),
            child: Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: Container(width: 70, height: 70, color: Z.mint, alignment: Alignment.center, child: url.isNotEmpty ? SizedBox.expand(child: netOrData(url)) : Ico('home', size: 30, color: Z.pine)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (feat) const FeatPill(),
                  Text(_s(s['name']), maxLines: 2, overflow: TextOverflow.ellipsis, style: Z.ui(size: 15.5, weight: FontWeight.w700, color: Z.pine)),
                  if (where.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Row(children: [
                        Ico('pin', size: 13, color: Z.muted),
                        const SizedBox(width: 4),
                        Expanded(child: Text(where, maxLines: 2, overflow: TextOverflow.ellipsis, style: Z.ui(size: 12.5, color: Z.muted))),
                      ]),
                    ),
                  ScoreLine('shelter', s['id']),
                  const SizedBox(height: 6),
                  Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: Z.leaf, borderRadius: BorderRadius.circular(99)), child: Text('${animalsOf(s).length} амьтан', style: Z.ui(size: 11, weight: FontWeight.w700, color: Z.navy))),
                ]),
              ),
              if (_s(s['phone']).isNotEmpty) ...[
                const SizedBox(width: 8),
                Semantics(
                  button: true,
                  label: '${_s(s['name'])} руу залгах',
                  child: Press(
                    scale: .85,
                    onTap: () => openUrl(telHref(_s(s['phone']))),
                    child: Container(width: 42, height: 42, decoration: const BoxDecoration(color: Z.leaf, shape: BoxShape.circle), alignment: Alignment.center, child: Ico('phone', size: 19, color: Z.navy)),
                  ),
                ),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

Widget _actions(Map s, VoidCallback back) => (_s(s['phone']).isEmpty && !hasPlace(s))
    ? const SizedBox.shrink()
    : Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Row(children: [
          if (_s(s['phone']).isNotEmpty) Expanded(child: ZButton('Залгах', icon: 'phone', onTap: () => openUrl(telHref(_s(s['phone']))))),
          if (_s(s['phone']).isNotEmpty && hasPlace(s)) const SizedBox(width: 10),
          if (hasPlace(s)) Expanded(child: ZButton('Газрын зураг', icon: 'map', kind: BtnKind.ghost, onTap: () => placeMap(s, back: back))),
        ]),
      );

/* ---------- a shelter's page: picture, where it is, call / map, and its animals ---------- */
void openShelter(String id) {
  if (st.shelters.where((x) => x['id'] == id).isEmpty) return toast('Энэ асрамжийн газрын мэдээлэл шинэчлэгдсэн байна.');
  openSheet('shelter', (_) => ListenableBuilder(
        listenable: st,
        builder: (_, _) {
          final s = st.shelters.where((x) => x['id'] == id).firstOrNull;
          if (s == null) return const SheetBody(title: 'Асрамжийн газар', children: [EmptyNote(icon: 'home', title: 'Мэдээлэл шинэчлэгдсэн', text: 'Энэ асрамжийн газрын мэдээлэл өөрчлөгдсөн байна.')]);
          final list = animalsOf(s), url = _safeImg(s['photo']), where = _where(s);
          return SheetBody(title: 'Асрамжийн газар', children: [
            PlaceCard(kind: 'shelter', row: s, photo: url, icon: 'home', about: _s(s['description']), extra: ('pawF', list.length, 'амьтан үрчлүүлнэ')),
            if (where.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Row(children: [Ico('pin', size: 15, color: Z.muted), const SizedBox(width: 6), Expanded(child: Text(where, style: Z.ui(size: 13.5, color: Z.muted)))]),
              ),
            if (weekOf(s) != null)
              Padding(
                padding: EdgeInsets.only(top: where.isEmpty ? 14 : 8),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(padding: const EdgeInsets.only(top: 2), child: Ico('clock', size: 15, color: Z.muted)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_s(s['hours']), style: Z.ui(size: 13.5, color: Z.muted, height: 1.4)),
                      const SizedBox(height: 6),
                      ?openStatus(s),
                    ]),
                  ),
                ]),
              ),
            _actions(s, () => openShelter(id)),
            Lbl('ҮРЧЛҮҮЛЭХ АМЬТАД · ${list.length}'),
            if (list.isEmpty) Text('Одоогоор үрчлүүлэх амьтан алга.', style: Z.ui(size: 13.5, color: Z.muted)) else AdGrid(list),
          ]);
        },
      ));
}

/* ---------- one animal, and the adoption request ---------- */
void openAdopt(String id) {
  if (st.adopt.where((x) => x['id'] == id).isEmpty) return toast('Энэ амьтан аль хэдийн шинэ гэртэй болсон байна.');
  openSheet('adopt', (_) => _AdoptSheet(id: id));
}

class _AdoptSheet extends StatefulWidget {
  const _AdoptSheet({required this.id});
  final String id;
  @override
  State<_AdoptSheet> createState() => _AdoptSheetState();
}

class _AdoptSheetState extends State<_AdoptSheet> {
  late final name = TextEditingController(text: st.user?.name ?? '');
  late final phone = TextEditingController(text: fmtPhone(st.user?.phone ?? ''));
  final msg = TextEditingController();
  bool busy = false, badName = false, badPhone = false;

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    msg.dispose();
    super.dispose();
  }

  Future<void> send(Map a, Map s) async {
    final n = name.text.trim();
    if (n.isEmpty) return setState(() => badName = true);
    if (!phoneOk(phone.text)) return setState(() => badPhone = true);
    setState(() => busy = true);
    try {
      await sb.from('adoption_requests').insert({'adoption_id': a['id'], 'name': n, 'phone': phone.text.trim(), 'message': msg.text.trim()});
    } catch (e) {
      if (!mounted) return;
      setState(() => busy = false);
      return toast(RegExp('duplicate|unique', caseSensitive: false).hasMatch(e.toString()) ? 'Та энэ амьтанд хүсэлт илгээсэн байна.' : 'Илгээж чадсангүй. Дахин оролдоно уу.');
    }
    await st.loadMyReqs();
    if (mounted) setState(() => busy = false);
    toast('${_s(a['name'])}-г үрчлэх хүсэлт илгээгдлээ!');
    st.addNote('friend', 'Үрчлэх хүсэлт илгээгдлээ', '${_s(a['name'])} · ${_s(s['name'])}. Асрамжийн газар тантай холбогдоно.', action: 'tab:adopt');
    st.changed();
  }

  Future<void> withdraw(Map mine) async {
    try {
      await sb.from('adoption_requests').delete().eq('id', mine['id']);
    } catch (_) {
      return toast('Цуцалж чадсангүй. Дахин оролдоно уу.');
    }
    await st.loadMyReqs();
    st.changed();
    toast('Хүсэлтээ цуцаллаа.');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: st, builder: (_, _) {
        final a = st.adopt.where((x) => x['id'] == widget.id).firstOrNull;
        if (a == null) return const SheetBody(title: 'Үрчлэлт', children: [EmptyNote(icon: 'heart', title: 'Шинэ гэртэй болсон', text: 'Энэ амьтан аль хэдийн шинэ гэртэй болсон байна.')]);
        return body(a);
      });

  Widget body(Map<String, dynamic> a) {
    final s = shelterOf(a), mine = _myReq(a), where = _where(s);
    final facts = [('Төрөл', st.petBy(_s(a['kind'])).n), ('Хүйс', _s(a['sex'])), ('Нас', _s(a['age'])), ('Үүлдэр', _s(a['breed']))].where((x) => x.$2.isNotEmpty).toList();
    Widget tag(String icon, String t, [Color? c]) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(99)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [if (icon.isNotEmpty) ...[Ico(icon, size: 15, color: c ?? Z.pine), const SizedBox(width: 5)], Text(t, style: Z.ui(size: 13, weight: FontWeight.w700, color: c ?? Z.pine))]),
        );
    return SheetBody(title: _s(a['name']), children: [
      ClipRRect(borderRadius: BorderRadius.circular(26), child: AspectRatio(aspectRatio: 4 / 3, child: _AdPic(a))),
      const SizedBox(height: 12),
      // the facts in one pastel strip: an icon in a white circle, what it is, and the value
      Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        decoration: BoxDecoration(color: Z.limeSoft, borderRadius: BorderRadius.circular(24)),
        child: Row(children: [
          for (final (k, v) in facts)
            Expanded(
              child: Column(children: [
                Container(
                  width: 44, height: 44,
                  decoration: BoxDecoration(color: Z.card, shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: Ico(switch (k) { 'Төрөл' => 'paw', 'Хүйс' => 'heart', 'Нас' => 'cal', _ => 'tag' }, size: 19, color: Z.pine),
                ),
                const SizedBox(height: 6),
                Text(k, style: Z.ui(size: 11, weight: FontWeight.w600, color: Z.muted)),
                Text(v, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 13.5, weight: FontWeight.w800, color: Z.pine)),
              ]),
            ),
        ]),
      ),
      if (a['vaccinated'] == true || a['sterilized'] == true || a['status'] == 'reserved')
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Wrap(spacing: 6, runSpacing: 6, children: [
            if (a['vaccinated'] == true) tag('syringe', 'Вакцинжуулсан'),
            if (a['sterilized'] == true) tag('scissors', 'Ариутгасан'),
            if (a['status'] == 'reserved') tag('', 'Захиалгатай', Z.orangeDeep),
          ]),
        ),
      if (_s(a['description']).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_s(a['description']), style: Z.ui(size: 14, height: 1.5))),
      const Lbl('АСРАМЖИЙН ГАЗАР'),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(24)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [Ico('home', size: 17, color: Z.pine), const SizedBox(width: 6), Expanded(child: Text(_s(s['name']), style: Z.ui(size: 15, weight: FontWeight.w700, color: Z.pine)))]),
          if (where.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(children: [Ico('pin', size: 14, color: Z.muted), const SizedBox(width: 6), Expanded(child: Text(where, style: Z.ui(size: 13, color: Z.muted)))]),
            ),
          _actions(s, () => openAdopt(widget.id)),
          if (s['id'] != null && animalsOf(s).length > 1)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Center(child: TextLink('Энэ газрын бүх амьтад · ', bold: '${animalsOf(s).length}', onTap: () => openShelter(_s(s['id'])))),
            ),
        ]),
      ),
      if (mine != null) _state(mine) else if (!st.hasSvc || !st.cloudOn) _signInNote() else ..._form(a, s),
    ]);
  }

  Widget _signInNote() => Padding(
        padding: const EdgeInsets.only(top: 18),
        child: Text('Үрчлэх хүсэлт илгээхийн тулд нэвтэрч, интернэтэд холбогдоно уу.', textAlign: TextAlign.center, style: Z.ui(size: 13, color: Z.muted, height: 1.45)),
      );

  Widget _state(Map mine) {
    final (lab, col) = reqStatus[mine['status']] ?? ('Хүсэлт илгээсэн', 0xFF070F36);
    final c = Color(col);
    final sent = DateTime.tryParse(_s(mine['created_at']))?.toLocal();
    return Container(
      margin: const EdgeInsets.only(top: 18),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: c.withValues(alpha: .1), borderRadius: BorderRadius.circular(20), border: Border.all(color: c.withValues(alpha: .35), width: 1.5)),
      child: Column(children: [
        Text(lab, style: Z.ui(size: 16, weight: FontWeight.w800, color: c)),
        const SizedBox(height: 4),
        Text('${sent != null ? prettyDate(ymd(sent)) : ''}-нд илгээсэн. Асрамжийн газар тантай холбогдоно.', textAlign: TextAlign.center, style: Z.ui(size: 13, color: Z.muted, height: 1.4)),
        if (mine['status'] == 'new') Padding(padding: const EdgeInsets.only(top: 8), child: HoldButton('Хүсэлтийг барьж цуцлах', small: true, onHold: () => withdraw(mine))),
      ]),
    );
  }

  List<Widget> _form(Map a, Map s) => [
        const Lbl('ҮРЧЛЭХ ХҮСЭЛТ'),
        ZField(label: 'Таны нэр', controller: name, maxLength: 40, bad: badName, error: 'Нэрээ оруулна уу.', onChanged: (_) {
          if (badName) setState(() => badName = false);
        }),
        ZField(label: 'Утас', controller: phone, keyboard: TextInputType.number, formatters: [PhoneFormatter()], bad: badPhone, error: '8 оронтой дугаар оруулна уу.', onChanged: (_) {
          if (badPhone) setState(() => badPhone = false);
        }),
        ZField(label: 'Өөрийнхөө тухай (заавал биш)', controller: msg, hint: 'Жишээ: Хашаа байшинд амьдардаг, өмнө нь нохой тэжээж байсан.', maxLength: 500, lines: 3),
        const SizedBox(height: 6),
        ZButton('Үрчлэх хүсэлт илгээх', icon: 'arrow', kind: BtnKind.book, busy: busy, onTap: busy ? null : () => send(a, s)),
      ];
}
