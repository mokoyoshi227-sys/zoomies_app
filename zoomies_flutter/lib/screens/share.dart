import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../config.dart';
import '../feed.dart';
import '../icons.dart';
import '../models.dart';
import '../platform/platform.dart';
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';
import '../widgets/hold_button.dart';
import 'chat.dart';
import 'feed_pet.dart' show openPetPage;
import 'home.dart';

/* ---------- share a pet: friend code, QR, link, picture card ---------- */
void openShare(Pet p) => openSheet('share', (_) => ListenableBuilder(listenable: st, builder: (_, _) => _ShareSheet(pet: p)));

/// sends a link through the phone's share sheet; where there is none (desktop browser) it is copied
Future<void> shareText(String text, String link, {String? subject}) async {
  try {
    final r = await SharePlus.instance.share(ShareParams(text: '$text $link', subject: subject));
    if (r.status != ShareResultStatus.unavailable) return;
  } catch (_) {}
  toast(await copyText(link) ? 'Холбоос хуулагдлаа. Найздаа илгээгээрэй.' : 'Хуулж чадсангүй.');
}

class QrBox extends StatelessWidget {
  const QrBox(this.data, {super.key, this.size = 112});
  final String data;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size, height: size,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: Z.mint, width: 2)),
        child: QrImageView(
          data: data,
          padding: EdgeInsets.zero,
          errorCorrectionLevel: QrErrorCorrectLevel.M,
          eyeStyle: QrEyeStyle(eyeShape: QrEyeShape.square, color: Z.ink),
          dataModuleStyle: QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Z.ink),
          semanticsLabel: 'QR код',
        ),
      );
}

class _ShareSheet extends StatefulWidget {
  const _ShareSheet({required this.pet});
  final Pet pet;
  @override
  State<_ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<_ShareSheet> {
  final code = TextEditingController();
  bool copied = false, bad = false, imgBusy = false;
  int tries = 0;

  @override
  Widget build(BuildContext context) {
    final p = widget.pet;
    final online = st.cloudOn && p.code.isNotEmpty;
    final link = online ? friendUrl(p.code) : '';
    final text = '${p.name}-тэй Zoomies дээр найз болоорой!';
    return SheetBody(title: 'Хуваалцах', children: [
      PCard(PetCard.ofPet(p, st.user?.name ?? '')),
      if (online) ...[
        Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(24)),
          child: Row(children: [
            QrBox(link),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('QR уншуулах', style: Z.ui(size: 15, weight: FontWeight.w700, color: Z.pine)),
                const SizedBox(height: 4),
                Text('Найз тань утасныхаа камераар уншуулаад "Найзын хүсэлт илгээх" дарна.', style: Z.ui(size: 12.5, color: Z.muted, height: 1.45)),
                const SizedBox(height: 6),
                Semantics(
                  button: true,
                  label: 'Найзын код ${prettyCode(p.code)} хуулах',
                  child: Press(
                    onTap: () async {
                      if (!await copyText(prettyCode(p.code))) return toast('Хуулж чадсангүй.');
                      toast('Найзын код хуулагдлаа. Найздаа илгээгээрэй.');
                      setState(() => copied = true);
                      Future.delayed(const Duration(milliseconds: 1800), () {
                        if (mounted) setState(() => copied = false);
                      });
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      padding: const EdgeInsets.fromLTRB(10, 5, 8, 5),
                      decoration: BoxDecoration(color: copied ? Z.tint(const Color(0xA6BEF0FF)) : Z.mint, borderRadius: BorderRadius.circular(10)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(prettyCode(p.code), style: Z.ui(size: 16, weight: FontWeight.w800, spacing: 1.3)),
                        const SizedBox(width: 8),
                        Container(width: 24, height: 24, decoration: BoxDecoration(color: copied ? Z.pine : Z.card, borderRadius: BorderRadius.circular(7)), alignment: Alignment.center, child: Ico(copied ? 'check' : 'copy', size: 14, color: copied ? Z.onPine : Z.pine)),
                      ]),
                    ),
                  ),
                ),
              ]),
            ),
          ]),
        ),
        _CodeAdd(
          key: ValueKey('c$tries'),
          controller: code,
          bad: bad,
          onSubmit: () {
            final c = code.text.replaceAll('-', '');
            if (!codeRe.hasMatch(c)) {
              setState(() {
                bad = true;
                tries++;
              });
              return;
            }
            if (c == p.code) return toast('Энэ бол таны өөрийн тэжээврийн код.');
            st.pendingCode = c;
            closeSheet();
            Future.delayed(const Duration(milliseconds: 250), showIncoming);
          },
        ),
      ],
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 12, 4, 14),
        child: Text.rich(
          TextSpan(children: online
              ? [const TextSpan(text: 'Холбоос эсвэл QR кодыг нээсэн хүн найзын хүсэлт илгээнэ. Та зөвшөөрвөл '), TextSpan(text: p.name, style: TextStyle(color: Z.pine, fontWeight: FontWeight.w700)), const TextSpan(text: ' найзтай болно. Таны утас, имэйл хуваалцагдахгүй.')]
              : [const TextSpan(text: 'Найз нэмэхийн тулд интернэтэд холбогдоно уу. '), TextSpan(text: p.name, style: TextStyle(color: Z.pine, fontWeight: FontWeight.w700)), const TextSpan(text: ' серверт хадгалагдсаны дараа найзын код гарна.')]),
          textAlign: TextAlign.center,
          style: Z.ui(size: 13, color: Z.muted, height: 1.55),
        ),
      ),
      ZButton('Холбоос илгээх', icon: 'share', onTap: online ? () => shareText(text, link, subject: '${p.name} · Zoomies') : null),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(
          child: _ShOpt(icon: 'image', text: 'Зураг болгох', busy: imgBusy, onTap: () async {
            setState(() => imgBusy = true);
            try {
              final bytes = await cardImage(p);
              final ok = await saveBytes(bytes, '${p.name.replaceAll(RegExp(r'[^\wЀ-ӿ-]+'), '-')}-zoomies.png', 'image/png');
              if (ok && isWeb) toast('Зураг татагдлаа.');
            } catch (_) {
              toast('Зураг үүсгэж чадсангүй.');
            }
            if (mounted) setState(() => imgBusy = false);
          }),
        ),
        const SizedBox(width: 10),
        Expanded(child: _ShOpt(icon: 'copy', text: 'Хуулах', onTap: online ? () async => toast(await copyText(link) ? 'Холбоос хуулагдлаа.' : 'Хуулж чадсангүй.') : null)),
      ]),
    ]);
  }
}

class _ShOpt extends StatelessWidget {
  const _ShOpt({required this.icon, required this.text, this.onTap, this.busy = false});
  final String icon, text;
  final VoidCallback? onTap;
  final bool busy;
  @override
  Widget build(BuildContext context) => Press(
        onTap: busy ? null : onTap,
        child: Opacity(
          opacity: onTap == null ? .5 : 1,
          child: Container(
            height: 52,
            decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(18)),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              busy ? Spinner(color: Z.pine, size: 18) : Ico(icon, size: 19, color: Z.pine),
              const SizedBox(width: 8),
              Text(text, style: Z.ui(size: 13.5, weight: FontWeight.w700, color: Z.pine)),
            ]),
          ),
        ),
      );
}

class _CodeAdd extends StatelessWidget {
  const _CodeAdd({super.key, required this.controller, required this.bad, required this.onSubmit});
  final TextEditingController controller;
  final bool bad;
  final VoidCallback onSubmit;
  @override
  Widget build(BuildContext context) => FieldBox(
        label: '',
        bad: bad,
        error: 'Код 10 тэмдэгттэй: XXXX-XXXXXX',
        child: Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
          decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(18), border: Border.all(color: bad ? Z.danger : Colors.transparent, width: 2)),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: controller,
                maxLength: 11,
                autocorrect: false,
                enableSuggestions: false,
                textCapitalization: TextCapitalization.characters,
                inputFormatters: [_CodeFormatter()],
                onSubmitted: (_) => onSubmit(),
                style: Z.ui(size: 15, weight: FontWeight.w700, spacing: 1),
                decoration: InputDecoration(isDense: true, counterText: '', border: InputBorder.none, hintText: 'Найзын код: XXXX-XXXXXX', hintStyle: Z.ui(size: 15, color: Z.pine.withValues(alpha: .45))),
              ),
            ),
            Press(
              onTap: onSubmit,
              child: Container(height: 40, padding: const EdgeInsets.symmetric(horizontal: 16), decoration: BoxDecoration(color: Z.pine, borderRadius: BorderRadius.circular(12)), alignment: Alignment.center, child: Text('Илгээх', style: Z.ui(size: 13, weight: FontWeight.w700, color: Z.onPine))),
            ),
          ]),
        ),
      );
}

/// "abcd12345x" → "ABCD-12345X"
class _CodeFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue o, TextEditingValue n) {
    var v = n.text.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (v.length > 10) v = v.substring(0, 10);
    final t = v.length > 4 ? '${v.substring(0, 4)}-${v.substring(4)}' : v;
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}

/* ---------- someone opened a friend link (#p=CODE) or typed a code ---------- */
Future<void> showIncoming() async {
  final code = st.pendingCode;
  if (code == null) return;
  List rows;
  try {
    rows = (await sb.rpc('pet_card_by_code', params: {'code': code})) as List? ?? [];
  } catch (_) {
    toast('Сервертэй холбогдож чадсангүй. Дахин оролдоно уу.');
    return;
  }
  if (rows.isEmpty) {
    st.pendingCode = null;
    toast('Энэ код эсвэл холбоос олдсонгүй.');
    return;
  }
  final d = PetCard.fromServer(rows.first as Map);
  if (!(st.cloudOn && st.profiles.isNotEmpty)) {
    // keep the code: it opens again after sign-in
    openSheet('incoming', (_) => SheetBody(title: 'Тэжээвэр амьтан', children: [
          PCard(d),
          _note('${d.n}-тэй найз болохын тулд бүртгэл үүсгээд эсвэл нэвтрээд тэжээвэр амьтнаа нэмээрэй.'),
          ZButton('Бүртгүүлээд найз болох', onTap: closeSheet),
        ]));
    return;
  }
  st.pendingCode = null;
  if (st.profiles.any((x) => x.id == d.id)) {
    openSheet('incoming', (_) => SheetBody(title: 'Таны тэжээвэр', children: [PCard(d), _note('Энэ бол таны өөрийн тэжээврийн код. Найздаа илгээгээрэй!')]));
    return;
  }
  openSheet('incoming', (_) => ListenableBuilder(listenable: st, builder: (_, _) => _Incoming(d: d, code: code)));
}

Widget _note(String t) => Padding(padding: const EdgeInsets.fromLTRB(4, 12, 4, 14), child: Text(t, textAlign: TextAlign.center, style: Z.ui(size: 13, color: Z.muted, height: 1.55)));

class _Incoming extends StatefulWidget {
  const _Incoming({required this.d, required this.code});
  final PetCard d;
  final String code;
  @override
  State<_Incoming> createState() => _IncomingState();
}

class _IncomingState extends State<_Incoming> {
  late Pet mine = st.curPet!;
  bool busy = false;
  @override
  Widget build(BuildContext context) {
    final d = widget.d;
    final r = st.relation(mine.id, d.id);
    final incoming = r != null && r['status'] == 'pending' && r['to_pet'] == mine.id;
    final label = r == null
        ? 'Найзын хүсэлт илгээх'
        : r['status'] == 'accepted'
            ? 'Аль хэдийн найзууд'
            : incoming
                ? 'Хүсэлтийг зөвшөөрөх'
                : 'Хүсэлт илгээгдсэн · хүлээгдэж байна';
    return SheetBody(title: 'Найз болох уу?', children: [
      PCard(d),
      if (st.profiles.length > 1) ...[
        const Lbl('Аль тэжээвэр тань найз болох вэ?'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final x in st.profiles) Opt(label: x.name, on: x.id == mine.id, leading: PetPic(photo: x.photo, k: x.k, size: 28), onTap: () => setState(() => mine = x)),
        ]),
      ],
      const SizedBox(height: 14),
      ZButton(busy ? 'Илгээж байна…' : label, icon: r == null || incoming ? 'heart' : null, busy: busy, onTap: r != null && !incoming ? null : () async {
        setState(() => busy = true);
        if (!mine.cloud) await st.pushPet(mine); // the pet must exist on the server first
        dynamic res;
        try {
          res = await sb.rpc('send_friend_request', params: {'my_pet': mine.id, 'code': widget.code});
        } catch (_) {
          toast('Илгээж чадсангүй. Дахин оролдоно уу.');
          if (mounted) setState(() => busy = false);
          return;
        }
        await st.loadFriends().catchError((_) => false);
        st.cur = mine.id;
        st.save();
        closeSheet();
        if (st.tab != 'home') st.go('home');
        st.changed();
        final msg = {
          'sent': 'Хүсэлт илгээлээ! ${d.n}-ийн эзэн зөвшөөрөхөд найзууд болно.',
          'accepted': '${mine.name} ба ${d.n} найзууд боллоо!',
          'pending': 'Хүсэлт аль хэдийн илгээгдсэн байна.',
          'already': 'Та хоёр аль хэдийн найзууд.',
          'self': 'Энэ бол таны өөрийн тэжээвэр.',
          'not_found': 'Тэжээвэр олдсонгүй.',
          'blocked': 'Та ${d.n}-ийн эзнийг блоклосон байна. Профайл → «Блоклосон хүмүүс»-ээс буцаана.',
        }[res];
        toast(msg ?? 'Болсон.');
      }),
    ]);
  }
}

class _Since extends StatelessWidget {
  const _Since(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Ico('heartF', size: 16, color: Z.blue),
          const SizedBox(width: 6),
          Flexible(child: Text(text, textAlign: TextAlign.center, style: Z.ui(size: 12.5, weight: FontWeight.w700, color: Z.pine))),
        ]),
      );
}

/// a request card in the bell or on the page: accept or decline
void openRequest(String reqId) {
  final r = st.frReqs.where((x) => x['id'].toString() == reqId).firstOrNull;
  if (r == null || r['status'] != 'pending') return toast('Энэ хүсэлт хүчингүй болсон байна.');
  final f = PetCard.fromServer(st.frCards[r['from_pet'].toString()] ?? {});
  final my = st.profiles.where((p) => p.id == r['to_pet']).firstOrNull;
  if (my == null || f.id.isEmpty) return;
  openSheet('request', (_) => SheetBody(title: 'Найзын хүсэлт', children: [
        PCard(f, foot: _Since('${my.name}-тэй найз болохыг хүсэж байна')),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: ZButton('Татгалзах', kind: BtnKind.ghost, onTap: () {
            closeSheet();
            st.respondReq(reqId, false);
          })),
          const SizedBox(width: 10),
          Expanded(child: ZButton('Зөвшөөрөх', icon: 'heart', onTap: () {
            closeSheet();
            st.cur = my.id;
            st.save();
            st.changed();
            st.respondReq(reqId, true);
          })),
        ]),
      ]));
}

void openFriendCloud(String reqId, {VoidCallback? onBack}) {
  final p = st.chatPair(reqId)?.my ?? st.curPet;
  if (p == null) return;
  final fr = st.friendsOf(p.id);
  final it = [...fr.friends, ...fr.outgoing].where((x) => x.$1['id'].toString() == reqId).firstOrNull;
  if (it == null) return;
  final (req, f) = it;
  final pending = req['status'] == 'pending';
  if (!pending && feed.ready != false) {
    // a friend has a page in the newsfeed; the card stays for requests, and for a server without the newsfeed
    closeSheet();
    return openPetPage(f.id, card: f);
  }
  final since = ((req['responded_at'] ?? req['created_at'] ?? '').toString());
  openSheet('friend', (_) => SheetBody(title: pending ? 'Хүсэлт илгээсэн' : 'Найз', onBack: onBack, children: [
        PCard(f, foot: _Since(pending ? '${p.name}-ийн хүсэлт хариу хүлээж байна' : '${p.name}-тэй ${prettyDate(since.length >= 10 ? since.substring(0, 10) : since)}-нөөс хойш найз')),
        const SizedBox(height: 14),
        if (!pending && st.hasChat) ...[
          ZButton('Чатлах', icon: 'chat', onTap: () => openChat(reqId)),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: ZButton('Гомдол', icon: 'flag', kind: BtnKind.ghost, onTap: () => openReport(reqId))),
            const SizedBox(width: 10),
            Expanded(child: ZButton('Блоклох', icon: 'block', kind: BtnKind.ghost, onTap: () => openBlock(reqId))),
          ]),
          const SizedBox(height: 10),
        ],
        HoldButton(
          pending ? 'Хүсэлтээ цуцлах' : 'Найзаас хасах',
          note: pending || !st.hasChat ? null : 'Та хоёрын чат хоёр талаасаа бүрмөсөн устна.',
          onHold: () async {
            if (await st.removeReq(req['id'].toString())) {
              closeSheet();
              toast(pending ? 'Хүсэлтийг цуцаллаа.' : '${f.n} найзуудаас хасагдлаа. Тэдний талаас ч мөн хасагдсан.');
            }
          },
        ),
      ]));
}

/* ---------- the picture card: 1080×1350, drawn on the phone ---------- */
Future<ui.Image?> loadUiImage(String src) async {
  try {
    Uint8List bytes;
    if (src.startsWith('data:')) {
      bytes = base64Decode(src.split(',').last);
    } else if (src.startsWith('http')) {
      bytes = (await http.get(Uri.parse(src))).bodyBytes;
    } else {
      bytes = (await rootBundle.load(src)).buffer.asUint8List();
    }
    final codec = await ui.instantiateImageCodec(bytes);
    return (await codec.getNextFrame()).image;
  } catch (_) {
    return null;
  }
}

RRect _rr(double x, double y, double w, double h, double r) => RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));

void drawText(Canvas g, String text, TextStyle style, Offset at, {double maxWidth = 1000, TextAlign align = TextAlign.center, List<Shadow>? shadows}) {
  final tp = TextPainter(text: TextSpan(text: text, style: style.copyWith(shadows: shadows)), textDirection: TextDirection.ltr, maxLines: 1, ellipsis: '…', textAlign: align)..layout(maxWidth: maxWidth);
  final dx = align == TextAlign.center ? at.dx - tp.width / 2 : at.dx;
  tp.paint(g, Offset(dx, at.dy - tp.height / 2));
}

void drawQr(Canvas g, String text, Rect box) {
  final q = QrImage(QrCode.fromData(data: text, errorCorrectLevel: QrErrorCorrectLevel.M));
  final n = q.moduleCount, cell = (box.width / (n + 4)).floorToDouble(), size = cell * n;
  final ox = box.left + ((box.width - size) / 2).roundToDouble(), oy = box.top + ((box.height - size) / 2).roundToDouble();
  final paint = Paint()..color = Colors.black;
  for (var r = 0; r < n; r++) {
    for (var c = 0; c < n; c++) {
      if (!q.isDark(r, c)) continue;
      var e = c;
      while (e + 1 < n && q.isDark(r, e + 1)) {
        e++;
      }
      g.drawRect(Rect.fromLTWH(ox + c * cell, oy + r * cell, (e - c + 1) * cell, cell), paint);
      c = e;
    }
  }
}

Future<void> drawSvg(Canvas g, String svg, Rect at) async {
  final info = await vg.loadPicture(SvgStringLoader(svg), null);
  g.save();
  g.translate(at.left, at.top);
  g.scale(at.width / info.size.width, at.height / info.size.height);
  g.drawPicture(info.picture);
  g.restore();
  info.picture.dispose();
}

// the exported pictures are always light, whatever mode the app is in
const _pg = Color(0xFFF5F5F7), _blueSoft = Color(0xFFE5E9FF), _limeSoft = Color(0xFFDDF7FF), _muted = Color(0xA6070F36);

/* ---------- shared bits of the two pictures (the share card and the collar tag) ---------- */
void pawAt(Canvas g, double x, double y, double s, double a, Paint p) {
  g.save();
  g.translate(x, y);
  g.rotate(a);
  g.scale(s);
  g.drawOval(Rect.fromCenter(center: const Offset(0, 6), width: 14, height: 12), p);
  for (final o in const [Offset(-8.5, -1.5), Offset(-3, -6), Offset(3, -6), Offset(8.5, -1.5)]) {
    g.drawCircle(o, 3, p);
  }
  g.restore();
}

/// the light page: off-white with a periwinkle and a sky blue circle peeking in from the corners
void paintPage(Canvas g, Size s, {required Offset blue, required double blueR, required Offset lime, required double limeR}) {
  g.drawRect(Offset.zero & s, Paint()..color = _pg);
  g.drawCircle(blue, blueR, Paint()..color = _blueSoft);
  g.drawCircle(lime, limeR, Paint()..color = _limeSoft);
}

/// a white card with a soft shadow
void paintCard(Canvas g, Rect r, double radius) {
  g.drawRRect(RRect.fromRectAndRadius(r.shift(const Offset(0, 16)), Radius.circular(radius)), Paint()
    ..color = const Color(0x1C070F36)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 26));
  g.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(radius)), Paint()..color = Colors.white);
}

/// the pet's photo filling the box, darkened at the bottom so a name on it reads; with no photo, its kind's picture on sky blue.
/// Says whether a photo was drawn (white text on it) or not (navy text).
Future<bool> paintPhoto(Canvas g, Pet p, Rect r, double radius) async {
  final has = p.photo.isNotEmpty;
  g.save();
  g.clipRRect(RRect.fromRectAndRadius(r, Radius.circular(radius)));
  g.drawRect(r, Paint()..color = _limeSoft);
  final img = await loadUiImage(has ? p.photo : st.petBy(p.k).asset);
  final photo = has && img != null;
  if (!photo) {
    final paw = Paint()..color = const Color(0x12070F36);
    for (final (fx, fy, a) in const [(.12, .14, -.4), (.88, .1, .5), (.08, .55, .3), (.92, .5, -.3)]) {
      pawAt(g, r.left + r.width * fx, r.top + r.height * fy, 3, a, paw);
    }
  }
  if (img != null) {
    final w0 = img.width.toDouble(), h0 = img.height.toDouble();
    final s = photo ? max(r.width / w0, r.height / h0) : min(r.width * .5 / w0, r.height * .46 / h0);
    final cy = photo ? r.center.dy : r.top + r.height * .36;
    g.drawImageRect(img, Rect.fromLTWH(0, 0, w0, h0), Rect.fromCenter(center: Offset(r.center.dx, cy), width: w0 * s, height: h0 * s), Paint()..filterQuality = FilterQuality.high);
  }
  if (photo) {
    g.drawRect(r, Paint()..shader = ui.Gradient.linear(Offset(0, r.top + r.height * .4), Offset(0, r.bottom), const [Color(0x00070F36), Color(0xB8070F36)]));
  }
  g.restore();
  return photo;
}

/// a pill: glass on a photo, white with a hairline on the sky blue panel
void paintPill(Canvas g, RRect r, bool onPhoto) {
  g.drawRRect(r, Paint()..color = onPhoto ? const Color(0x33FFFFFF) : Colors.white);
  g.drawRRect(r, Paint()
    ..color = onPhoto ? const Color(0x66FFFFFF) : const Color(0x1F070F36)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.5);
}

/// the round paw badge in the photo's top-right corner
Future<void> paintPawBadge(Canvas g, Offset c, double r, bool onPhoto) async {
  paintPill(g, RRect.fromRectAndRadius(Rect.fromCircle(center: c, radius: r), Radius.circular(r)), onPhoto);
  await drawSvg(g, icons['pawF']!.replaceAll('currentColor', onPhoto ? '#FFFFFF' : '#899DFE'), Rect.fromCircle(center: c, radius: r * .52));
}

/// the logo, recoloured
Future<void> paintLogo(Canvas g, double x, double cy, double w, Color c) async {
  final logo = await loadUiImage('assets/img/logo-white.png');
  if (logo == null) return;
  final h = w * logo.height / logo.width;
  g.drawImageRect(logo, Rect.fromLTWH(0, 0, logo.width.toDouble(), logo.height.toDouble()), Rect.fromLTWH(x, cy - h / 2, w, h), Paint()..filterQuality = FilterQuality.high..colorFilter = ColorFilter.mode(c, BlendMode.srcIn));
}

double textW(String t, TextStyle s) => (TextPainter(text: TextSpan(text: t, style: s), textDirection: TextDirection.ltr)..layout()).width;

/* ---------- the share picture: 1080×1350 ---------- */
Future<Uint8List> cardImage(Pet p) async {
  await GoogleFonts.pendingFonts([GoogleFonts.manrope(fontWeight: FontWeight.w800), GoogleFonts.manrope(fontWeight: FontWeight.w700), GoogleFonts.manrope(fontWeight: FontWeight.w600)]);
  const wd = 1080.0, htt = 1350.0;
  final rec = ui.PictureRecorder();
  final g = Canvas(rec);
  paintPage(g, const Size(wd, htt), blue: const Offset(1010, 70), blueR: 270, lime: const Offset(40, 1330), limeR: 240);

  // the logo on the left, "Найз болъё!" in a navy pill on the right
  await paintLogo(g, 64, 104, 300, Z.navy);
  const hi = 'Найз болъё!';
  final hiStyle = GoogleFonts.manrope(fontSize: 34, fontWeight: FontWeight.w800, color: Z.lime);
  final hw = textW(hi, hiStyle) + 64;
  g.drawRRect(_rr(1016 - hw, 66, hw, 76, 38), Paint()..color = Z.navy);
  drawText(g, hi, hiStyle, Offset(1016 - hw / 2, 105));

  // the photo card: name and facts sit on the photo
  paintCard(g, const Rect.fromLTWH(56, 176, 968, 860), 60);
  const ph = Rect.fromLTWH(74, 194, 932, 824);
  final onPhoto = await paintPhoto(g, p, ph, 46);
  final fg = onPhoto ? Colors.white : Z.navy;
  await paintPawBadge(g, Offset(ph.right - 58, ph.top + 58), 36, onPhoto);
  final tags = [st.petBy(p.k).n, if (p.sex.isNotEmpty) p.sex, if (ageText(p.birth).isNotEmpty) ageText(p.birth), if (p.breed.isNotEmpty) p.breed, if (p.weight.isNotEmpty) '${p.weight} кг'];
  var fs = 30.0;
  List<double> ws = [];
  double total = 0;
  void measure() {
    ws = [for (final t in tags) textW(t, GoogleFonts.manrope(fontSize: fs, fontWeight: FontWeight.w700)) + fs * 1.4];
    total = ws.fold(0.0, (a, b) => a + b) + (tags.length - 1) * 12;
  }

  measure();
  while (total > 840 && fs > 22) {
    fs -= 2;
    measure();
  }
  while (total > 840 && tags.length > 1) {
    tags.removeLast();
    measure();
  }
  final th = fs * 1.9, ty = ph.bottom - 44 - th;
  var tx = ph.left + 44;
  for (var i = 0; i < tags.length; i++) {
    paintPill(g, _rr(tx, ty, ws[i], th, th / 2), onPhoto);
    drawText(g, tags[i], GoogleFonts.manrope(fontSize: fs, fontWeight: FontWeight.w700, color: fg), Offset(tx + ws[i] / 2, ty + th / 2 + 1));
    tx += ws[i] + 12;
  }
  drawText(g, p.name, GoogleFonts.manrope(fontSize: 108, fontWeight: FontWeight.w800, color: fg, letterSpacing: -3), Offset(ph.left + 44, ty - 84), maxWidth: 840, align: TextAlign.left);

  // the bottom card: how to add as a friend, and the friend QR
  const bc = Rect.fromLTWH(56, 1080, 968, 214);
  paintCard(g, bc, 48);
  final link = st.cloudOn && p.code.isNotEmpty ? friendUrl(p.code) : '';
  if (link.isNotEmpty) {
    drawText(g, 'Найзаар нэмээрэй', GoogleFonts.manrope(fontSize: 46, fontWeight: FontWeight.w800, color: Z.navy, letterSpacing: -1), const Offset(104, 1152), maxWidth: 640, align: TextAlign.left);
    drawText(g, 'Zoomies апп-аар QR кодыг уншуулаарай', GoogleFonts.manrope(fontSize: 28, fontWeight: FontWeight.w600, color: _muted), const Offset(104, 1214), maxWidth: 640, align: TextAlign.left);
    const box = 182.0;
    drawQr(g, link, Rect.fromLTWH(bc.right - 18 - box, bc.top + (bc.height - box) / 2, box, box));
  } else {
    drawText(g, 'Тэжээвэр амьтдад зориулсан апп', GoogleFonts.manrope(fontSize: 38, fontWeight: FontWeight.w800, color: Z.navy), bc.center);
  }

  final pic = rec.endRecording();
  final out = await pic.toImage(wd.toInt(), htt.toInt());
  final data = await out.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}
