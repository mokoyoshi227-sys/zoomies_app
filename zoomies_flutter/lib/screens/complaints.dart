import 'package:material_ui/material_ui.dart';

import '../icons.dart';
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import '../widgets/hold_button.dart';
import '../widgets/photo_page.dart';
import 'chats.dart' show chatRoute, chatTime;
import 'home.dart' show openViewer, pickPhoto;

/* ---------- a complaint about a vet or a clinic (supabase/complaints.sql): writing one, following it, and the clinic's side ----------
   It is private: only who wrote it, that clinic and the admin see it. Who is at fault is not decided here, so the words stay neutral. */
String _s(Object? v) => (v ?? '').toString();

void openComplain(String kind, String id) => navKey.currentState?.push(chatRoute(ComplainPage(kind: kind, id: id)));
void openComplaints({bool clinic = false}) => navKey.currentState?.push(chatRoute(ComplaintsPage(clinic: clinic)));
void openComplaint(String id, {bool clinic = false}) => navKey.currentState?.push(chatRoute(ComplaintPage(id, clinic: clinic)));

/// the line at the end of a vet's or a clinic's page
List<Widget> complainRow(String kind, String id) => !st.canComplain(kind, id)
    ? const []
    : [
        const SizedBox(height: 12),
        Divider(height: 1, color: Z.line),
        const SizedBox(height: 8),
        FactRow('flag', 'Гомдол гаргах', onTap: () => openComplain(kind, id)),
      ];

/// the dark page needs lighter letters
int _ink(int c) => !Z.dark ? c : const {0xFF070F36: 0xFFBEF0FF, 0xFF4A5FD9: 0xFF9FB0FF, 0xFF2E7D32: 0xFF7FD184, 0xFFC7361B: 0xFFFF9A85, 0xFF5B6380: 0xFFA9B1CC}[c] ?? c;
Widget _status(Map c, bool clinic) {
  final s = complaintStatus[c['status']] ?? complaintStatus['new']!;
  return StatusPill(clinic ? s.$2 : s.$1, _ink(clinic && c['status'] == 'new' ? 0xFFC7361B : s.$3));
}

/// how far it has come, and when it was sent; a dot while there is news in it
Widget _top(Map c, bool clinic) => Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 6, children: [
      _status(c, clinic),
      Row(mainAxisSize: MainAxisSize.min, children: [
        if (!clinic && st.complaintNew(c)) Container(width: 9, height: 9, margin: const EdgeInsets.only(right: 7), decoration: const BoxDecoration(color: Z.orange, shape: BoxShape.circle)),
        Text(chatTime(parseTime(_s(c['created_at']))), style: Z.ui(size: 12, weight: FontWeight.w600, color: Z.muted)),
      ]),
    ]);

String _about(Map c) => [_s(c['vet_name']), _s(c['clinic_name'])].where((x) => x.isNotEmpty).join(' · ');

/// to my complaints (profile), or to those about my clinic (its page)
class ComplaintsRow extends StatelessWidget {
  const ComplaintsRow({super.key, this.clinic = false});
  final bool clinic;
  @override
  Widget build(BuildContext context) {
    final list = clinic ? st.clinicComplaints : st.complaints, wait = st.complaintsWaiting, news = st.complaintNews;
    return Press(
      scale: .98,
      onTap: () {
        closeSheet();
        openComplaints(clinic: clinic);
      },
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(clinic ? 24 : 18)),
        child: Row(children: [
          IconTile(icon: 'flag', fg: Z.pine, bg: Z.leafSoft, size: 42),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(clinic ? 'Ирсэн гомдол' : 'Миний гомдол', style: Z.ui(size: 14.5, weight: FontWeight.w700, color: Z.pine)),
              Text(clinic ? (wait > 0 ? '$wait гомдол хариу хүлээж байна' : 'Нийт ${list.length} гомдол') : _about(list.first), maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 12.5, color: Z.muted)),
            ]),
          ),
          if (clinic && wait > 0) StatusPill('$wait шинэ', _ink(0xFFC7361B)) else if (!clinic && news > 0) StatusPill('Шинэ мэдээ', _ink(0xFF4A5FD9)),
          const SizedBox(width: 6),
          RotatedBox(quarterTurns: 2, child: Ico('back', size: 16, color: Z.muted)),
        ]),
      ),
    );
  }
}

/// a page with its name on top
class _Page extends StatelessWidget {
  const _Page({required this.title, required this.children, this.onRefresh});
  final String title;
  final List<Widget> children;
  final Future<void> Function()? onRefresh;
  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    Widget list = SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      padding: EdgeInsets.fromLTRB(16, 4, 16, 28 + pad.bottom),
      child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 608), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children))),
    );
    if (onRefresh != null) list = RefreshIndicator(color: Z.pine, onRefresh: onRefresh!, child: list);
    return Scaffold(
      backgroundColor: Z.mint,
      body: Column(children: [
        Padding(
          padding: EdgeInsets.fromLTRB(16, pad.top + 12, 16, 12),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 608),
              child: Row(children: [
                CircleBtn(icon: 'left', label: 'Буцах', onTap: () => Navigator.of(context).maybePop()),
                const SizedBox(width: 12),
                Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 22, weight: FontWeight.w800, color: Z.pine, spacing: -.6))),
              ]),
            ),
          ),
        ),
        Expanded(child: list),
      ]),
    );
  }
}

class _Box extends StatelessWidget {
  const _Box({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(24)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );
}

/* ---------- writing one ---------- */
class ComplainPage extends StatefulWidget {
  const ComplainPage({super.key, required this.kind, required this.id});

  /// 'vet' or 'clinic'
  final String kind, id;

  /// what was written and not sent, by place, until the app is closed: going back by mistake loses nothing
  static final Map<String, String> drafts = {};
  @override
  State<ComplainPage> createState() => _ComplainPageState();
}

class _ComplainPageState extends State<ComplainPage> {
  final sendId = uuid(); // sending again after a broken line does not make a second one
  late final row = widget.kind == 'vet' ? st.vetById(widget.id) : st.clinicById(widget.id);
  late final clinic = widget.kind == 'vet' ? st.clinicById(row?['clinic_id']) : row;
  late final vets = widget.kind == 'vet' ? const <Map<String, dynamic>>[] : st.vets.where((v) => v['clinic_id'] == widget.id).toList();
  late final pets = st.cloudPets();

  /// my last visit there through the app: its pet, vet and day are filled in
  late final visit = st.appts
      .where((a) => a['clinic_id'] == clinic?['id'] && clinic != null && const ['confirmed', 'done'].contains(a['status']) && _s(a['day']).compareTo(todayStr()) <= 0 && (widget.kind != 'vet' || a['vet_id'] == widget.id))
      .lastOrNull;
  late String? vet = vets.any((v) => v['id'] == visit?['vet_id']) ? _s(visit!['vet_id']) : null;
  late String? pet = pets.any((p) => p.id == visit?['pet_id']) ? _s(visit!['pet_id']) : (pets.length == 1 ? pets.first.id : null);
  late bool other = pets.isEmpty;
  late String day = visit == null ? todayStr() : _s(visit!['day']);
  String what = '';
  final petName = TextEditingController();
  late final text = TextEditingController(text: ComplainPage.drafts[widget.id]);
  late final phone = TextEditingController(text: fmtPhone(st.user?.phone ?? ''));
  final photos = <({String src, String path})>[];
  final bad = <String>{};
  int tries = 0;
  bool adding = false, busy = false, sent = false;
  final _petKey = GlobalKey(), _whatKey = GlobalKey(), _textKey = GlobalKey(), _phoneKey = GlobalKey();

  @override
  void dispose() {
    if (!sent) st.complaintDrop([for (final p in photos) p.path]);
    for (final c in [petName, text, phone]) {
      c.dispose();
    }
    super.dispose();
  }

  void touch(String k) => setState(() => bad.remove(k));

  Future<void> addPhoto() async {
    final src = await pickPhoto(max: 1600);
    if (src == null || !mounted) return;
    setState(() => adding = true);
    try {
      final path = await st.complaintUpload(src);
      if (!mounted) return st.complaintDrop([path]);
      photos.add((src: src, path: path));
    } catch (_) {
      st.toast('Зургийг хавсаргаж чадсангүй. Дахин оролдоно уу.');
    }
    if (mounted) setState(() => adding = false);
  }

  Future<void> send() async {
    setState(() {
      tries++;
      bad
        ..clear()
        ..addAll([
          if (other ? petName.text.trim().isEmpty : pet == null) 'pet',
          if (what.isEmpty) 'what',
          if (text.text.trim().length < 20) 'text',
          if (!phoneOk(phone.text)) 'phone',
        ]);
    });
    if (bad.isNotEmpty) {
      final k = {'pet': _petKey, 'what': _whatKey, 'text': _textKey, 'phone': _phoneKey}[bad.first]!;
      if (k.currentContext != null) Scrollable.ensureVisible(k.currentContext!, duration: const Duration(milliseconds: 350), curve: Z.ease, alignment: .1);
      return st.toast('Улаанаар тэмдэглэсэн хэсгийг бөглөнө үү.');
    }
    FocusScope.of(context).unfocus();
    setState(() => busy = true);
    final asVet = widget.kind == 'vet' || vet != null;
    final err = await st.sendComplaint(
      id: sendId, kind: asVet ? 'vet' : 'clinic', place: widget.kind == 'vet' ? widget.id : vet ?? widget.id,
      pet: other ? null : pet, petName: other ? petName.text.trim() : '', what: what, day: day, body: text.text.trim(), phone: phone.text.trim(), photos: [for (final p in photos) p.path],
    );
    if (err == null) {
      sent = true;
      ComplainPage.drafts.remove(widget.id);
    }
    if (!mounted) return;
    setState(() => busy = false);
    st.toast(err ?? 'Гомдлыг илгээлээ. Хариу ирэхэд танд мэдэгдэнэ.');
    if (err == null) navKey.currentState?.pushReplacement(chatRoute(ComplaintPage(sendId)));
  }

  Widget red(String k, String t) => bad.contains(k) ? Padding(padding: const EdgeInsets.only(top: 7, left: 2), child: Text(t, style: Z.ui(size: 12, weight: FontWeight.w600, color: Z.dangerInk))) : const SizedBox.shrink();

  @override
  Widget build(BuildContext context) {
    if (row == null) {
      return const _Page(title: 'Гомдол гаргах', children: [EmptyNote(icon: 'clinic', title: 'Мэдээлэл шинэчлэгдсэн', text: 'Энэ хуудас өөрчлөгдсөн байна. Жагсаалтаас дахин сонгоно уу.')]);
    }
    return _Page(title: 'Гомдол гаргах', children: [
      _Box(children: [
        Row(children: [
          IconTile(icon: widget.kind == 'vet' ? 'steth' : 'clinic', fg: Z.pine, bg: Z.leafSoft, size: 42),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_s(row!['name']), style: Z.ui(size: 16, weight: FontWeight.w800, color: Z.pine)),
              if (widget.kind == 'vet' && clinic != null) Text(_s(clinic!['name']), style: Z.ui(size: 13, color: Z.muted)),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 1), child: Ico('lock', size: 16, color: Z.muted)),
          const SizedBox(width: 8),
          Expanded(child: Text('Гомдол нийтэд харагдахгүй. Таны нэр, утас, бичсэн зүйлийг зөвхөн тухайн эмнэлэг болон Zoomies-ийн админ харна.', style: Z.ui(size: 13, color: Z.muted, height: 1.45))),
        ]),
      ]),
      if (vets.isNotEmpty) ...[
        const Lbl('Аль эмч вэ', top: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          ZChip(label: 'Эмнэлэг бүхэлдээ', on: vet == null, onTap: () => setState(() => vet = null)),
          for (final v in vets) ZChip(label: _s(v['name']), on: vet == _s(v['id']), onTap: () => setState(() => vet = _s(v['id']))),
        ]),
      ],
      Lbl('Аль амьтан вэ', key: _petKey),
      if (pets.isNotEmpty)
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final p in pets)
            ZChip(label: p.name, on: !other && p.id == pet, leading: PetPic(photo: p.photo, k: p.k, size: 24), onTap: () {
              pet = p.id;
              other = false;
              touch('pet');
            }),
          ZChip(label: 'Өөр амьтан', on: other, onTap: () {
            other = true;
            touch('pet');
          }),
        ]),
      if (other) Padding(padding: EdgeInsets.only(top: pets.isEmpty ? 0 : 12), child: ZField(key: ValueKey('p$tries'), label: 'Амьтны нэр', controller: petName, maxLength: 24, bad: bad.contains('pet'), error: 'Нэрийг нь бичнэ үү.', onChanged: (_) => touch('pet')))
      else red('pet', 'Амьтнаа сонгоно уу.'),
      Lbl('Юу болсон бэ', key: _whatKey, top: other ? 6 : 18),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final e in complaintWhat.entries)
          ZChip(label: e.value, on: what == e.key, onTap: () {
            what = e.key;
            touch('what');
          }),
      ]),
      red('what', 'Нэгийг нь сонгоно уу.'),
      const SizedBox(height: 18),
      DateField(label: 'Хэзээ болсон бэ', value: day, back: 5, onChanged: (v) => setState(() => day = v)),
      KeyedSubtree(
        key: _textKey,
        child: ZField(
          key: ValueKey('t$tries'), label: 'Болсон явдлаа бичнэ үү', controller: text, lines: 7, maxLength: 2000, caps: TextCapitalization.sentences,
          hint: 'Ямар шалтгаанаар очсон, ямар эмчилгээ хийсэн, дараа нь юу болсныг дарааллаар нь бичээрэй.',
          bad: bad.contains('text'), error: 'Арай дэлгэрэнгүй бичнэ үү (20-иос дээш тэмдэгт).',
          onChanged: (v) {
            ComplainPage.drafts[widget.id] = v;
            if (bad.contains('text')) touch('text');
          },
        ),
      ),
      const Lbl('Зураг, баримт (заавал биш)', top: 6),
      Wrap(spacing: 10, runSpacing: 10, children: [
        for (final p in photos)
          Stack(clipBehavior: Clip.none, children: [
            Press(onTap: () => openViewer(p.src, 'Хавсаргасан зураг'), child: ClipRRect(borderRadius: BorderRadius.circular(18), child: SizedBox(width: 76, height: 76, child: netOrData(p.src)))),
            Positioned(
              right: -7, top: -7,
              child: CircleBtn(icon: 'close', size: 30, label: 'Зургийг хасах', onTap: () {
                setState(() => photos.remove(p));
                st.complaintDrop([p.path]);
              }),
            ),
          ]),
        if (photos.length < 4)
          Semantics(
            button: true,
            label: 'Зураг нэмэх',
            child: Press(
              onTap: adding || busy ? null : addPhoto,
              child: Container(
                width: 76, height: 76,
                decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(18), border: Border.all(color: Z.line, width: 1.5)),
                alignment: Alignment.center,
                child: adding ? Spinner(color: Z.pine, size: 22) : Ico('camera', size: 26, color: Z.pine),
              ),
            ),
          ),
      ]),
      Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 18),
        child: Text('Эмчилгээний бичиг, шинжилгээний хариу, төлбөрийн баримт, амьтныхаа зургийг 4 хүртэл хавсаргана.', style: Z.ui(size: 12.5, color: Z.muted, height: 1.4)),
      ),
      KeyedSubtree(
        key: _phoneKey,
        child: ZField(key: ValueKey('n$tries'), label: 'Холбогдох утас', controller: phone, keyboard: TextInputType.number, formatters: [PhoneFormatter()], bad: bad.contains('phone'), error: '8 оронтой дугаар оруулна уу.', onChanged: (_) => touch('phone')),
      ),
      const SizedBox(height: 6),
      ZButton('Гомдол илгээх', icon: 'send', busy: busy, onTap: busy || adding ? null : send),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 0),
        child: Text('Zoomies хэн буруутайг тогтоодоггүй. Гомдлыг эмнэлэгт хүргэж, хариу өгөх явцыг хянана. Хохирлоо барагдуулах эсвэл мэргэжлийн дүгнэлт гаргуулах бол эрх бүхий байгууллагад хандаж болно. Баримтаа хадгалаарай.', style: Z.ui(size: 12.5, color: Z.muted, height: 1.5)),
      ),
    ]);
  }
}

/* ---------- the list ---------- */
class ComplaintsPage extends StatelessWidget {
  const ComplaintsPage({super.key, this.clinic = false});
  final bool clinic;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: st,
        builder: (context, _) {
          final list = [...clinic ? st.clinicComplaints : st.complaints];
          if (clinic) list.sort((a, b) => (st.complaintWaits(b) ? 1 : 0) - (st.complaintWaits(a) ? 1 : 0) != 0 ? (st.complaintWaits(b) ? 1 : 0) - (st.complaintWaits(a) ? 1 : 0) : _s(b['created_at']).compareTo(_s(a['created_at'])));
          return _Page(title: clinic ? 'Ирсэн гомдол' : 'Миний гомдол', onRefresh: st.loadComplaints, children: [
            if (list.isEmpty) EmptyNote(icon: 'flag', title: 'Гомдол алга', text: clinic ? 'Танай эмнэлгийн тухай гомдол ирвэл энд гарна.' : 'Эмч, эмнэлгийн хуудасны доод хэсгээс гомдол гаргаж болно.'),
            for (final c in list) _row(c),
          ]);
        },
      );

  Widget _row(Map<String, dynamic> c) => Press(
        key: ValueKey(c['id']),
        scale: .98,
        onTap: () => openComplaint(_s(c['id']), clinic: clinic),
        child: _Box(children: [
          _top(c, clinic),
          const SizedBox(height: 9),
          Text('${_s(c['pet_name'])} · ${complaintWhat[c['what']] ?? 'Бусад'}', style: Z.ui(size: 16, weight: FontWeight.w800, color: Z.pine)),
          const SizedBox(height: 2),
          Text(clinic ? [_s(c['vet_name']), _s(c['customer'])].where((x) => x.isNotEmpty).join(' · ') : _about(c), style: Z.ui(size: 13, color: Z.muted)),
          const SizedBox(height: 7),
          Text(_s(c['body']), maxLines: 2, overflow: TextOverflow.ellipsis, style: Z.ui(size: 13.5, color: Z.ink, height: 1.4)),
        ]),
      );
}

/* ---------- one of them ---------- */
class ComplaintPage extends StatefulWidget {
  const ComplaintPage(this.id, {super.key, this.clinic = false});
  final String id;

  /// seen by the clinic it is about
  final bool clinic;
  @override
  State<ComplaintPage> createState() => _ComplaintPageState();
}

class _ComplaintPageState extends State<ComplaintPage> {
  final answer = TextEditingController();
  bool busy = false, badAnswer = false, writing = false;

  Map<String, dynamic>? get c => (widget.clinic ? st.clinicComplaints : st.complaints).where((c) => c['id'] == widget.id).firstOrNull;

  @override
  void dispose() {
    answer.dispose();
    super.dispose();
  }

  Future<void> run(Future<String?> Function() f, String done) async {
    if (busy) return;
    setState(() => busy = true);
    final err = await f();
    if (mounted) {
      setState(() {
        busy = false;
        if (err == null) writing = false;
      });
    }
    st.toast(err ?? done);
  }

  void reply() {
    if (answer.text.trim().length < 5) return setState(() => badAnswer = true);
    FocusScope.of(context).unfocus();
    run(() => st.answerComplaint(widget.id, answer.text.trim()), 'Хариуг илгээлээ. Гомдол гаргасан хүнд мэдэгдлээ.');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: st, builder: (context, _) => _page(context));

  Widget _fact(String k, String v) => v.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 9),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 92, child: Text(k, style: Z.ui(size: 13, color: Z.muted, height: 1.4))),
            Expanded(child: Text(v, style: Z.ui(size: 13.5, weight: FontWeight.w700, color: Z.pine, height: 1.4))),
          ]),
        );

  Widget _said(String icon, String who, Object? at, String text) => _Box(children: [
        Row(children: [
          IconTile(icon: icon, fg: Z.pine, bg: Z.leafSoft, size: 36),
          const SizedBox(width: 10),
          Expanded(child: Text(who, style: Z.ui(size: 14.5, weight: FontWeight.w800, color: Z.pine))),
          if (at != null) Text(chatTime(parseTime(_s(at))), style: Z.ui(size: 12, weight: FontWeight.w600, color: Z.muted)),
        ]),
        const SizedBox(height: 10),
        SelectableText(text, style: Z.ui(size: 14.5, color: Z.ink, height: 1.5)),
      ]);

  Widget _page(BuildContext context) {
    final c = this.c, clinic = widget.clinic;
    if (c == null) {
      return const _Page(title: 'Гомдол', children: [EmptyNote(icon: 'flag', title: 'Гомдол олдсонгүй', text: 'Буцаан авсан эсвэл устгагдсан байна.')]);
    }
    if (!clinic) WidgetsBinding.instance.addPostFrameCallback((_) => mounted && st.cloudOn ? st.complaintSaw(c) : null);
    final open = complaintOpen(c), photos = [for (final p in (c['photos'] as List? ?? [])) _s(p)];
    final state = clinic || !open
        ? ''
        : c['reply'] != null || c['status'] == 'checking'
            ? ''
            : c['reached'] == false
                ? 'Энэ эмнэлэг апп дээр бүртгэлгүй тул гомдлыг Zoomies-ийн админ хүлээн авлаа.'
                : 'Гомдлыг эмнэлэг болон Zoomies-ийн админ хүлээн авлаа. Хариу ирэхэд танд мэдэгдэнэ.';
    return _Page(title: 'Гомдол №${c['number']}', onRefresh: st.loadComplaints, children: [
      _Box(children: [
        _top(c, clinic),
        const SizedBox(height: 10),
        Text('${_s(c['pet_name'])} · ${complaintWhat[c['what']] ?? 'Бусад'}', style: Z.ui(size: 19, weight: FontWeight.w800, color: Z.pine, spacing: -.4)),
        if (!clinic) _fact('Эмнэлэг', _s(c['clinic_name'])),
        _fact('Эмч', _s(c['vet_name'])),
        _fact('Болсон өдөр', c['day'] == null ? '' : prettyDate(_s(c['day']))),
        if (clinic) _fact('Гаргасан', _s(c['customer'])),
        _fact('Утас', fmtPhone(_s(c['phone']))),
        const SizedBox(height: 12),
        SelectableText(_s(c['body']), style: Z.ui(size: 14.5, color: Z.ink, height: 1.5)),
        if (photos.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final p in photos) _Photo(p, key: ValueKey(p))]),
        ],
        if (clinic) ...[const SizedBox(height: 14), ZButton('Залгах', icon: 'phone', kind: BtnKind.ghost, height: 46, onTap: () => openUrl(telHref(_s(c['phone']))))],
      ]),
      if (state.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(6, 4, 6, 12), child: Text(state, style: Z.ui(size: 13, color: Z.muted, height: 1.45))),
      if (c['reply'] != null) _said('clinic', clinic ? 'Танай хариу' : 'Эмнэлгийн хариу', c['reply_at'], _s(c['reply'])),
      if (c['note'] != null) _said('verified', 'Zoomies-ийн админ', c['note_at'], _s(c['note'])),
      if (busy)
        Padding(padding: const EdgeInsets.all(20), child: Center(child: Spinner(color: Z.pine)))
      else if (open && clinic)
        ..._clinicPart(c)
      else if (open) ...[
        const SizedBox(height: 8),
        if (c['reply'] != null || c['status'] == 'checking') ...[
          ZButton('Асуудал шийдэгдсэн', icon: 'check', onTap: () => run(() => st.closeComplaint(widget.id, 'solved'), 'Гомдлыг шийдвэрлэсэн гэж тэмдэглэлээ.')),
          const SizedBox(height: 10),
        ],
        HoldButton('Гомдлоо буцаан авах', note: 'Буцаан авбал эмнэлэгт харагдахаа болино.', onHold: () => run(() => st.closeComplaint(widget.id, 'withdrawn'), 'Гомдлоо буцаан авлаа.')),
      ],
    ]);
  }

  List<Widget> _clinicPart(Map c) => c['reply'] != null && !writing
      ? [
          Center(child: TextLink('', bold: 'Хариугаа засах', onTap: () {
            answer.text = _s(c['reply']);
            setState(() => writing = true);
          })),
        ]
      : [
          _Box(children: [
            ZField(
              label: 'Хариу', controller: answer, lines: 5, maxLength: 1500, fill: Z.mint, caps: TextCapitalization.sentences, bad: badAnswer, error: 'Хариугаа бичнэ үү.',
              hint: 'Юу болсныг тайлбарлаж, яаж шийдвэрлэхээ бичээрэй.',
              onChanged: (_) {
                if (badAnswer) setState(() => badAnswer = false);
              },
            ),
            const SizedBox(height: 4),
            ZButton('Хариу илгээх', icon: 'send', onTap: reply),
          ]),
        ];
}

/// a photo of a complaint: its link is asked for when it is shown
class _Photo extends StatefulWidget {
  const _Photo(this.path, {super.key});
  final String path;
  @override
  State<_Photo> createState() => _PhotoState();
}

class _PhotoState extends State<_Photo> {
  late final url = st.complaintPhoto(widget.path);
  @override
  Widget build(BuildContext context) => FutureBuilder<String?>(
        future: url,
        builder: (context, s) => Press(
          onTap: s.data == null ? null : () => openViewer(s.data!, 'Хавсаргасан зураг'),
          child: Container(
            width: 84, height: 84,
            decoration: BoxDecoration(color: Z.mint, borderRadius: BorderRadius.circular(18)),
            clipBehavior: Clip.antiAlias,
            alignment: Alignment.center,
            child: s.data != null
                ? SizedBox.expand(child: netOrData(s.data!, fallback: Center(child: Ico('image', size: 26, color: Z.muted))))
                : s.connectionState == ConnectionState.done
                    ? Ico('image', size: 26, color: Z.muted)
                    : Spinner(color: Z.pine, size: 20),
          ),
        ),
      );
}
