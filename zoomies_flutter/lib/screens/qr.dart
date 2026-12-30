import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../icons.dart';
import '../models.dart';
import '../platform/platform.dart';
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import 'map.dart';
import 'share.dart';
import 'shell.dart';
import 'shop.dart';

/* ---------- QR collar tags: a code per pet that finders scan; lost mode and messages from finders ---------- */
String _s(Object? v) => (v ?? '').toString();
bool _isPhone(String c) => RegExp(r'\d{6,}').hasMatch(c.replaceAll(RegExp(r'\D'), ''));
String _tagPretty(String t) => t.length > 5 ? '${t.substring(0, 5)} ${t.substring(5)}' : t;

void orderTag() {
  if (st.prodBy(tagId) == null) return toast('QR хүзүүвч одоогоор дэлгүүрт алга байна. Удахгүй нэмэгдэнэ.');
  openProduct(tagId, pet: st.tagReady().any((r) => r.id == st.cur) ? st.cur : null);
}

class QrTab extends StatelessWidget {
  const QrTab({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: st,
        builder: (_, _) => TabScroll(
          tab: 'qr',
          onRefresh: () async {
            await st.loadFound();
            st.changed();
          },
          children: [
            TabHeader(
              hi: 'Төөрвөл олдоно',
              title: 'QR хүзүүвч',
              trailing: Press(
                onTap: orderTag,
                child: Container(
                  height: 42,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(color: Z.orange, borderRadius: BorderRadius.circular(21)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Ico('cart', size: 18, color: Z.navy),
                    const SizedBox(width: 6),
                    Text('Захиалах', style: Z.ui(size: 14, weight: FontWeight.w700, color: Z.navy)),
                  ]),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Text(
                'Хүзүүвчинд нь QR код зүүгээрэй. Олсон хүн утасныхаа камераар уншуулахад таны амьтны мэдээлэл гарч, танд шууд мэдэгдэл ирнэ. Таны хаяг, имэйл хэзээ ч харагдахгүй.',
                style: Z.ui(size: 13.5, color: Z.muted, height: 1.5),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: !st.hasTags
                  ? const EmptyNote(icon: 'tag', title: 'Удахгүй нээгдэнэ', text: 'QR хүзүүвч сервер дээр тохируулагдсаны дараа энд гарч ирнэ.')
                  : Column(children: [for (final (i, p) in st.profiles.indexed) Rise(delay: min(i, 5) * 80, child: TagCard(p))]),
            ),
          ],
        ),
      );
}

class TagCard extends StatefulWidget {
  const TagCard(this.p, {super.key});
  final Pet p;
  @override
  State<TagCard> createState() => _TagCardState();
}

class _TagCardState extends State<TagCard> {
  late final note = TextEditingController(text: widget.p.lostNote);
  bool saving = false;

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  void save() {
    st.save();
    st.changed();
    st.pushPet(widget.p);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final head = Row(children: [
      PetPic(photo: p.photo, k: p.k, size: 42),
      const SizedBox(width: 10),
      Expanded(child: Text(p.name, style: Z.ui(size: 17, weight: FontWeight.w700, color: Z.pine))),
      AnimatedScale(
        scale: p.lost ? 1 : 0,
        duration: const Duration(milliseconds: 450),
        curve: Z.spring,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(color: const Color(0xFFE5484D), borderRadius: BorderRadius.circular(99)),
          child: Text('Төөрсөн', style: Z.ui(size: 11.5, weight: FontWeight.w800, color: Colors.white)),
        ),
      ),
    ]);
    if (!p.cloud || p.tag.isEmpty) {
      return _box(lost: false, children: [
        head,
        const SizedBox(height: 10),
        Text('Интернэтэд холбогдсоны дараа QR код үүснэ.', style: Z.ui(size: 13, color: Z.muted)),
      ]);
    }
    final reps = st.found.where((r) => r['pet_id'] == p.id).toList();
    return _box(lost: p.lost, children: [
      head,
      const SizedBox(height: 14),
      Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        QrBox(tagUrl(p.tag), size: 132),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Хүзүүвчний код', style: Z.ui(size: 11.5, weight: FontWeight.w700, color: Z.muted)),
            const SizedBox(height: 2),
            Text(_tagPretty(p.tag), style: Z.ui(size: 19, weight: FontWeight.w800, color: Z.pine, spacing: 1.5)),
            const SizedBox(height: 10),
            ZButton('Зураг татах', icon: 'download', height: 42, busy: saving, onTap: saving ? null : () => downloadTag(p, (b) => setState(() => saving = b))),
            const SizedBox(height: 8),
            ZButton('Холбоос', icon: 'link', height: 42, kind: BtnKind.ghost, onTap: () => shareText('${p.name} · Zoomies', tagUrl(p.tag), subject: '${p.name} · Zoomies')),
          ]),
        ),
      ]),
      const SizedBox(height: 12),
      SwitchRow(
        icon: const Ico('alert', size: 22, color: Color(0xFFD93A3F)),
        iconBg: const Color(0xFFFFE3E0),
        iconColor: const Color(0xFFD93A3F),
        title: 'Төөрсөн гэж тэмдэглэх',
        sub: p.lost ? 'QR уншуулсан хүнд улаан анхааруулга гарна' : 'Амьтан алга болвол асаагаарай',
        value: p.lost,
        onChanged: (v) {
          p.lost = v;
          if (!v) {
            p.lostNote = '';
            note.clear();
          }
          save();
          toast(v ? '${p.name}-г төөрсөн гэж тэмдэглэлээ. QR уншуулсан хүнд анхааруулга гарна.' : '${p.name} олдсонд баяр хүргэе!');
        },
      ),
      AnimatedSize(
        duration: const Duration(milliseconds: 380),
        curve: Z.ease,
        alignment: Alignment.topCenter,
        child: !p.lost
            ? const SizedBox(width: double.infinity)
            : Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  TextField(
                    controller: note,
                    maxLength: 200,
                    maxLines: 2,
                    minLines: 2,
                    style: Z.ui(size: 14),
                    decoration: zInput(hint: 'Жишээ: 11/24-нд Зайсанд алга болсон. Цэнхэр хүзүүвчтэй.', fill: Z.mint).copyWith(counterText: ''),
                  ),
                  const SizedBox(height: 8),
                  ZButton('Тайлбар хадгалах', kind: BtnKind.ghost, height: 44, onTap: () {
                    p.lostNote = note.text.trim();
                    save();
                    FocusScope.of(context).unfocus();
                    toast('Тайлбар хадгалагдлаа.');
                  }),
                ]),
              ),
      ),
      const SizedBox(height: 8),
      SwitchRow(
        icon: const Ico('phone', size: 22, color: Z.orange),
        title: 'Утасны дугаараа харуулах',
        sub: p.tagPhone ? 'Олсон хүн танд шууд залгаж болно' : 'Унтраалттай үед зөвхөн мессеж ирнэ',
        value: p.tagPhone,
        onChanged: (v) {
          p.tagPhone = v;
          save();
        },
      ),
      if (reps.isNotEmpty) ...[
        const Lbl('ОЛСОН ХҮМҮҮСИЙН МЭДЭЭ'),
        for (final r in reps) _Report(r),
      ],
    ]);
  }

  Widget _box({required bool lost, required List<Widget> children}) => AnimatedContainer(
        duration: const Duration(milliseconds: 450),
        curve: Z.ease,
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Z.card,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: lost ? const Color(0xFFE5484D) : Colors.transparent, width: 3),
          boxShadow: lost ? const [BoxShadow(color: Color(0x26E5484D), blurRadius: 24, offset: Offset(0, 8))] : Z.soft(),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );
}

class _Report extends StatelessWidget {
  const _Report(this.r);
  final Map<String, dynamic> r;
  @override
  Widget build(BuildContext context) {
    final contact = _s(r['contact']);
    final hasSpot = r['lat'] != null && r['lng'] != null;
    final link = Z.ui(size: 12.5, weight: FontWeight.w700, color: Z.pine);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(color: r['seen'] == true ? Z.mint : const Color(0x33899DFE), borderRadius: BorderRadius.circular(16)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(ago(parseTime(_s(r['created_at']))), style: Z.ui(size: 13, weight: FontWeight.w700, color: Z.pine)),
            if (_s(r['message']).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3), child: Text(_s(r['message']), style: Z.ui(size: 13.5, height: 1.4))),
            if (contact.isNotEmpty || hasSpot)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(spacing: 14, runSpacing: 6, children: [
                  if (contact.isNotEmpty)
                    GestureDetector(
                      onTap: _isPhone(contact) ? () => openUrl(telHref(contact)) : null,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [Ico(_isPhone(contact) ? 'phone' : 'mail', size: 14, color: Z.pine), const SizedBox(width: 4), Text(contact, style: link)]),
                    ),
                  if (hasSpot)
                    GestureDetector(
                      onTap: () => foundMap(r),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [Ico('pin', size: 14, color: Z.orangeDeep), const SizedBox(width: 4), Text('Газрын зураг', style: link.copyWith(color: Z.orangeDeep))]),
                    ),
                ]),
              ),
          ]),
        ),
        Semantics(
          button: true,
          label: 'Устгах',
          child: Press(
            scale: .85,
            onTap: () async {
              st.found.removeWhere((x) => x['id'] == r['id']);
              st.changed();
              try {
                await sb.from('found_reports').delete().eq('id', r['id']);
              } catch (_) {}
            },
            child: SizedBox(width: 34, height: 34, child: Center(child: Ico('close', size: 15, color: Z.muted))),
          ),
        ),
      ]),
    );
  }
}

/// a finder's message on the map, with directions to the spot and a call button when they left a number
void foundMap(Map r) {
  final p = st.profiles.where((x) => x.id == r['pet_id']).firstOrNull;
  final contact = _s(r['contact']);
  openMap(
    title: '${p != null ? '${p.name}-г' : 'Амьтныг'} олсон газар',
    sub: ['${ago(parseTime(_s(r['created_at'])))} илгээсэн', _s(r['message'])].where((x) => x.isNotEmpty).join(' · '),
    lat: (r['lat'] as num?)?.toDouble(),
    lng: (r['lng'] as num?)?.toDouble(),
    call: _isPhone(contact) ? contact : '',
  );
}

/// from the bell: open the QR tab, then that message's map
Future<void> openFound(String id) async {
  var r = st.found.where((x) => _s(x['id']) == id).firstOrNull;
  if (r == null) {
    await st.loadFound();
    st.changed();
    r = st.found.where((x) => _s(x['id']) == id).firstOrNull;
  }
  closeSheet();
  st.go('qr');
  if (r != null && r['lat'] != null && r['lng'] != null) {
    final rr = r;
    Future.delayed(const Duration(milliseconds: 350), () => foundMap(rr));
  } else if (r == null) {
    toast('Энэ мэдээ олдсонгүй. Устгагдсан байж магадгүй.');
  }
}

/* ---------- a printable tag, 1080×1920: "found me?", the photo, the name, a big QR and the logo ---------- */
RRect _rr(double x, double y, double w, double h, double r) => RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));

Future<void> downloadTag(Pet p, void Function(bool) busy) async {
  busy(true);
  try {
    final bytes = await tagImage(p);
    final ok = await saveBytes(bytes, 'zoomies-${p.name}.png', 'image/png');
    if (!ok) toast('Зургийг хадгалж чадсангүй.');
  } catch (_) {
    toast('Зураг үүсгэж чадсангүй.');
  } finally {
    busy(false);
  }
}

Future<Uint8List> tagImage(Pet p) async {
  await GoogleFonts.pendingFonts([GoogleFonts.manrope(fontWeight: FontWeight.w800), GoogleFonts.manrope(fontWeight: FontWeight.w700)]);
  const wd = 1080.0, ht = 1920.0;
  final rec = ui.PictureRecorder();
  final g = Canvas(rec);
  paintPage(g, const Size(wd, ht), blue: const Offset(1020, 110), blueR: 300, lime: const Offset(30, 1560), limeR: 250);

  // "Та намайг олчихлоо." in a navy pill, a sky blue paw in front
  const pill = 'Та намайг олчихлоо.';
  final pillStyle = GoogleFonts.manrope(fontSize: 40, fontWeight: FontWeight.w800, color: Colors.white);
  final pw = textW(pill, pillStyle) + 150;
  g.drawRRect(_rr(540 - pw / 2, 58, pw, 92, 46), Paint()..color = Z.navy);
  g.drawCircle(Offset(540 - pw / 2 + 50, 104), 32, Paint()..color = Z.lime);
  await drawSvg(g, icons['pawF']!.replaceAll('currentColor', '#070F36'), Rect.fromCircle(center: Offset(540 - pw / 2 + 50, 104), radius: 18));
  drawText(g, pill, pillStyle, Offset(540 + 38, 104));

  // the photo card with the name on it
  paintCard(g, const Rect.fromLTWH(90, 196, 900, 640), 60);
  const ph = Rect.fromLTWH(108, 214, 864, 604);
  final onPhoto = await paintPhoto(g, p, ph, 46);
  await paintPawBadge(g, Offset(ph.right - 56, ph.top + 56), 34, onPhoto);
  drawText(g, p.name, GoogleFonts.manrope(fontSize: 104, fontWeight: FontWeight.w800, color: onPhoto ? Colors.white : Z.navy, letterSpacing: -3), Offset(ph.left + 44, ph.bottom - 84), maxWidth: 780, align: TextAlign.left);

  // the QR, as big as fits, on a white card
  const box = 780.0, qx = (wd - box) / 2, qy = 884.0;
  paintCard(g, const Rect.fromLTWH(qx, qy, box, box), 56);
  drawQr(g, tagUrl(p.tag), const Rect.fromLTWH(qx, qy, box, box));

  // the note shrinks to fit on one line rather than being cut off
  const note = 'Та камераараа уншуулаад эзэнд минь мэдэгдээрэй.';
  var nf = 40.0;
  while (nf > 28 && textW(note, GoogleFonts.manrope(fontSize: nf, fontWeight: FontWeight.w700)) > 960) {
    nf--;
  }
  drawText(g, note, GoogleFonts.manrope(fontSize: nf, fontWeight: FontWeight.w700, color: Z.navy), const Offset(540, 1726));

  // a navy bar at the bottom: the logo on the left, the tag code on the right
  const by = 1786.0, bh = 100.0, mid = by + bh / 2;
  g.drawRRect(_rr(60, by, 960, bh, bh / 2), Paint()..color = Z.navy);
  await paintLogo(g, 110, mid + 2, 250, Colors.white);
  final code = _tagPretty(p.tag);
  final codeStyle = GoogleFonts.manrope(fontSize: 32, fontWeight: FontWeight.w800, color: Z.lime, letterSpacing: 2);
  final cw = textW(code, codeStyle) + 52;
  g.drawRRect(_rr(1020 - 22 - cw, mid - 31, cw, 62, 31), Paint()..color = const Color(0x1FFFFFFF));
  drawText(g, code, codeStyle, Offset(1020 - 22 - cw / 2, mid + 1));

  final pic = rec.endRecording();
  final out = await pic.toImage(wd.toInt(), ht.toInt());
  final data = await out.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

/* ---------- the finder's page: opened from a collar's QR (#t=CODE) ---------- */
Future<void> showTagPage(String code) async {
  Map<String, dynamic>? d;
  try {
    final r = await sb.rpc('tag_card', params: {'code': code});
    if (r is List && r.isNotEmpty) d = Map<String, dynamic>.from(r.first as Map);
  } catch (_) {
    return toast('Интернэтэд холбогдоод дахин уншуулна уу.');
  }
  if (d == null) return toast('Энэ QR код олдсонгүй.');
  final data = d;
  openSheet('tag', (_) => _TagPage(code: code, d: data), full: true);
}

class _TagPage extends StatefulWidget {
  const _TagPage({required this.code, required this.d});
  final String code;
  final Map<String, dynamic> d;
  @override
  State<_TagPage> createState() => _TagPageState();
}

class _TagPageState extends State<_TagPage> {
  final msg = TextEditingController(), contact = TextEditingController();
  bool sendSpot = true, busy = false, done = false;

  @override
  void dispose() {
    msg.dispose();
    contact.dispose();
    super.dispose();
  }

  Future<void> send() async {
    setState(() => busy = true);
    double? lat, lng;
    if (sendSpot) {
      try {
        final at = await myPlace().timeout(const Duration(seconds: 9));
        lat = at.latitude;
        lng = at.longitude;
      } catch (_) {}
    }
    Object? r;
    try {
      r = await sb.rpc('report_found', params: {'code': widget.code, 'p_message': msg.text.trim(), 'p_contact': contact.text.trim(), 'p_lat': lat, 'p_lng': lng});
    } catch (_) {
      r = 'error';
    }
    if (!mounted) return;
    if (r == 'busy') {
      setState(() => busy = false);
      return toast('Саяхан олон мэдээ илгээгдсэн байна. Түр хүлээгээд дахин оролдоно уу.');
    }
    if (r == 'error' || r == 'not_found') {
      setState(() => busy = false);
      return toast('Илгээж чадсангүй. Дахин оролдоно уу.');
    }
    setState(() => done = true);
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.d;
    final type = st.petBy(_s(d['kind']));
    final photo = _s(d['photo_path']);
    final ownerPhone = _s(d['owner_phone']);
    final tags = [type.n, _s(d['sex']), _s(d['breed'])].where((x) => x.isNotEmpty).toList();
    return Container(
      color: Z.mint,
      child: SafeArea(
        child: Stack(children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(22, 64, 22, 30),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (d['lost'] == true)
                      Rise(
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 18),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(color: const Color(0xFFE5484D), borderRadius: BorderRadius.circular(18)),
                          child: Column(children: [
                            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                              const Ico('alert', size: 20, color: Colors.white),
                              const SizedBox(width: 8),
                              Text('Энэ амьтан төөрсөн байна!', style: Z.ui(size: 15, weight: FontWeight.w800, color: Colors.white)),
                            ]),
                            if (_s(d['lost_note']).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_s(d['lost_note']), textAlign: TextAlign.center, style: Z.ui(size: 13, color: Colors.white, height: 1.4))),
                          ]),
                        ),
                      ),
                    Center(
                      child: Container(
                        width: 180, height: 180,
                        decoration: BoxDecoration(color: Z.leaf, shape: BoxShape.circle, border: Border.all(color: Z.card, width: 6), boxShadow: Z.soft(.12)),
                        clipBehavior: Clip.antiAlias,
                        child: photo.isNotEmpty ? netOrData(photoUrl(photo)) : Padding(padding: const EdgeInsets.all(26), child: PetTypePic(type.k)),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(_s(d['name']), textAlign: TextAlign.center, style: GoogleFonts.fredoka(fontSize: 38, fontWeight: FontWeight.w600, color: Z.pine)),
                    const SizedBox(height: 8),
                    Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
                      for (final t in tags) Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(99)), child: Text(t, style: Z.ui(size: 13, weight: FontWeight.w700, color: Z.pine))),
                    ]),
                    const SizedBox(height: 12),
                    Text('${_s(d['owner_name'])}-ийн тэжээвэр. Олсонд баярлалаа!', textAlign: TextAlign.center, style: Z.ui(size: 14.5, color: Z.muted)),
                    if (ownerPhone.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      ZButton('Эзэн рүү залгах · $ownerPhone', icon: 'phone', kind: BtnKind.book, onTap: () => openUrl(telHref(ownerPhone))),
                    ],
                    const SizedBox(height: 18),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 400),
                      child: done
                          ? Container(
                              key: const ValueKey('done'),
                              padding: const EdgeInsets.all(22),
                              decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(24)),
                              child: Column(children: [
                                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                  Text('Баярлалаа! ', style: Z.h(size: 20)),
                                  const Ico('heartF', size: 22, color: Z.orange),
                                ]),
                                const SizedBox(height: 6),
                                Text('${_s(d['name'])}-ийн эзэнд мэдэгдлээ. Тантай удахгүй холбогдох байх.', textAlign: TextAlign.center, style: Z.ui(size: 14, color: Z.muted, height: 1.45)),
                              ]),
                            )
                          : Column(key: const ValueKey('form'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                              ZField(label: 'Хаана, ямар байдалтай олсон бэ?', controller: msg, hint: 'Жишээ: 13-р хорооллын тоглоомын талбай дээр байна, эрүүл.', maxLength: 500, lines: 3),
                              ZField(label: 'Таны утас эсвэл имэйл (заавал биш)', controller: contact, hint: '9911 2233', maxLength: 60),
                              const SizedBox(height: 4),
                              GestureDetector(
                                onTap: () => setState(() => sendSpot = !sendSpot),
                                child: Row(children: [
                                  Checkbox(value: sendSpot, activeColor: Z.pine, onChanged: (v) => setState(() => sendSpot = v ?? false)),
                                  Expanded(child: Text('Миний одоогийн байршлыг илгээх', style: Z.ui(size: 14, weight: FontWeight.w600))),
                                ]),
                              ),
                              const SizedBox(height: 10),
                              ZButton('Эзэнд мэдэгдэх', kind: BtnKind.book, busy: busy, onTap: busy ? null : send),
                              const SizedBox(height: 10),
                              Text('Таны мессежийг зөвхөн эзэн нь харна.', textAlign: TextAlign.center, style: Z.ui(size: 12.5, color: Z.muted)),
                            ]),
                    ),
                  ]),
                ),
              ),
            ],
          ),
          const Positioned(top: 12, right: 14, child: CircleBtn(icon: 'close', label: 'Хаах', onTap: closeSheet)),
        ]),
      ),
    );
  }
}
