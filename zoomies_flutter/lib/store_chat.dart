part of 'store.dart';

/// one chat as the screens show it: a friend's pet, or a group
typedef Convo = ({String id, bool group, String name, String my, String myName, PetCard? other, ChatGroup? grp});

/// a file about to be sent
typedef ChatFile = ({String kind, Uint8List bytes, String name, String ext, String mime, Map<String, dynamic> info});

const chatBucket = 'chat';
const chatMaxBytes = 50 * 1024 * 1024;

/* ---------- chats (supabase/chat.sql: text between friends; chat_plus.sql: everything else) ---------- */
extension StoreChat on Store {
  String get _chatCols => 'id, thread, ${hasPlus ? 'grp, kind, media, ' : ''}from_pet, body, deleted, created_at, read_at';

  /// both sides of a friendship; null once it has ended
  ({Pet my, PetCard other, Map<String, dynamic> req})? chatPair(String thread) {
    final r = frReqs.where((x) => x['id'].toString() == thread && x['status'] == 'accepted').firstOrNull;
    if (r == null) return null;
    final my = profiles.where((p) => p.id == r['from_pet'] || p.id == r['to_pet']).firstOrNull;
    if (my == null) return null;
    final card = frCards[(r['from_pet'] == my.id ? r['to_pet'] : r['from_pet']).toString()];
    return card == null ? null : (my: my, other: PetCard.fromServer(card), req: r);
  }

  /// a chat by its id, or null when it is closed
  Convo? convo(String id) {
    final p = chatPair(id);
    if (p != null) return (id: id, group: false, name: p.other.n, my: p.my.id, myName: p.my.name, other: p.other, grp: null);
    final g = groups.where((g) => g.id == id).firstOrNull;
    if (g == null) return null;
    return (id: id, group: true, name: g.name, my: g.myPet, myName: profiles.where((p) => p.id == g.myPet).firstOrNull?.name ?? '', other: null, grp: g);
  }

  /// every chat, pinned ones first, then the latest; friendships without a message come last
  List<Convo> convoList() {
    final all = [for (final r in frReqs) if (r['status'] == 'accepted') ?convo(r['id'].toString()), for (final g in groups) convo(g.id)!];
    int at(Convo c) => lastAt(c.id);
    all.sort((a, b) {
      final p = (isPinned(b.id) ? 1 : 0) - (isPinned(a.id) ? 1 : 0);
      if (p != 0) return p;
      final t = at(b).compareTo(at(a));
      return t != 0 ? t : a.name.compareTo(b.name);
    });
    return all;
  }

  bool isPinned(String id) => convos[id]?['pinned'] == true;
  bool isMuted(String id) => convos[id]?['muted'] == true;
  int lastAt(String id) => convos[id]?['last_at'] == null ? 0 : parseTime(convos[id]!['last_at'].toString());
  int get chatNew => chatUnread.values.fold(0, (a, b) => a + b);

  /// when the friend was last here, 0 = not known; online = the last minute and a half
  int seenAt(String id) => convos[id]?['seen'] == null ? 0 : parseTime(convos[id]!['seen'].toString());
  bool isOnline(String id) => seenAt(id) > DateTime.now().millisecondsSinceEpoch - 90000;

  bool _minePet(String id) => profiles.any((p) => p.id == id);

  /// the pet that wrote a message
  PetCard? petOf(Convo c, String pet) {
    if (c.other?.id == pet) return c.other;
    return c.grp?.people.where((p) => p.card.id == pet).firstOrNull?.card;
  }

  /* ---------- loading ---------- */

  /// unread counts, last messages, groups, statuses; also tells which of the SQL files are in place
  Future<void> loadChats() async {
    if (!cloudOn) return;
    final me = user!.id;
    List<Map<String, dynamic>>? rows;
    try {
      rows = Store._maps(await sb.rpc('my_convos'));
      if (user?.id != me) return;
      hasChat = hasPlus = true;
    } on PostgrestException catch (e) {
      if (const ['PGRST202', '42883'].contains(e.code)) hasPlus = false;
    } catch (_) {} // offline: keep what is known
    if (rows == null && !hasPlus) {
      try {
        rows = [for (final r in Store._maps(await sb.rpc('my_chats'))) {...r, 'convo': r['thread']}];
        if (user?.id != me) return;
        hasChat = true;
      } on PostgrestException catch (e) {
        if (const ['PGRST202', '42883'].contains(e.code)) hasChat = false;
      } catch (_) {}
    }
    if (hasPlus) await Future.wait([loadGroups(), loadStatuses()]);
    if (user?.id != me) return;
    if (rows != null) {
      convos = {for (final r in rows) r['convo'].toString(): r};
      chatUnread = {for (final r in rows) if ((r['unread'] as num? ?? 0) > 0) r['convo'].toString(): (r['unread'] as num).toInt()};
      if (chatOpen != null && _awake) chatUnread.remove(chatOpen);
      notes.removeWhere((n) => n.id.startsWith('chat-') && !chatUnread.containsKey(n.id.substring(5))); // read on another phone
      for (final r in rows) {
        final t = r['convo'].toString();
        if (!chatUnread.containsKey(t) || r['last_deleted'] == true || _minePet(r['last_pet'].toString())) continue;
        final text = _lineIn(t, r['last_pet'].toString(), ChatMsg.lineOf((r['last_kind'] ?? 'text').toString(), (r['last_body'] ?? '').toString(), r['last_media'] as Map?));
        if (!notes.any((n) => n.id == 'chat-$t' && n.b == text)) _chatNote(t, text, ring: false);
      }
      save();
    }
    if (hasChat) _startChatLive();
    if (hasPlus) {
      _startInbox();
      unawaited(_sweepTrash());
    }
    changed();
  }

  Future<void> loadGroups() async {
    try {
      groups = Store._maps(await sb.rpc('my_groups')).map(ChatGroup.fromRow).toList();
    } catch (_) {}
  }

  Future<void> loadStatuses() async {
    try {
      statuses = Store._maps(await sb.rpc('my_statuses')).map(ChatStatus.new).toList();
    } catch (_) {}
  }

  /// in a group the line starts with who wrote it
  String _lineIn(String id, String pet, String text) {
    final c = convo(id);
    if (c == null || !c.group || _minePet(pet)) return text;
    final who = petOf(c, pet)?.n ?? '';
    return who.isEmpty ? text : '$who: $text';
  }

  /// one line in the bell per chat, with its latest message
  void _chatNote(String id, String text, {bool ring = true}) {
    final c = convo(id);
    if (c == null) return;
    notes.removeWhere((n) => n.id == 'chat-$id');
    addNote('chat', c.group ? c.name : '${c.name} → ${c.myName}', text, action: 'chat:$id', id: 'chat-$id', ring: ring);
  }

  /* ---------- live ---------- */
  void _startChatLive() {
    if (!cloudOn || _chatChan != null) return;
    _chatChan = sb
        .channel('pet-messages')
        .onPostgresChanges(event: PostgresChangeEvent.insert, schema: 'public', table: 'pet_messages', callback: (p) => chatIn(ChatMsg.fromRow(p.newRecord), fresh: true))
        .onPostgresChanges(event: PostgresChangeEvent.update, schema: 'public', table: 'pet_messages', callback: (p) => chatIn(ChatMsg.fromRow(p.newRecord)))
      ..subscribe();
  }

  /// small signals for this person only: someone is typing, a new status, a changed group; and "I am here" once a minute
  void _startInbox() {
    if (!cloudOn || _inbox != null) return;
    _inbox = sb
        .channel('inbox:${user!.id}', opts: const RealtimeChannelConfig(private: true))
        .onBroadcast(event: 'typing', callback: (p) {
          final d = p['payload'] is Map ? p['payload'] as Map : p;
          _typingIn(d['convo'].toString(), d['pet'].toString());
        })
        .onBroadcast(event: 'status', callback: (_) => loadStatuses().then((_) => changed()))
        .onBroadcast(event: 'groups', callback: (_) => loadChats())
        .onBroadcast(event: 'feed', callback: (p) {
          feed.signal(p['payload'] is Map ? p['payload'] as Map : p);
          changed();
        })
      ..subscribe();
    chatHere(true);
    _pingT = Timer.periodic(const Duration(seconds: 60), (_) {
      if (!_awake) return;
      chatHere(true);
      if (chatList || chatOpen != null) loadChats(); // who is online now
    });
  }

  void chatHere(bool here) {
    if (cloudOn && hasPlus) sb.rpc('chat_ping', params: {'p_here': here}).then((_) {}, onError: (_) {});
  }

  void _typingIn(String id, String pet) {
    final until = DateTime.now().millisecondsSinceEpoch + 5000;
    typing[id] = (pet: pet, until: until);
    _seenNow(id);
    changed();
    Future.delayed(const Duration(milliseconds: 5100), () {
      if (typing[id]?.until == until) {
        typing.remove(id);
        changed();
      }
    });
  }

  void _seenNow(String id) {
    if (convo(id)?.group == false) convos.putIfAbsent(id, () => {'convo': id})['seen'] = DateTime.now().toUtc().toIso8601String();
  }

  /// called on every key press; tells the others at most once in 3 seconds
  void typed(Convo c) {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!hasPlus || now - _typedAt < 3000) return;
    _typedAt = now;
    sb.rpc('chat_typing', params: {'p_convo': c.id, 'p_pet': c.my}).then((_) {}, onError: (_) {});
  }

  /// a message arrived ([fresh]), or one of them was read or taken back
  Future<void> chatIn(ChatMsg m, {bool fresh = false}) async {
    if (convo(m.thread) == null) {
      // friends, or in a group, since a moment ago
      await loadFriends().catchError((_) => false);
      if (hasPlus) await loadGroups();
    }
    final c = convo(m.thread);
    if (c == null) return;
    final list = chatMsgs[m.thread];
    if (list != null && (fresh || list.any((x) => x.id == m.id))) _chatMerge(m.thread, [m]);
    if (fresh || convos[m.thread]?['last_at'] == m.at) _lastIs(m);
    if (fresh && !_minePet(m.pet)) {
      typing.remove(m.thread);
      _seenNow(m.thread);
      final quiet = m.kind == 'note' || (m.kind == 'call' && m.read);
      if (chatOpen == m.thread && _awake) {
        markChatRead(m.thread);
      } else if (!quiet) {
        chatUnread[m.thread] = (chatUnread[m.thread] ?? 0) + 1;
        final muted = isMuted(m.thread), text = _lineIn(m.thread, m.pet, m.line);
        _chatNote(m.thread, text, ring: !muted);
        if (!muted && !chatList) toast('${c.name}: ${text.length > 80 ? '${text.substring(0, 80)}…' : text}');
      }
    }
    changed();
  }

  void _lastIs(ChatMsg m) {
    final r = convos.putIfAbsent(m.thread, () => {'convo': m.thread});
    if (r['last_at'] != null && parseTime(r['last_at'].toString()) > m.time) return;
    r.addAll({'last_pet': m.pet, 'last_kind': m.kind, 'last_body': m.text, 'last_media': m.media, 'last_deleted': m.deleted, 'last_at': m.at});
  }

  bool get _awake {
    final s = WidgetsBinding.instance.lifecycleState;
    return s == null || s == AppLifecycleState.resumed;
  }

  void _chatMerge(String thread, List<ChatMsg> rows) {
    final by = {for (final m in chatMsgs[thread] ?? <ChatMsg>[]) m.id: m};
    for (final m in rows) {
      m.bytes ??= by[m.id]?.bytes; // a photo I sent: the phone still has it
      by[m.id] = m;
    }
    chatMsgs[thread] = by.values.toList()..sort((a, b) => b.at.compareTo(a.at));
  }

  /// the latest messages of one chat, or with [older] the ones before those already here; false when it could not be read
  Future<bool> loadChat(String thread, {bool older = false}) async {
    const page = 40;
    final have = (chatMsgs[thread] ?? []).where((m) => m.state == 'ok');
    if (older && (chatDone.contains(thread) || have.isEmpty)) return true;
    try {
      var q = sb.from('pet_messages').select(_chatCols).eq(convo(thread)?.group == true ? 'grp' : 'thread', thread);
      if (older) q = q.lt('created_at', have.last.at);
      final rows = Store._maps(await q.order('created_at', ascending: false).limit(page)).map(ChatMsg.fromRow).toList();
      if (rows.length < page && (older || have.isEmpty)) chatDone.add(thread);
      _chatMerge(thread, rows);
      if (!older && chatOpen == thread && _awake) markChatRead(thread);
      changed();
      return true;
    } catch (_) {
      return false;
    }
  }

  void markChatRead(String thread) {
    final had = (chatUnread.remove(thread) ?? 0) > 0 || (chatMsgs[thread] ?? []).any((m) => !m.read && !_minePet(m.pet));
    final n = notes.length;
    notes.removeWhere((x) => x.id == 'chat-$thread');
    if (n != notes.length) save();
    changed();
    clearNotice('chat-$thread');
    if (!had) return;
    for (final m in chatMsgs[thread] ?? <ChatMsg>[]) {
      if (!_minePet(m.pet)) m.read = true;
    }
    (hasPlus ? sb.rpc('read_convo', params: {'p_convo': thread}) : sb.rpc('read_pet_messages', params: {'p_thread': thread})).then((_) {}, onError: (_) {});
  }

  void markAllRead() {
    for (final id in chatUnread.keys.toList()) {
      markChatRead(id);
    }
  }

  Future<void> setPref(String id, {bool? pinned, bool? muted}) async {
    final r = convos.putIfAbsent(id, () => {'convo': id});
    final was = (r['pinned'], r['muted']);
    r['pinned'] = pinned ?? r['pinned'] == true;
    r['muted'] = muted ?? r['muted'] == true;
    changed();
    dynamic ok;
    try {
      ok = await sb.rpc('chat_pref', params: {'p_convo': id, 'p_pinned': r['pinned'], 'p_muted': r['muted']});
    } catch (_) {}
    if (ok == true) return;
    r['pinned'] = was.$1;
    r['muted'] = was.$2;
    changed();
    toast('Хадгалж чадсангүй. Дахин оролдоно уу.');
  }

  /* ---------- sending ---------- */

  /// puts a file into the private chat folder; its path, or null when it did not go
  Future<String?> _putFile(String folder, ChatFile f) async {
    final path = '${user!.id}/$folder/${uuid()}.${f.ext}';
    try {
      await sb.storage.from(chatBucket).uploadBinary(path, f.bytes, fileOptions: FileOptions(contentType: f.mime, cacheControl: '3600')).timeout(const Duration(minutes: 5));
      return path;
    } catch (e) {
      debugPrint('chat file $e');
      return null;
    }
  }

  Future<void> sendText(Convo c, String text, {String kind = 'text'}) async {
    final body = text.trim();
    if (body.isEmpty) return;
    await _send(c, ChatMsg(id: uuid(), thread: c.id, pet: c.my, text: body, at: '', kind: kind));
  }

  Future<void> sendFile(Convo c, ChatFile f, {String text = ''}) async {
    if (f.bytes.length > chatMaxBytes) return toast('Файл 50 МБ-аас том байна. Богино бичлэг эсвэл жижиг файл сонгоно уу.');
    await _send(c, ChatMsg(id: uuid(), thread: c.id, pet: c.my, text: text.trim(), at: '', kind: f.kind, media: {'name': f.name, 'size': f.bytes.length, ...f.info}, bytes: f.bytes, mime: f.mime, ext: f.ext));
  }

  /// one that could not go stays in the chat and can be sent again
  Future<void> resend(ChatMsg m) async {
    final c = convo(m.thread);
    if (c != null) await _send(c, m);
  }

  /// shows the message at once and sends it
  Future<void> _send(Convo c, ChatMsg m) async {
    m
      ..at = DateTime.now().toUtc().toIso8601String()
      ..state = 'sending';
    _chatMerge(c.id, [m]);
    _lastIs(m);
    changed();
    String r = 'offline';
    var up = true;
    if (m.bytes != null && m.path.isEmpty) {
      final path = await _putFile(c.id, (kind: m.kind, bytes: m.bytes!, name: m.name, ext: m.ext, mime: m.mime, info: const {}));
      up = path != null;
      if (up) m.media!['path'] = path;
    }
    if (up) {
      final job = _chatQueue.then((_) async {
        // one after another, so two quick messages keep their order
        try {
          r = (await (hasPlus
                      ? sb.rpc('send_chat', params: {'p_id': m.id, 'p_convo': c.id, 'p_pet': m.pet, 'p_kind': m.kind, 'p_body': m.text, 'p_media': m.media})
                      : sb.rpc('send_pet_message', params: {'p_id': m.id, 'p_thread': c.id, 'p_pet': m.pet, 'p_body': m.text}))
                  .timeout(const Duration(seconds: 20)))
              .toString();
        } catch (_) {}
      });
      _chatQueue = job;
      await job;
    }
    if (r == 'sent') {
      m.state = 'ok'; // the live copy may already have taken its place
    } else {
      m.state = 'failed';
      if (r == 'nofile') m.media!.remove('path');
      toast(switch (r) {
        'closed' => c.group ? 'Та энэ бүлэгт байхгүй байна.' : 'Та хоёр найз биш болсон тул чат хаагдсан.',
        'banned' => 'Таны чатлах эрхийг хаасан байна. Асуух зүйл байвал zoomiesapp55@gmail.com хаягаар бичээрэй.',
        'slow' => 'Хэт олон мессеж илгээлээ. Түр хүлээгээд дахин оролдоно уу.',
        _ => 'Илгээж чадсангүй. Мессеж дээрээ дарж дахин илгээнэ үү.',
      });
      if (r == 'closed') loadFriends().catchError((_) => false).then((_) => loadChats());
    }
    changed();
  }

  /// takes my message back: its text and file are erased for everyone
  Future<void> dropChatMsg(ChatMsg m) async {
    if (m.state != 'ok') {
      chatMsgs[m.thread]?.remove(m);
      changed();
      return;
    }
    dynamic ok;
    try {
      ok = await sb.rpc('delete_pet_message', params: {'p_id': m.id});
    } catch (_) {}
    if (ok != true) return toast('Устгаж чадсангүй. Дахин оролдоно уу.');
    for (final x in (chatMsgs[m.thread] ?? <ChatMsg>[]).where((x) => x.id == m.id)) {
      x
        ..deleted = true
        ..text = ''
        ..media = null
        ..bytes = null;
      if (convos[x.thread]?['last_at'] == x.at) _lastIs(x);
    }
    changed();
    if (hasPlus) unawaited(_sweepTrash());
  }

  /// files of messages, chats and statuses that are gone
  Future<void> _sweepTrash() async {
    try {
      final r = await sb.rpc('my_chat_trash');
      final paths = [for (final x in r as List) (x is Map ? x.values.first : x).toString()];
      if (paths.isNotEmpty) await sb.storage.from(chatBucket).remove(paths);
    } catch (_) {}
  }

  /// a link that opens one private file for an hour; null when it is gone or the phone is offline
  Future<String?> fileUrl(String path, {String? saveAs}) async {
    final key = saveAs == null ? path : '$path?', now = DateTime.now().millisecondsSinceEpoch;
    final have = _urls[key];
    if (have != null && have.until > now) return have.url;
    try {
      final url = await sb.storage.from(chatBucket).createSignedUrl(path, 3600, download: saveAs == null ? null : DownloadBehavior.named(saveAs));
      _urls[key] = (url: url, until: now + 50 * 60000);
      return url;
    } catch (_) {
      return null;
    }
  }

  String? urlNow(String path) {
    final u = _urls[path];
    return u != null && u.until > DateTime.now().millisecondsSinceEpoch ? u.url : null;
  }

  /* ---------- groups ---------- */
  Future<String?> makeGroup(String name, String pet, List<String> friends) async {
    final id = uuid();
    String r = '';
    try {
      r = (await sb.rpc('make_group', params: {'p_id': id, 'p_name': name, 'p_pet': pet, 'p_friends': friends})).toString();
    } catch (_) {}
    if (r != 'ok') {
      toast(switch (r) {
        'banned' => 'Таны чатлах эрхийг хаасан байна.',
        'busy' => 'Өнөөдөр олон бүлэг үүсгэсэн байна. Маргааш дахин оролдоно уу.',
        _ => 'Бүлэг үүсгэж чадсангүй. Дахин оролдоно уу.',
      });
      return null;
    }
    await loadChats();
    return id;
  }

  /// [action]: add, rename, remove, leave, delete
  Future<bool> changeGroup(String id, String action, {String? name, String? pet, List<String>? friends}) async {
    dynamic ok;
    try {
      ok = await sb.rpc('change_group', params: {'p_grp': id, 'p_action': action, 'p_name': name, 'p_pet': pet, 'p_friends': friends});
    } catch (_) {}
    if (ok != true) {
      toast('Болсонгүй. Дахин оролдоно уу.');
      return false;
    }
    if (action == 'leave' || action == 'delete') {
      groups.removeWhere((g) => g.id == id);
      _chatGone(id);
    }
    await loadChats();
    return true;
  }

  /* ---------- statuses ---------- */
  Future<bool> postStatus(String pet, {ChatFile? file, StatusLook? look}) async {
    String r = 'offline';
    String? path;
    if (file != null) {
      if (file.bytes.length > chatMaxBytes) {
        toast('Файл 50 МБ-аас том байна. Богино бичлэг сонгоно уу.');
        return false;
      }
      path = await _putFile('status', file);
    }
    if (file == null || path != null) {
      final p = {'p_id': uuid(), 'p_pet': pet, 'p_kind': file?.kind ?? 'text', 'p_body': look?.plain ?? '', 'p_media': file == null ? null : {'path': path, 'name': file.name, ...file.info}};
      try {
        r = (await sb.rpc('post_status', params: {...p, if (look != null) 'p_look': look.toJson()})).toString();
      } on PostgrestException catch (e) {
        // the server does not know about placed words yet: they go as plain words under the picture
        if (look != null && const ['PGRST202', '42883'].contains(e.code)) {
          try {
            r = (await sb.rpc('post_status', params: p)).toString();
          } catch (_) {}
        }
      } catch (_) {}
    }
    if (r == 'sent') {
      await loadStatuses();
      changed();
      return true;
    }
    toast(switch (r) {
      'banned' => 'Таны чатлах эрхийг хаасан байна.',
      'busy' => 'Өнөөдөр олон төлөв нэмсэн байна. Маргааш дахин оролдоно уу.',
      _ => 'Төлөв нэмж чадсангүй. Дахин оролдоно уу.',
    });
    return false;
  }

  void seeStatus(ChatStatus s) {
    if (s.mine || s.seen) return;
    s.seen = true;
    changed();
    sb.rpc('see_status', params: {'p_id': s.id}).then((_) {}, onError: (_) {});
  }

  Future<bool> dropStatus(ChatStatus s) async {
    dynamic ok;
    try {
      ok = await sb.rpc('delete_status', params: {'p_id': s.id});
    } catch (_) {}
    if (ok != true) {
      toast('Устгаж чадсангүй. Дахин оролдоно уу.');
      return false;
    }
    statuses.remove(s);
    changed();
    unawaited(_sweepTrash());
    return true;
  }

  /* ---------- block and report ---------- */
  void _chatGone(String thread) {
    chatMsgs.remove(thread);
    chatUnread.remove(thread);
    chatDone.remove(thread);
    convos.remove(thread);
    notes.removeWhere((n) => n.id == 'chat-$thread');
    save();
  }

  /// ends every friendship with this pet's owner and stops new requests from them. [pet]: who, in a group
  Future<bool> blockFriend(String thread, {String? pet}) async {
    dynamic ok;
    try {
      ok = hasPlus ? await sb.rpc('block_in', params: {'p_convo': thread, 'p_pet': pet}) : await sb.rpc('block_friend', params: {'p_thread': thread});
    } catch (_) {}
    if (ok != true) {
      toast('Блоклож чадсангүй. Дахин оролдоно уу.');
      return false;
    }
    await _afterBlock(thread, pet);
    return true;
  }

  Future<void> _afterBlock(String thread, String? pet) async {
    if (pet == null) {
      _chatGone(thread);
    } else {
      chatMsgs[thread]?.removeWhere((m) => m.pet == pet); // what they write in the group is hidden from me
    }
    await loadFriends().catchError((_) => false);
    await loadChats();
  }

  Future<bool> reportFriend(String thread, String reason, String note, bool block, {String? pet}) async {
    dynamic r;
    try {
      r = hasPlus
          ? await sb.rpc('report_in', params: {'p_convo': thread, 'p_pet': pet, 'p_reason': reason, 'p_note': note, 'p_block': block})
          : await sb.rpc('report_friend', params: {'p_thread': thread, 'p_reason': reason, 'p_note': note, 'p_block': block});
    } catch (_) {}
    if (r != 'sent') {
      toast(r == 'busy' ? 'Өнөөдөр олон гомдол илгээсэн байна. Маргааш дахин оролдоно уу.' : 'Илгээж чадсангүй. Дахин оролдоно уу.');
      return false;
    }
    if (block) await _afterBlock(thread, pet);
    return true;
  }

  /// people I blocked; null when the list could not be read
  Future<List<Map<String, dynamic>>?> loadBlocks() async {
    try {
      return Store._maps(await sb.rpc('my_blocks'));
    } catch (_) {
      return null;
    }
  }

  Future<bool> unblock(String id) async {
    try {
      return await sb.rpc('unblock_friend', params: {'p_id': id}) == true;
    } catch (_) {
      return false;
    }
  }
}
