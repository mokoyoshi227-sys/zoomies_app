part of 'store.dart';

const complaintBucket = 'complaints';

/// what a complaint is about, and how far it has come: the words for who wrote it, and for the clinic
const complaintWhat = {'death': 'Нас барсан', 'injury': 'Гэмтэж бэртсэн', 'care': 'Буруу эмчилгээ', 'other': 'Бусад'};
const complaintStatus = {
  'new': ('Илгээсэн', 'Хариу хүлээж буй', 0xFF4A5FD9),
  'checking': ('Шалгаж байна', 'Админ шалгаж байна', 0xFF4A5FD9),
  'answered': ('Хариу ирсэн', 'Хариулсан', 0xFF070F36),
  'solved': ('Шийдвэрлэсэн', 'Шийдвэрлэсэн', 0xFF2E7D32),
  'declined': ('Хаасан', 'Хаасан', 0xFFC7361B),
  'withdrawn': ('Буцаан авсан', 'Буцаан авсан', 0xFF5B6380),
};
bool complaintOpen(Map c) => const ['new', 'checking', 'answered'].contains(c['status']);

/* ---------- complaints about a vet or a clinic (supabase/complaints.sql): seen by who wrote it, that clinic and the admin ---------- */
extension StoreComplaint on Store {
  /// what the clinic has not answered yet
  bool complaintWaits(Map c) => complaintOpen(c) && c['reply'] == null;
  int get complaintsWaiting => clinicComplaints.where(complaintWaits).length;

  /// "Гомдол гаргах" is offered on this page: signed in, the server is ready, and it is not my own page
  bool canComplain(String kind, Object? id) => hasComplaints && cloudOn && !scoreOf(kind, id).own;

  Future<void> loadComplaints() async {
    if (!cloudOn) return;
    final me = user!.id;
    try {
      final mine = Store._maps(await sb.rpc('my_complaints'));
      final about = isClinicOrg && orgStatus == 'approved' ? Store._maps(await sb.rpc('clinic_complaints')) : <Map<String, dynamic>>[];
      if (user?.id != me) return; // signed out meanwhile
      complaints = mine;
      clinicComplaints = about;
      hasComplaints = true;
      if (_cmpSeen == null) {
        final saved = prefs.getStringList('zoomies.complaints.$me');
        _cmpSeen = {...?saved};
        if (saved == null) _saveSeen(mine); // the first time on this phone: how it stands today is not news
      }
    } on PostgrestException catch (e) {
      if (!const ['PGRST202', '42883'].contains(e.code)) return;
      hasComplaints = false; // complaints.sql has not been run
    } catch (_) {
      return; // offline: keep what is known
    }
    changed();
    if (hasComplaints) _startComplaintsLive();
  }

  /* what is new in my own complaints since I last opened them: an answer, the admin's words, or how it ended */
  String _cmpMark(Map c) => '${c['id']}|${c['status']}|${c['reply_at']}|${c['note_at']}';
  bool complaintNew(Map c) => _cmpSeen != null && !_cmpSeen!.contains(_cmpMark(c));
  int get complaintNews => complaints.where(complaintNew).length;

  void _saveSeen(Iterable<Map> rows) {
    final ids = {for (final c in rows) c['id'].toString()};
    _cmpSeen = {...?_cmpSeen?.where((m) => !ids.contains(m.split('|').first)), for (final c in rows) _cmpMark(c)};
    unawaited(prefs.setStringList('zoomies.complaints.${user!.id}', [..._cmpSeen!]));
  }

  void complaintSaw(Map c) {
    final action = 'complaint:${c['id']}';
    final unread = notes.where((n) => n.action == action && !n.read).toList();
    if (!complaintNew(c) && unread.isEmpty) return;
    for (final n in unread) {
      n.read = true;
    }
    if (_cmpSeen != null) _saveSeen([c]);
    save();
    changed();
  }

  void _startComplaintsLive() {
    if (_cmpChan != null || !cloudOn) return;
    _cmpChan = sb
        .channel('complaints')
        .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'complaints', callback: (_) {
          _cmpT?.cancel(); // several at once are read together
          _cmpT = Timer(const Duration(milliseconds: 400), complaintsMoved);
        })
      ..subscribe();
  }

  /// reads them again and says what has changed
  Future<void> complaintsMoved() async {
    final was = {for (final c in complaints) c['id']: c}, had = {for (final c in clinicComplaints) c['id']};
    await loadComplaints();
    for (final c in complaints) {
      final o = was[c['id']];
      if (o == null || _cmpMark(o) == _cmpMark(c)) continue;
      final answered = o['reply_at'] != c['reply_at'], words = o['note_at'] != c['note_at'];
      final t = answered
          ? 'Гомдолд тань хариу ирлээ'
          : o['status'] == c['status']
              ? (words ? 'Админ гомдлын тань талаар бичлээ' : '')
              : switch (c['status']) { 'checking' => 'Гомдлыг тань шалгаж байна', 'solved' => 'Гомдол шийдвэрлэгдлээ', 'declined' => 'Гомдлыг хаалаа', _ => '' };
      if (t.isEmpty) continue;
      addNote('mail', t, '№${c['number']} · ${c['clinic_name']}', action: 'complaint:${c['id']}');
      toast(t);
    }
    for (final c in clinicComplaints) {
      if (had.contains(c['id']) || c['status'] != 'new') continue;
      addNote('mail', 'Шинэ гомдол ирлээ', '№${c['number']} · ${c['pet_name']}', action: 'tab:org');
      toast('Шинэ гомдол ирлээ.');
    }
  }

  void _clearComplaints() {
    _cmpT?.cancel();
    if (_cmpChan != null) sb.removeChannel(_cmpChan!);
    _cmpChan = null;
    complaints = [];
    clinicComplaints = [];
    _cmpSeen = null;
    hasComplaints = false;
  }

  /* ---------- writing, answering, closing: each returns what went wrong, or null ---------- */
  Future<String> complaintUpload(String dataUrl) async {
    final path = '${user!.id}/${uuid()}.jpg';
    await sb.storage.from(complaintBucket).uploadBinary(path, base64Decode(dataUrl.split(',').last), fileOptions: const FileOptions(contentType: 'image/jpeg'));
    return path;
  }

  /// photos that were not sent after all; the server keeps those a complaint holds
  void complaintDrop(List<String> paths) {
    if (paths.isNotEmpty) sb.storage.from(complaintBucket).remove(paths).then((_) {}, onError: (_) {});
  }

  /// a link that opens one photo for an hour
  Future<String?> complaintPhoto(String path) async {
    final now = DateTime.now().millisecondsSinceEpoch, have = _urls[path];
    if (have != null && have.until > now) return have.url;
    try {
      final url = await sb.storage.from(complaintBucket).createSignedUrl(path, 3600);
      _urls[path] = (url: url, until: now + 50 * 60000);
      return url;
    } catch (_) {
      return null;
    }
  }

  Future<String?> _complaintCall(String fn, Map<String, dynamic> params) async {
    try {
      final r = await sb.rpc(fn, params: params);
      if (r == 'busy') return 'Өдөрт 3 хүртэл гомдол гаргаж болно. Маргааш дахин оролдоно уу.';
    } on PostgrestException catch (e) {
      final m = e.message;
      await loadComplaints();
      if (m.contains('own page')) return 'Өөрийн эмнэлэгт гомдол гаргах боломжгүй.';
      if (m.contains('closed')) return 'Энэ гомдол аль хэдийн хаагдсан байна.';
      if (m.contains('not found') || m.contains('not your')) return 'Мэдээлэл шинэчлэгдсэн байна. Дахин нээнэ үү.';
      if (m.contains('wrong photo')) return 'Зургийг хавсаргаж чадсангүй. Зургаа хасаад дахин нэмнэ үү.';
      return 'Илгээж чадсангүй. Дахин оролдоно уу.';
    } catch (_) {
      return 'Интернэт холболтоо шалгаад дахин оролдоно уу.';
    }
    await loadComplaints();
    return null;
  }

  Future<String?> sendComplaint({required String id, required String kind, required String place, String? pet, String petName = '', required String what, required String day, required String body, required String phone, List<String> photos = const []}) async {
    final err = await _complaintCall('complain', {'p_id': id, 'p_kind': kind, 'p_place': place, 'p_pet': pet, 'p_pet_name': petName, 'p_what': what, 'p_day': day, 'p_body': body, 'p_phone': phone, 'p_photos': photos});
    if (err == null) _saveSeen(complaints.where((c) => c['id'] == id));
    return err;
  }

  Future<String?> answerComplaint(String id, String text) => _complaintCall('answer_complaint', {'p_id': id, 'p_text': text});

  /// [status]: 'solved' or 'withdrawn'
  Future<String?> closeComplaint(String id, String status) async {
    final c = complaints.where((c) => c['id'] == id).firstOrNull, was = c?['status'];
    c?['status'] = status; // so that the live change which follows is not told to me as news
    final err = await _complaintCall('close_complaint', {'p_id': id, 'p_status': status});
    if (err != null && c?['status'] == status) c!['status'] = was;
    if (err == null) _saveSeen(complaints.where((c) => c['id'] == id));
    changed();
    return err;
  }
}
