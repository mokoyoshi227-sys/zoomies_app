import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'models.dart';
import 'store.dart';
import 'util.dart';

/* ---------- the newsfeed (supabase/feed.sql): posts of every pet, likes, comments, saved posts, pets to follow ---------- */

const feedBucket = 'feed';
String feedBase = '$sbUrl/storage/v1/object/public/$feedBucket/'; // changed only by tests
String feedUrl(String path) => '$feedBase$path';

String _s(dynamic v) => (v ?? '').toString();
int _i(dynamic v) => (v as num?)?.toInt() ?? 0;

/// one photo or video of a post
class FeedMedia {
  FeedMedia(Map m) : kind = _s(m['kind']), path = _s(m['path']), w = (m['w'] as num?)?.toDouble() ?? 0, h = (m['h'] as num?)?.toDouble() ?? 0, dur = (m['dur'] as num?)?.toDouble() ?? 0, thumb = _s(m['thumb']);
  final String kind, path, thumb;
  final double w, h, dur;
  bool get video => kind == 'video';
  String get url => feedUrl(path);

  /// width to height; a square when the phone could not tell
  double get ratio => w > 0 && h > 0 ? w / h : 1;
}

class FeedPost {
  FeedPost(Map r)
      : id = _s(r['id']), mine = r['mine'] == true, body = _s(r['body']), at = _s(r['created_at']), likes = _i(r['likes']), comments = _i(r['comments']), liked = r['liked'] == true, saved = r['saved'] == true,
        media = [for (final m in (r['media'] as List? ?? const []).whereType<Map>()) FeedMedia(m)],
        card = PetCard.fromServer({'id': r['pet'], 'name': r['pet_name'], 'kind': r['pet_kind'], 'breed': r['breed'], 'photo_path': r['photo_path']}),
        handle = _s(r['handle']), aud = _s(r['aud']).isEmpty ? 'all' : _s(r['aud']), back = _s(r['back']);
  final String id, body, at;
  final String aud; // who sees it: 'all', 'follow' (the pet's followers) or 'me'
  final String back; // the colour behind a post of words: '' = the app picks, '0'-'7', or '#rrggbb'
  final bool mine;
  final PetCard card;
  final List<FeedMedia> media;
  String handle; // the pet's @name, without the @; empty = none yet
  String get text => body.trim();
  int likes, comments;
  bool liked, saved;
  int get time => parseTime(at);
}

class FeedComment {
  FeedComment(Map r)
      : id = _s(r['id']), text = _s(r['body']), at = _s(r['created_at']), mine = r['mine'] == true, canDrop = r['can_drop'] == true,
        card = PetCard.fromServer({'id': r['pet'], 'name': r['pet_name'], 'kind': r['pet_kind'], 'photo_path': r['photo_path']}),
        handle = _s(r['handle']), root = _s(r['root']), to = _s(r['reply_name']), sending = false;
  /// mine, shown at once while it is on its way
  FeedComment.now(this.id, Pet pet, this.text, {this.root = '', this.to = '', this.handle = ''}) : at = DateTime.now().toUtc().toIso8601String(), mine = true, canDrop = false, card = PetCard.ofPet(pet, ''), sending = true;
  final String id, text, at;
  final String root; // the comment it stands under; '' = it stands by itself
  final String to; // an answer to an answer: for whom
  final bool sending;
  String handle;
  final bool mine, canDrop;
  final PetCard card;
  int get time => parseTime(at);
}

/// a pet's page
class FeedPet {
  FeedPet(Map r)
      : bio = _s(r['bio']), posts = _i(r['posts']), followers = _i(r['followers']), following = _i(r['following']), followed = r['followed'] == true, mine = r['mine'] == true, handle = _s(r['handle']), card = PetCard.fromServer(r);
  final PetCard card;
  final bool mine;
  String bio, handle;
  int posts, followers;
  final int following;
  final bool followed; // when it was read; now: feed.follows
}

/// tags are written inside the words, as #hashtag
final tagRe = RegExp(r'#[0-9A-Za-zА-Яа-яЁёӨөҮү_]{2,40}');

/// what a pet's @name may be: small latin letters, numbers, a dot, _
bool handleOk(String s) => RegExp(r'^[a-z0-9_][a-z0-9_.]{1,28}[a-z0-9_]$').hasMatch(s) && !s.contains('..');

/// a first idea for it, from the pet's name: "Хоггий" → "khoggii"
String handleFrom(String name) {
  const l = {
    'а': 'a', 'б': 'b', 'в': 'v', 'г': 'g', 'д': 'd', 'е': 'ye', 'ё': 'yo', 'ж': 'j', 'з': 'z', 'и': 'i', 'й': 'i', 'к': 'k', 'л': 'l', 'м': 'm', 'н': 'n', 'о': 'o', 'ө': 'u', 'п': 'p', //
    'р': 'r', 'с': 's', 'т': 't', 'у': 'u', 'ү': 'u', 'ф': 'f', 'х': 'kh', 'ц': 'ts', 'ч': 'ch', 'ш': 'sh', 'щ': 'sh', 'ы': 'y', 'э': 'e', 'ю': 'yu', 'я': 'ya', ' ': '_', '-': '_',
  };
  var s = [for (final c in name.trim().toLowerCase().split('')) l[c] ?? (RegExp('[a-z0-9_]').hasMatch(c) ? c : '')].join();
  if (s.length > 24) s = s.substring(0, 24);
  return s.isEmpty ? '' : s.length < 3 ? '${s}_pet' : s;
}

/// one list of posts: everybody's, of the pets I follow, saved, one pet's, or found by a word
class FeedList {
  final List<String> ids = [];
  bool loaded = false, busy = false, done = false, failed = false;
  String last = ''; // the time of the last one, exactly as the server says it
  int turn = 0;
}

class Feed extends ChangeNotifier {
  /// null = not known yet; false = feed.sql has not been run
  bool? ready;
  bool names = false; // the server knows @names (an earlier feed.sql did not)
  final Map<String, FeedPost> posts = {};
  final Map<String, FeedList> lists = {};
  final Map<String, List<FeedComment>> comments = {};
  final Map<String, FeedPet> pets = {};
  final Set<String> following = {}; // pets seen as followed: the one place that knows it
  final Map<String, int> _followedAt = {}; // when I last changed it, in steps of [_step]
  final Map<String, bool> _wish = {}; // being told to the server now
  int _step = 0;
  int _life = 0; // another person signed in: what was asked before no longer counts

  void clear() {
    _life++;
    posts.clear();
    lists.clear();
    comments.clear();
    pets.clear();
    following.clear();
    _wish.clear();
    notifyListeners();
  }

  /// what the server says about following, unless it was asked before my last tap
  void _heard(String pet, bool on, int asked) {
    if (_wish.containsKey(pet) || asked < (_followedAt[pet] ?? 0)) return;
    on ? following.add(pet) : following.remove(pet);
  }

  static List<Map<String, dynamic>> _maps(dynamic r) => [for (final x in (r as List? ?? const [])) Map<String, dynamic>.from(x as Map)];

  FeedList list(String key) => lists.putIfAbsent(key, FeedList.new);
  List<FeedPost> of(String key) => [for (final id in list(key).ids) ?posts[id]];

  void _take(Map<String, dynamic> r, int asked) {
    final p = FeedPost(r);
    posts[p.id] = p;
    if (r.containsKey('handle')) names = true;
    if (r.containsKey('followed')) _heard(p.card.id, r['followed'] == true, asked);
  }

  /// [key]: 'all', 'follow', 'saved', 'pet:id' or 'q:words'. The first page, or with [more] the next one.
  Future<void> load(String key, {bool more = false}) async {
    final l = list(key);
    if (!st.cloudOn || (more && (l.busy || l.done || !l.loaded))) return;
    final life = _life, turn = ++l.turn, asked = _step;
    l.busy = true;
    l.failed = false;
    if (more || !l.loaded) notifyListeners();
    List<Map<String, dynamic>>? rows;
    try {
      rows = _maps(await sb.rpc('feed', params: {
        'p_mode': key.startsWith('pet:') ? 'pet' : key.startsWith('q:') ? 'all' : key,
        if (more) 'p_before': l.last,
        if (key.startsWith('pet:')) 'p_pet': key.substring(4),
        if (key.startsWith('q:')) 'p_q': key.substring(2),
      }));
      ready = true;
    } on PostgrestException catch (e) {
      if (const ['PGRST202', '42883'].contains(e.code)) ready = false;
    } catch (_) {}
    if (life != _life || turn != l.turn) return;
    l.busy = false;
    if (rows == null) {
      l.failed = true;
    } else {
      for (final r in rows) {
        _take(r, asked);
      }
      if (!more) l.ids.clear();
      l.ids.addAll([for (final r in rows) if (!l.ids.contains(_s(r['id']))) _s(r['id'])]);
      if (rows.isNotEmpty) l.last = _s(rows.last['created_at']);
      l.loaded = true;
      l.done = rows.length < 15;
    }
    notifyListeners();
    if (key == 'all' && !more && ready == true) unawaited(_sweep());
  }

  /// one post by its id, for a link; null = gone, or not for me
  Future<FeedPost?> one(String id) async {
    final asked = _step;
    try {
      final rows = _maps(await sb.rpc('feed', params: {'p_mode': 'one', 'p_post': id}));
      if (rows.isEmpty) {
        _forget(id);
        return null;
      }
      _take(rows.first, asked);
      notifyListeners();
    } catch (_) {} // offline: what is known stays
    return posts[id];
  }

  Future<List<FeedPet>?> find(String q) async {
    try {
      return [for (final r in _maps(await sb.rpc('feed_find', params: {'p_q': q}))) FeedPet(r)];
    } catch (_) {
      return null;
    }
  }

  /// the server does not know this way of calling yet: an earlier feed.sql
  static bool _old(Object e) => e is PostgrestException && const ['PGRST202', '42883'].contains(e.code);
  static const oldServer = 'Энэ боломж сервер шинэчлэгдсэний дараа нээгдэнэ.';

  void _forget(String id) {
    posts.remove(id);
    comments.remove(id);
    for (final l in lists.values) {
      l.ids.remove(id);
    }
    notifyListeners();
  }

  /* ---------- posting ---------- */

  /// what went wrong in words, or '' when it is posted
  Future<String> post(Pet pet, String body, List<ChatFile> files, {String? id, String aud = 'all', String back = ''}) async {
    if (files.any((f) => f.bytes.length > chatMaxBytes)) return 'Бичлэг 50 МБ-аас том байна. Богино бичлэг сонгоно уу.';
    final sent = <Map<String, dynamic>>[];
    Future<void> undo() async {
      if (sent.isNotEmpty) await sb.storage.from(feedBucket).remove([for (final m in sent) m['path'] as String]).then((_) {}, onError: (_) {});
    }

    try {
      for (final f in files) {
        final path = '${st.user!.id}/${uuid()}.${f.ext}';
        await sb.storage.from(feedBucket).uploadBinary(path, f.bytes, fileOptions: FileOptions(contentType: f.mime, cacheControl: '31536000')).timeout(const Duration(minutes: 5));
        sent.add({'path': path, ...f.info});
      }
      final r = await sb.rpc('feed_post', params: {'p_id': id ?? uuid(), 'p_pet': pet.id, 'p_body': body, 'p_media': sent, if (aud != 'all') 'p_aud': aud, if (back.isNotEmpty && files.isEmpty) 'p_back': back});
      if (r == 'sent') {
        await load('all');
        for (final k in lists.keys.where((k) => k == 'follow' || k == 'pet:${pet.id}').toList()) {
          unawaited(load(k));
        }
        if (pets.containsKey(pet.id)) unawaited(loadPet(pet.id));
        return '';
      }
      await undo();
      return switch (r) {
        'banned' => 'Таны бичих эрхийг админ хаасан байна.',
        'busy' => 'Өнөөдөр хангалттай олон пост хийлээ. Маргааш дахин оролдоно уу.',
        'nofile' => 'Зураг, бичлэг бүрэн очсонгүй. Дахин оролдоно уу.',
        'empty' => 'Зураг, бичлэг эсвэл хэдэн үг нэмнэ үү.',
        _ => 'Нийтэлж чадсангүй. Дахин оролдоно уу.',
      };
    } catch (e) {
      debugPrint('feed post $e');
      if (_old(e)) {
        await undo();
        return oldServer;
      }
      if (sent.length < files.length) await undo(); // otherwise the post itself may have arrived: its files stay
      return 'Нийтэлж чадсангүй. Интернэтээ шалгаад дахин оролдоно уу.';
    }
  }

  Future<bool> drop(FeedPost p) async {
    try {
      if (await sb.rpc('feed_drop', params: {'p_post': p.id}) != true) return false;
    } catch (_) {
      return false;
    }
    _forget(p.id);
    if (pets[p.card.id] case final x?) x.posts--;
    unawaited(_sweep());
    return true;
  }

  /// files of posts that are gone leave the storage
  Future<void> _sweep() async {
    try {
      final paths = [for (final x in await sb.rpc('my_feed_trash') as List) x.toString()];
      if (paths.isNotEmpty) await sb.storage.from(feedBucket).remove(paths);
    } catch (_) {}
  }

  /* ---------- likes, saved posts ---------- */
  Future<void> like(FeedPost p, [bool? to]) async {
    final on = to ?? !p.liked;
    if (on == p.liked) return;
    p.liked = on;
    p.likes += on ? 1 : -1;
    notifyListeners();
    int? n;
    try {
      n = _i(await sb.rpc('feed_like', params: {'p_post': p.id, 'p_on': on}));
    } catch (_) {}
    if (p.liked != on) return; // tapped again meanwhile
    if (n == -1) {
      _forget(p.id);
      return st.toast('Энэ пост устсан байна.');
    }
    if (n == null) {
      p.liked = !on;
      p.likes += on ? -1 : 1;
      st.toast('Интернэт холболтоо шалгана уу.');
    } else {
      p.likes = n;
    }
    notifyListeners();
  }

  Future<void> save(FeedPost p) async {
    final on = !p.saved;
    p.saved = on;
    notifyListeners();
    var ok = false;
    try {
      ok = await sb.rpc('feed_save', params: {'p_post': p.id, 'p_on': on}) == true;
    } catch (_) {}
    if (p.saved != on) return;
    if (!ok) {
      p.saved = !on;
      st.toast('Хадгалж чадсангүй. Дахин оролдоно уу.');
    } else {
      final l = lists['saved'];
      if (l != null && l.loaded) on ? unawaited(load('saved')) : null; // one taken out stays on the page until it is opened again
      if (on) st.toast('Хадгаллаа. Дээд талын тэмдгээс хэзээ ч үзэж болно.');
    }
    notifyListeners();
  }

  /* ---------- comments ---------- */
  Future<bool> loadComments(String post, {bool older = false}) async {
    final have = comments[post] ?? const <FeedComment>[];
    try {
      final rows = [for (final r in _maps(await sb.rpc('feed_comments_of', params: {'p_post': post, if (older && have.isNotEmpty) 'p_before': have.first.at}))) FeedComment(r)];
      comments[post] = older ? [...rows, ...have] : rows;
      notifyListeners();
      return rows.where((c) => c.root.isEmpty).length == 30; // there may be more before these
    } catch (_) {
      return false;
    }
  }

  /// It stands on the page at once. [to]: the comment it answers. What went wrong in words, or ''
  Future<String> comment(FeedPost p, Pet pet, String text, {FeedComment? to}) async {
    final root = to == null ? '' : to.root.isEmpty ? to.id : to.root;
    final c = FeedComment.now(uuid(), pet, text, root: root, handle: pets[pet.id]?.handle ?? '', to: to == null || to.root.isEmpty ? '' : to.handle.isEmpty ? to.card.n : '@${to.handle}');
    final l = comments.putIfAbsent(p.id, () => []), at = root.isEmpty ? -1 : l.lastIndexWhere((x) => x.id == root || x.root == root);
    at < 0 ? l.add(c) : l.insert(at + 1, c);
    p.comments++;
    notifyListeners();
    dynamic r;
    try {
      r = await sb.rpc('feed_comment', params: {'p_id': c.id, 'p_post': p.id, 'p_pet': pet.id, 'p_body': text, if (to != null) 'p_reply': to.id});
    } catch (e) {
      if (_old(e)) r = 'old';
    }
    if (r == 'sent') {
      await loadComments(p.id);
      return '';
    }
    comments[p.id]?.removeWhere((x) => x.id == c.id);
    if (p.comments > 0) p.comments--;
    notifyListeners();
    return switch (r) {
      'old' => oldServer,
      'gone' => 'Таны хариулж буй сэтгэгдэл устсан байна.',
      'banned' => 'Таны бичих эрхийг админ хаасан байна.',
      'slow' => 'Хэт олон сэтгэгдэл бичлээ. Түр хүлээгээд дахин бичнэ үү.',
      'closed' => 'Энэ пост устсан байна.',
      _ => 'Илгээж чадсангүй. Дахин оролдоно уу.',
    };
  }

  Future<bool> dropComment(FeedPost p, FeedComment c) async {
    try {
      if (await sb.rpc('feed_comment_drop', params: {'p_id': c.id}) != true) return false;
    } catch (_) {
      return false;
    }
    final l = comments[p.id] ?? [], n = l.length;
    l.removeWhere((x) => x.id == c.id || x.root == c.id); // its answers go with it
    p.comments = max(0, p.comments - max(1, n - l.length));
    notifyListeners();
    return true;
  }

  /* ---------- a pet's page ---------- */

  /// false = it cannot be opened (gone, blocked), null = no connection
  Future<bool?> loadPet(String id) async {
    final asked = _step;
    try {
      final rows = _maps(await sb.rpc('feed_pet', params: {'p_pet': id}));
      if (rows.isEmpty) {
        pets.remove(id);
        return false;
      }
      final was = pets[id], x = pets[id] = FeedPet(rows.first);
      names = rows.first.containsKey('handle');
      _heard(id, x.followed, asked);
      if (was != null && follows(id) != x.followed) x.followers = was.followers; // counted before my tap
      notifyListeners();
      return true;
    } catch (_) {
      return null;
    }
  }

  bool follows(String pet) => following.contains(pet);

  Future<void> follow(String pet, bool on) async {
    void set(bool v) {
      _followedAt[pet] = ++_step;
      if (v != follows(pet)) {
        v ? following.add(pet) : following.remove(pet);
        if (pets[pet] case final x?) x.followers = max(0, x.followers + (v ? 1 : -1));
      }
      notifyListeners();
    }

    set(on);
    final busy = _wish.containsKey(pet), life = _life;
    _wish[pet] = on;
    if (busy) return; // told when the answer before it has come
    var ok = false;
    while (true) {
      on = _wish[pet]!;
      ok = false;
      try {
        ok = await sb.rpc('feed_follow', params: {'p_pet': pet, 'p_on': on}) == true;
      } catch (_) {}
      if (life != _life) return;
      if (!ok || _wish[pet] == on) break;
    }
    final wish = _wish.remove(pet);
    if (!ok) {
      if (wish != on) return; // it stayed as it was, which is what the last tap asked for
      set(!on);
      st.toast('Болсонгүй. Дахин оролдоно уу.');
    } else {
      _followedAt[pet] = ++_step;
      // posts only for followers come, or go
      if (!on) {
        for (final id in [for (final p in posts.values) if (p.card.id == pet && p.aud == 'follow' && !p.mine) p.id]) {
          _forget(id);
        }
      }
      for (final k in ['follow', 'pet:$pet']) {
        if (lists[k]?.loaded == true) unawaited(load(k));
      }
    }
  }

  Future<bool> setBio(String pet, String bio) async {
    try {
      if (await sb.rpc('feed_bio', params: {'p_pet': pet, 'p_bio': bio}) != true) return false;
    } catch (_) {
      return false;
    }
    pets[pet]?.bio = bio.trim();
    notifyListeners();
    return true;
  }

  /// the pet's @name; what went wrong in words, or ''
  Future<String> setName(String pet, String name) async {
    dynamic r;
    try {
      r = await sb.rpc('feed_name', params: {'p_pet': pet, 'p_name': name});
    } catch (_) {}
    if (r != 'ok') {
      return switch (r) {
        'taken' => 'Энэ нэрийг авсан байна. Тоо эсвэл _ нэмээд үзээрэй.',
        'bad' => 'Латин жижиг үсэг, тоо, цэг, _ ашиглана. 3–30 тэмдэгт.',
        'banned' => 'Таны бичих эрхийг админ хаасан байна.',
        _ => 'Хадгалж чадсангүй. Дахин оролдоно уу.',
      };
    }
    pets[pet]?.handle = name;
    for (final p in posts.values) {
      if (p.card.id == pet) p.handle = name;
    }
    for (final c in comments.values.expand((l) => l)) {
      if (c.card.id == pet) c.handle = name;
    }
    notifyListeners();
    return '';
  }

  /* ---------- block and report ---------- */
  void _without(String pet) {
    // the person may have other pets too: the lists are read again
    for (final id in [for (final p in posts.values) if (p.card.id == pet) p.id]) {
      posts.remove(id);
    }
    pets.remove(pet);
    following.remove(pet);
    notifyListeners();
    for (final k in lists.keys.toList()) {
      unawaited(load(k));
    }
    for (final k in comments.keys.toList()) {
      unawaited(loadComments(k));
    }
  }

  Future<bool> block(String pet) async {
    try {
      if (await sb.rpc('feed_block', params: {'p_pet': pet}) != true) return false;
    } catch (_) {
      return false;
    }
    _without(pet);
    unawaited(st.loadFriends().then((_) => st.loadChats(), onError: (_) {})); // a friendship ends with it
    return true;
  }

  /// '' when it was sent
  Future<String> report(FeedPost p, FeedComment? c, String reason, String note, bool andBlock) async {
    dynamic r;
    try {
      r = await sb.rpc('feed_report', params: {'p_post': p.id, 'p_comment': c?.id, 'p_reason': reason, 'p_note': note, 'p_block': andBlock});
    } catch (_) {}
    if (r == 'sent') {
      if (andBlock) {
        _without((c?.card ?? p.card).id);
        unawaited(st.loadFriends().then((_) => st.loadChats(), onError: (_) {}));
      }
      return '';
    }
    return r == 'busy' ? 'Өнөөдөр хангалттай олон гомдол илгээлээ.' : r == 'closed' ? 'Энэ пост эсвэл сэтгэгдэл устсан байна.' : 'Илгээж чадсангүй. Дахин оролдоно уу.';
  }

  /* ---------- live ---------- */

  /// somebody wrote under my post, or follows my pet
  void signal(Map d) {
    final pet = _s(d['pet']), text = _s(d['text']);
    if (d['what'] == 'comment' || d['what'] == 'reply') {
      final id = _s(d['post']);
      st.notes.removeWhere((n) => n.id == 'post-$id');
      st.addNote('chat', '$pet ${d['what'] == 'reply' ? 'хариу' : 'сэтгэгдэл'} бичлээ', text, action: 'post:$id', id: 'post-$id');
      if (comments.containsKey(id)) unawaited(loadComments(id));
      unawaited(one(id));
    } else if (d['what'] == 'follow') {
      final id = _s(d['id']);
      st.addNote('friend', 'Шинэ дагагч', '${pet.isEmpty ? 'Нэг хүн' : pet} таны $text-г дагаж эхэллээ.', action: 'feedpet:$id');
      if (pets.containsKey(id)) unawaited(loadPet(id));
    }
  }
}

final feed = Feed();
