import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SearchOptions;

import '../icons.dart';
import '../platform/platform.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/bell_toggle.dart';
import '../widgets/common.dart';
import '../widgets/hold_button.dart';
import 'call_allow.dart';
import 'chat.dart';
import 'home.dart';
import 'qr.dart';
import 'share.dart';
import 'shop.dart';
import 'complaints.dart';
import 'feed_pet.dart' show openPetPage;
import 'feed_post.dart' show openPost;

/* ---------- notifications ---------- */
void openNotes() => openSheet('notes', (_) => ListenableBuilder(listenable: st, builder: (_, _) => _Notes()));

class _Notes extends StatelessWidget {
  const _Notes();

  void act(Note n) {
    n.read = true;
    st.save();
    st.changed();
    final a = n.action;
    void later(VoidCallback f, [int ms = 250]) => Future.delayed(Duration(milliseconds: ms), f);
    if (a.startsWith('product:') && st.prodBy(a.substring(8)) != null) {
      later(() => openProduct(a.substring(8)));
    } else if (a == 'cart') {
      later(openCart);
    } else if (a.startsWith('reorder:')) {
      later(() => reorderFood(a.substring(8)));
    } else if (a.startsWith('tab:')) {
      closeSheet();
      later(() => st.go(a.substring(4)), 200);
    } else if (a.startsWith('found:')) {
      later(() => openFound(a.substring(6)), 200);
    } else if (a == 'stars') {
      toast('Танд ${st.points} бонус од байна. 10 од = 10,000₮ хөнгөлөлт.');
    } else if (a.startsWith('chat:')) {
      later(() => openChat(a.substring(5)));
    } else if (a.startsWith('complaint:')) {
      closeSheet();
      later(() => openComplaint(a.substring(10)));
    } else if (a.startsWith('post:')) {
      closeSheet();
      later(() => openPost(a.substring(5)));
    } else if (a.startsWith('feedpet:')) {
      closeSheet();
      later(() => openPetPage(a.substring(8)));
    } else if (a.startsWith('freq:')) {
      later(() => openRequest(a.substring(5)));
    } else if (a.startsWith('fpet:')) {
      // show the new friend on my pet's page
      final my = a.split(':')[1];
      closeSheet();
      if (st.profiles.any((p) => p.id == my)) st.cur = my;
      st.save();
      if (st.tab != 'home') later(() => st.go('home'), 200);
      st.changed();
    }
  }

  @override
  Widget build(BuildContext context) {
    final unread = st.notes.any((n) => !n.read);
    return SheetBody(title: 'Мэдэгдэл', children: [
      if (unread)
        Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TextLink('', bold: 'Бүгдийг уншсан болгох', onTap: () {
              for (final n in st.notes) {
                n.read = true;
              }
              st.save();
              st.changed();
            }),
          ),
        ),
      if (st.notes.isEmpty)
        const EmptyNote(icon: 'bell', title: 'Шинэ мэдэгдэл алга', text: 'Захиалга, хөнгөлөлт, шинэ барааны мэдээ энд гарна.')
      else
        Column(children: [for (final (i, n) in st.notes.indexed) Rise(delay: min(i, 8) * 40, child: _NoteRow(n, () => act(n)))]),
    ]);
  }
}

class _NoteRow extends StatelessWidget {
  const _NoteRow(this.n, this.onTap);
  final Note n;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final (ic, fg, bg) = noteLook[n.type] ?? noteLook['new']!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Press(
        scale: .98,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: n.read ? Z.card.withValues(alpha: .6) : Z.card, borderRadius: BorderRadius.circular(18)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            IconTile(icon: ic, fg: Color(fg), bg: Color(bg), size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(n.t, style: Z.ui(size: 14.5, weight: n.read ? FontWeight.w600 : FontWeight.w800, color: Z.pine)),
                const SizedBox(height: 2),
                Text(n.b, style: Z.ui(size: 13, color: Z.ink.withValues(alpha: .8), height: 1.4)),
                const SizedBox(height: 4),
                Text(ago(n.time), style: Z.ui(size: 11.5, weight: FontWeight.w600, color: Z.muted)),
              ]),
            ),
            AnimatedOpacity(
              duration: const Duration(milliseconds: 300),
              opacity: n.read ? 0 : 1,
              child: Container(margin: const EdgeInsets.only(top: 6, left: 6), width: 9, height: 9, decoration: const BoxDecoration(color: Z.orange, shape: BoxShape.circle)),
            ),
          ]),
        ),
      ),
    );
  }
}

/* ---------- profile ---------- */
void openProfile() => openSheet('profile', (_) => ListenableBuilder(listenable: st, builder: (_, _) => _Profile()));

class _Profile extends StatelessWidget {
  const _Profile();

  Future<void> pickAvatar() async {
    final src = await pickPhoto(max: 320);
    if (src == null || st.user == null) return;
    st.user!
      ..photo = src
      ..avatarDirty = true;
    st.save();
    st.changed();
    st.pushAvatar();
    toast('Профайл зураг шинэчлэгдлээ.');
  }

  @override
  Widget build(BuildContext context) {
    final u = st.user;
    if (u == null) return const SizedBox.shrink();
    final orders = st.recentOrders();
    final sub = Z.ui(size: 13, color: Z.muted);
    return SheetBody(title: 'Профайл', children: [
      Row(children: [
        Semantics(
          button: true,
          label: u.photo.isNotEmpty ? 'Профайл зураг солих' : 'Профайл зураг оруулах',
          child: Press(
            onTap: pickAvatar,
            child: SizedBox(
              width: 84, height: 84,
              child: Stack(children: [
                Container(
                  width: 80, height: 80,
                  decoration: BoxDecoration(color: Z.leaf, shape: BoxShape.circle, border: Border.all(color: Z.card, width: 3)),
                  clipBehavior: Clip.antiAlias,
                  alignment: Alignment.center,
                  child: u.photo.isNotEmpty ? SizedBox.expand(child: netOrData(u.photo)) : Text(u.name.isEmpty ? '?' : u.name.characters.first.toUpperCase(), style: Z.ui(size: 32, weight: FontWeight.w800, color: Z.navy)),
                ),
                Positioned(
                  right: 0, bottom: 0,
                  child: Container(width: 30, height: 30, decoration: BoxDecoration(color: Z.orange, shape: BoxShape.circle, border: Border.all(color: Z.mint, width: 2)), alignment: Alignment.center, child: Ico('camera', size: 15, color: Z.navy)),
                ),
              ]),
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(u.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 19, weight: FontWeight.w800, color: Z.pine)),
            Text(u.email, maxLines: 1, overflow: TextOverflow.ellipsis, style: sub),
            if (u.phone.isNotEmpty) Text(u.phone, style: sub),
            if (u.photo.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: HoldButton('Зургийг барьж устгах', small: true, doneText: 'Устгалаа', onHold: () {
                  u
                    ..photo = ''
                    ..avatarDirty = true;
                  st.save();
                  st.changed();
                  st.pushAvatar();
                  toast('Профайл зураг устгагдлаа.');
                }),
              ),
          ]),
        ),
      ]),
      if (st.hasOrgs) ...[const SizedBox(height: 14), const _OrgRow()],
      if (st.complaints.isNotEmpty) ...[const SizedBox(height: 8), const ComplaintsRow()],
      if (st.push.isNotEmpty) ...[const SizedBox(height: 8), const _PushRow()],
      if (st.push == 'on' && st.hasPlus && callNeeds().isNotEmpty)
        SwitchRow(icon: const Ico('phone', size: 20), iconColor: Z.pine, title: 'Дуудлагын дэлгэц', sub: 'Утас түгжээтэй, өөр апп нээлттэй үед ч дуудлагыг бүтэн дэлгэцээр харуулна.', value: false, onChanged: (_) => openCallAllow()),
      if (st.profiles.isNotEmpty) const Lbl('МИНИЙ ТЭЖЭЭВЭР АМЬТАД'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final p in st.profiles)
          Container(
            padding: const EdgeInsets.fromLTRB(5, 5, 14, 5),
            decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(99)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [PetPic(photo: p.photo, k: p.k, size: 30), const SizedBox(width: 8), Text(p.name, style: Z.ui(size: 13.5, weight: FontWeight.w700, color: Z.pine))]),
          ),
      ]),
      const Lbl('БОНУС'),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: const Color(0x33899DFE), borderRadius: BorderRadius.circular(18)),
        child: Row(children: [
          Text('${st.points}', style: Z.ui(size: 28, weight: FontWeight.w800, color: Z.orangeDeep)),
          const SizedBox(width: 4),
          const Ico('starS', size: 22, color: Z.orange),
          const SizedBox(width: 12),
          Expanded(child: Text('10 од цуглуулбал дараагийн захиалгад 10,000₮ хөнгөлөлт эдэлнэ.', style: Z.ui(size: 13, color: Z.ink, height: 1.4))),
        ]),
      ),
      if (orders.isNotEmpty) ...[
        const Lbl('МИНИЙ ЗАХИАЛГУУД'),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 5 * 66.0),
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            physics: orders.length > 5 ? const BouncingScrollPhysics() : const NeverScrollableScrollPhysics(),
            children: [for (final o in orders) _OrderRow(o)],
          ),
        ),
        Padding(padding: const EdgeInsets.only(top: 4), child: Text('Сүүлийн 3 долоо хоногийн захиалгууд харагдана.', style: Z.ui(size: 12, color: Z.muted))),
      ],
      const SizedBox(height: 18),
      ZButton(st.profiles.isEmpty ? 'Тэжээвэр амьтан нэмэх' : 'Тэжээвэр амьтан өөрчлөх', icon: 'arrow', kind: BtnKind.book, onTap: () {
        closeSheet();
        st.editPets = true;
        Future.delayed(const Duration(milliseconds: 200), st.openPets);
      }),
      const SizedBox(height: 10),
      ZButton('Гарах', kind: BtnKind.ghost, onTap: () async {
        closeSheet();
        await st.logout();
        Future.delayed(const Duration(milliseconds: 200), () => st.go('welcome', back: true));
      }),
      Padding(
        padding: const EdgeInsets.only(top: 18),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          TextLink('', bold: 'Нууцлалын бодлого', color: Z.muted, onTap: openPrivacy),
          TextLink('', bold: 'Бүртгэл устгах', color: Z.danger, onTap: openDeleteAccount),
        ]),
      ),
      if (st.hasChat) Padding(padding: const EdgeInsets.only(top: 12), child: Align(alignment: Alignment.centerLeft, child: TextLink('', bold: 'Блоклосон хүмүүс', color: Z.muted, onTap: openBlocks))),
    ]);
  }
}

/// messages, calls, orders and reminders while the app is closed
class _PushRow extends StatefulWidget {
  const _PushRow();
  @override
  State<_PushRow> createState() => _PushRowState();
}

class _PushRowState extends State<_PushRow> {
  bool busy = false;

  Future<void> flip(bool on) async {
    setState(() => busy = true);
    final said = await st.setPush(on);
    if (mounted) setState(() => busy = false);
    toast(said);
  }

  @override
  Widget build(BuildContext context) {
    final s = st.push, shut = s == 'denied' && hasPushSettings, off = s == 'install' || (s == 'denied' && !shut);
    final sub = switch (s) {
      'on' => 'Апп хаалттай үед ч мессеж, дуудлага, захиалга, сануулга ирнэ.',
      'denied' when shut => 'Утасныхаа тохиргоонд Zoomies-ийн мэдэгдлийг зөвшөөрөөд буцаж ирээрэй.',
      'denied' => 'Утас, хөтчийнхөө тохиргооноос Zoomies-ийн мэдэгдлийг зөвшөөрнө үү.',
      'install' => 'iPhone дээр Safari-ийн Share → «Add to Home Screen»-ээр суулгаад, тэндээс нээж асаана.',
      _ => 'Асаавал апп хаалттай үед ч мессеж, дуудлага ирснийг мэднэ.',
    };
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(24)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Утасны мэдэгдэл', style: Z.ui(size: 14.5, weight: FontWeight.w700, color: Z.pine)),
            const SizedBox(height: 2),
            AnimatedSwitcher(duration: const Duration(milliseconds: 200), child: Text(sub, key: ValueKey(sub), style: Z.ui(size: 12.5, color: Z.muted, height: 1.4))),
          ]),
        ),
        const SizedBox(height: 12),
        BellToggle(
          on: s == 'on',
          count: st.unread,
          label: busy ? 'Түр хүлээнэ үү…' : s == 'on' ? 'Мэдэгдэл асаалттай' : shut ? 'Тохиргоо нээх' : 'Мэдэгдэл асаах',
          onTap: busy || off ? null : shut ? openPushSettings : () => flip(s != 'on'),
        ),
      ]),
    );
  }
}

/// to my organisation's page, or to signing one up
class _OrgRow extends StatelessWidget {
  const _OrgRow();
  @override
  Widget build(BuildContext context) {
    final has = st.org != null || st.orgAccount;
    return Press(
      onTap: () {
        closeSheet();
        Future.delayed(const Duration(milliseconds: 200), () => st.go('org'));
      },
      scale: .98,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(18)),
        child: Row(children: [
          IconTile(icon: 'clinic', fg: Z.pine, bg: Z.leafSoft, size: 42),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(has ? 'Миний байгууллага' : 'Байгууллагаа бүртгүүлэх', style: Z.ui(size: 14.5, weight: FontWeight.w700, color: Z.pine)),
              Text(has ? (st.orgPlace?['name'] ?? st.org?['name'] ?? 'Мэдээллээ оруулах').toString() : 'Малын эмнэлэг, асрамжийн газар', maxLines: 1, overflow: TextOverflow.ellipsis, style: Z.ui(size: 12.5, color: Z.muted)),
            ]),
          ),
          if (st.orgWaiting > 0) StatusPill('${st.orgWaiting} шинэ', 0xFF899DFE),
          const SizedBox(width: 6),
          RotatedBox(quarterTurns: 2, child: Ico('back', size: 16, color: Z.muted)),
        ]),
      ),
    );
  }
}

class _OrderRow extends StatelessWidget {
  const _OrderRow(this.o);
  final Map<String, dynamic> o;
  @override
  Widget build(BuildContext context) {
    final (label, col) = orderStatus[o['status']] ?? orderStatus['new']!;
    final at = DateTime.tryParse((o['created_at'] ?? '').toString())?.toLocal();
    final qty = ((o['items'] as List?) ?? []).fold<num>(0, (a, x) => a + ((x is Map ? x['qty'] : 0) as num? ?? 0));
    return Container(
      height: 58,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('#${o['number']}', style: Z.ui(size: 14.5, weight: FontWeight.w800, color: Z.pine)),
            Text('${at != null ? prettyDate(ymd(at)) : ''} · $qty бараа', style: Z.ui(size: 12, color: Z.muted)),
          ]),
        ),
        Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(fmt((o['total'] as num?) ?? 0), style: Z.ui(size: 14.5, weight: FontWeight.w800)),
          const SizedBox(height: 3),
          StatusPill(label, col),
        ]),
      ]),
    );
  }
}

/* ---------- privacy policy, from the bundled text ---------- */
void openPrivacy() => openSheet('privacy', (_) => const _Privacy());

class _Privacy extends StatelessWidget {
  const _Privacy();
  static Future<Map<String, dynamic>>? _doc;

  @override
  Widget build(BuildContext context) {
    _doc ??= rootBundle.loadString('assets/privacy.json').then((s) => jsonDecode(s) as Map<String, dynamic>);
    return FutureBuilder<Map<String, dynamic>>(
      future: _doc,
      builder: (_, snap) {
        if (snap.hasError) {
          return const SheetBody(title: 'Нууцлалын бодлого', children: [EmptyNote(icon: 'alert', title: 'Ачаалж чадсангүй', text: 'Нууцлалын бодлогыг нээж чадсангүй. Дахин оролдоно уу.')]);
        }
        if (!snap.hasData) return SheetBody(title: 'Нууцлалын бодлого', children: [Padding(padding: EdgeInsets.all(30), child: Center(child: Spinner(color: Z.pine)))]);
        final d = snap.data!;
        final blocks = ((d['blocks'] as List?) ?? []).cast<Map>();
        final body = Z.ui(size: 14, height: 1.6);
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 6, 20, 30 + MediaQuery.of(context).padding.bottom),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SheetHead('Нууцлалын бодлого'),
            if ((d['date'] ?? '').toString().isNotEmpty) Text(d['date'].toString(), style: Z.ui(size: 12.5, weight: FontWeight.w700, color: Z.muted)),
            for (final b in blocks)
              switch (b['t']) {
                'lead' => Padding(padding: const EdgeInsets.only(top: 12), child: Text(b['x'].toString(), style: Z.ui(size: 15.5, weight: FontWeight.w600, color: Z.pine, height: 1.55))),
                'h2' => Padding(
                    padding: const EdgeInsets.only(top: 22, bottom: 4),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (b['n'] != null) ...[
                        Container(width: 26, height: 26, decoration: const BoxDecoration(color: Z.leaf, shape: BoxShape.circle), alignment: Alignment.center, child: Text(b['n'].toString(), style: Z.ui(size: 13, weight: FontWeight.w800, color: Z.navy))),
                        const SizedBox(width: 10),
                      ],
                      Expanded(child: Padding(padding: const EdgeInsets.only(top: 2), child: Text(b['x'].toString(), style: Z.h(size: 17)))),
                    ]),
                  ),
                'li' => Padding(
                    padding: const EdgeInsets.only(top: 6, left: 4),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Container(margin: const EdgeInsets.only(top: 8, right: 10), width: 6, height: 6, decoration: const BoxDecoration(color: Z.orange, shape: BoxShape.circle)),
                      Expanded(child: _Linked(b['x'].toString(), body)),
                    ]),
                  ),
                'box' => Container(
                    margin: const EdgeInsets.only(top: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: Z.card, borderRadius: BorderRadius.circular(16), border: const Border(left: BorderSide(color: Z.blue, width: 4))),
                    child: _Linked(b['x'].toString(), body),
                  ),
                _ => Padding(padding: const EdgeInsets.only(top: 8), child: _Linked(b['x'].toString(), body)),
              },
          ]),
        );
      },
    );
  }
}

/// plain text in which an email address can be tapped
class _Linked extends StatelessWidget {
  const _Linked(this.text, this.style);
  final String text;
  final TextStyle style;
  static final _mail = RegExp(r'[\w.+-]+@[\w-]+\.[\w.]+');
  @override
  Widget build(BuildContext context) {
    final m = _mail.firstMatch(text);
    if (m == null) return Text(text, style: style);
    return Text.rich(TextSpan(style: style, children: [
      TextSpan(text: text.substring(0, m.start)),
      WidgetSpan(
        alignment: PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        child: GestureDetector(onTap: () => openUrl('mailto:${m.group(0)}'), child: Text(m.group(0)!, style: style.copyWith(color: Z.orangeDeep, fontWeight: FontWeight.w700, decoration: TextDecoration.underline))),
      ),
      TextSpan(text: text.substring(m.end)),
    ]));
  }
}

/* ---------- delete the account ---------- */
void openDeleteAccount() => openSheet('delete', (_) => const _Delete());

class _Delete extends StatefulWidget {
  const _Delete();
  @override
  State<_Delete> createState() => _DeleteState();
}

class _DeleteState extends State<_Delete> {
  final ctl = TextEditingController();
  final online = st.cloudOn;
  late final word = !online || st.viaGoogle; // no password to ask for: a typed word instead
  bool busy = false, bad = false;
  String err = '';

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  void fail(String m) => setState(() {
        busy = false;
        bad = true;
        err = m;
      });

  Future<void> go() async {
    final v = ctl.text;
    if (v.isEmpty) return fail(word ? 'УСТГАХ гэж бичнэ үү.' : 'Нууц үгээ оруулна уу.');
    if (word && v.trim().toUpperCase() != 'УСТГАХ') return fail('УСТГАХ гэж бичнэ үү.');
    setState(() => busy = true);
    if (online) {
      final u = st.user!;
      try {
        if (!word) await sb.auth.signInWithPassword(email: u.email, password: v);
      } catch (e) {
        return fail(RegExp('network|fetch|socket', caseSensitive: false).hasMatch(e.toString()) ? 'Интернэт холболтоо шалгана уу.' : 'Нууц үг буруу байна.');
      }
      // my own photo files
      for (final bucket in ['pet-photos', 'avatars', complaintBucket]) {
        try {
          final ls = await sb.storage.from(bucket).list(path: u.id);
          if (ls.isNotEmpty) await sb.storage.from(bucket).remove([for (final f in ls) '${u.id}/${f.name}']);
        } catch (_) {}
      }
      try {
        final ls = await sb.storage.from('catalog').list(path: 'orgs/${u.id}'); // my organisation's photos
        if (ls.isNotEmpty) await sb.storage.from('catalog').remove([for (final f in ls) 'orgs/${u.id}/${f.name}']);
      } catch (_) {}
      // files I sent in chats, by chat; those in a report stay until it is decided
      try {
        for (final d in await sb.storage.from(chatBucket).list(path: u.id)) {
          final ls = await sb.storage.from(chatBucket).list(path: '${u.id}/${d.name}', searchOptions: const SearchOptions(limit: 1000));
          if (ls.isNotEmpty) await sb.storage.from(chatBucket).remove([for (final f in ls) '${u.id}/${d.name}/${f.name}']);
        }
      } catch (_) {}
      try {
        await sb.rpc('delete_my_account');
      } catch (_) {
        return fail('Устгаж чадсангүй. Дахин оролдоно уу.');
      }
    }
    await st.forgetAccount();
    closeSheet();
    Future.delayed(const Duration(milliseconds: 250), () {
      st.go('welcome', back: true);
      toast('Таны бүртгэл болон бүх мэдээлэл устгагдлаа.');
    });
  }

  @override
  Widget build(BuildContext context) {
    final li = Z.ui(size: 13, color: Z.ink, height: 1.45);
    return SheetBody(title: 'Бүртгэл устгах', children: [
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: const Color(0xFFFFE9E5), borderRadius: BorderRadius.circular(18)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Ico('alert', size: 24, color: Z.danger),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Энэ үйлдлийг буцаах боломжгүй.', style: Z.ui(size: 14.5, weight: FontWeight.w800, color: Z.danger)),
              const SizedBox(height: 4),
              Text('Дараах бүх мэдээлэл ${online ? 'серверээс болон энэ утаснаас' : 'энэ утаснаас'} бүрмөсөн устна:', style: li),
              const SizedBox(height: 4),
              for (final t in ['Таны бүртгэл, нэр, имэйл, утас, профайл зураг', 'Тэжээвэр амьтад (${st.profiles.length}) болон тэдний зураг', 'Эрүүл мэндийн хөтлөл, тэмдэглэл', 'Найзууд, найзын хүсэлтүүд, чат (хоёр талаас)', 'Сагс, мэдэгдэл, бонус од'])
                Padding(padding: const EdgeInsets.only(top: 2), child: Text('•  $t', style: li)),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 16),
      ZField(
        label: word ? 'Баталгаажуулахын тулд УСТГАХ гэж бичнэ үү' : 'Баталгаажуулахын тулд нууц үгээ оруулна уу',
        controller: ctl,
        obscure: !word,
        autofill: !word ? const [AutofillHints.password] : null,
        bad: bad,
        error: err,
        onChanged: (_) {
          if (bad) setState(() => bad = false);
        },
      ),
      const SizedBox(height: 8),
      HoldButton('Бүртгэлээ бүрмөсөн устгах', onHold: go),
      const SizedBox(height: 10),
      ZButton('Болих', kind: BtnKind.ghost, onTap: closeSheet),
    ]);
  }
}
