import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'art.dart' show artKinds;
import 'config.dart';
import 'feed.dart';
import 'models.dart';
import 'platform/platform.dart';
import 'status_look.dart';
import 'util.dart';

part 'store_chat.dart';
part 'store_complaint.dart';

SupabaseClient get sb => Supabase.instance.client;

/// The whole app state. The phone keeps a full copy (instant start, works offline); the server is the shared truth.
/// Every change is saved locally first, flagged dirty, then pushed; anything that failed is pushed again on the next
/// start, when the phone comes back online, or when the app returns to the foreground.
class Store extends ChangeNotifier {
  static const _key = 'zoomies.account.v1';
  late SharedPreferences prefs;

  // screens: splash, welcome, signup, login, pets, app, done
  String screen = 'splash';
  bool screenBack = false;
  String tab = 'home';
  final List<String> backStack = [];

  // account
  AppUser? user;
  bool signedIn = false;
  Set<String> pets = {};
  final Map<String, int> cart = {};
  List<String> tagPets = [];
  int points = 4;
  List<Note> notes = [];
  int orders = 0;
  List<Pet> profiles = [];
  String? cur;
  List<String> delQ = [];
  List<Map<String, String>> delItems = [];
  List<Map<String, dynamic>> frReqs = [];
  Map<String, Map<String, dynamic>> frCards = {};
  bool frLoaded = false;
  List<Map<String, dynamic>> myOrders = [];
  String filter = 'all';
  bool editPets = false;
  Set<String>? petsBefore;

  // checkout form (kept between cart redraws and orders)
  String coAddr = '', coPhone = '', coPay = 'cod';
  double? coLat, coLng;
  int coStars = 0;

  // catalog
  List<PetType> petTypes = builtinPets.toList();
  Map<String, PetType> petAll = {for (final p in builtinPets) p.k: p};
  List<Product> products = [];
  bool shopKnown = false; // the server has said what the shop holds, now or on an earlier visit
  List<Map<String, dynamic>> clinics = [], vets = [], adopt = [], shelters = [];

  // stars given to vets, clinics and shelters (supabase/ratings.sql), by kind and id
  bool hasRatings = false;
  Map<String, PlaceScore> scores = {};

  // services (supabase/features.sql)
  bool hasSvc = false, hasTags = false;
  Map<String, Map<String, dynamic>> food = {};
  Map<String, Map<String, String>> reminders = {}; // pet → slot → 08:00
  bool hasRemind = false; // supabase/remind.sql has been run
  Future<void> _remindQ = Future.value();
  String? pendingPet; // a pet opened from a reminder (#pet=)
  List<Map<String, dynamic>> appts = [], found = [], myReqs = [];

  // my organisation (supabase/orgs.sql); [orgAccount] = signed up as one, so the app opens on its page
  bool hasOrgs = false, orgLoaded = false, orgAccount = false;
  Map<String, dynamic>? org, orgPlace;
  List<Map<String, dynamic>> orgVets = [], orgAppts = [], orgPets = [], orgReqs = [];
  List<Map<String, dynamic>>? orgBlocks; // time the clinic took out itself; null = schedule.sql has not been run

  // complaints about vets and clinics (store_complaint.dart): mine, and those about the clinic I run
  bool hasComplaints = false;
  List<Map<String, dynamic>> complaints = [], clinicComplaints = [];
  Set<String>? _cmpSeen; // null until the saved list is read
  RealtimeChannel? _cmpChan;
  Timer? _cmpT;

  // chats (store_chat.dart), by chat id: a friendship's or a group's; the newest message comes first.
  // [hasChat]: chat.sql is in place (text between friends); [hasPlus]: chat_plus.sql too (files, groups, calls, statuses)
  bool hasChat = false, hasPlus = false;
  Map<String, int> chatUnread = {};
  Map<String, List<ChatMsg>> chatMsgs = {};
  final Set<String> chatDone = {}; // read back to the first message
  String? chatOpen;
  bool chatList = false; // the list of chats is on the screen
  Map<String, Map<String, dynamic>> convos = {};
  List<ChatGroup> groups = [];
  List<ChatStatus> statuses = [];
  final Map<String, ({String pet, int until})> typing = {};
  final Map<String, ({String url, int until})> _urls = {};
  Timer? _pingT;
  int _typedAt = 0;

  // links: a friend code (#p=) waiting until the person is signed in, a chat opened from a notification (#chat=)
  String? pendingCode;
  String? pendingChat;
  String? pendingPost; // a post opened from a notification (#post=)
  String? pendingTag;

  // done screen
  String doneText = '', doneAward = '';

  void Function(String msg)? onToast;
  void Function()? onBellRing;
  void toast(String m) => onToast?.call(m);

  final Map<String, double> _featRank = {};
  RealtimeChannel? _catChan, _frChan, _ordChan, _svcChan, _orgChan, _chatChan, _inbox;
  Timer? _catT, _frT, _orgT;
  Future<dynamic> _queue = Future.value(), _chatQueue = Future.value();
  int lastLoad = 0, lastCat = 0;

  bool get cloudOn => user != null && user!.id.isNotEmpty && signedIn;
  Pet? get curPet => profiles.isEmpty ? null : profiles.firstWhere((p) => p.id == cur, orElse: () => profiles.first);
  PetType petBy(String k) => petAll[k] ?? PetType(k, 'Тэжээвэр');
  Product? prodBy(String id) => products.where((p) => p.id == id).firstOrNull;
  void changed() => notifyListeners();

  /* ---------- local copy ---------- */
  Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
    for (final k in prefs.getKeys().where((k) => k.startsWith('zoomies.care.')).toList()) {
      prefs.remove(k); // left on the phone by a game that is gone
    }
    try {
      final c = jsonDecode(prefs.getString('zoomies.pettypes.v1') ?? 'null');
      if (c is List) _applyPetTypes(c);
    } catch (_) {}
    try {
      final c = jsonDecode(prefs.getString('zoomies.catalog.v1') ?? 'null');
      if (c is Map && c['products'] is List) {
        products = _toProducts(c['products'] as List);
        shopKnown = true;
      }
    } catch (_) {}
    try {
      final c = jsonDecode(prefs.getString('zoomies.clinics.v1') ?? 'null');
      if (c is Map) {
        clinics = _maps(c['CLINICS']);
        vets = _maps(c['VETS']);
      }
    } catch (_) {}
    try {
      final c = jsonDecode(prefs.getString('zoomies.adopt.v1') ?? 'null');
      if (c is Map) {
        adopt = _maps(c['a']);
        shelters = _maps(c['s']);
      }
    } catch (_) {}
  }

  static List<Map<String, dynamic>> _maps(Object? l) => l is List ? l.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];

  Map<String, dynamic>? loadSaved() {
    try {
      final j = jsonDecode(prefs.getString(_key) ?? 'null');
      return j is Map<String, dynamic> ? j : null;
    } catch (_) {
      return null;
    }
  }

  bool save() {
    if (user == null) return true;
    try {
      prefs.setString(
          _key,
          jsonEncode({
            'user': user!.toJson(), 'pets': pets.toList(), 'cart': cart.entries.map((e) => [e.key, e.value]).toList(), 'tagPets': tagPets, 'points': points,
            'signedIn': signedIn, 'notes': notes.map((n) => n.toJson()).toList(), 'orders': orders, 'profiles': profiles.map((p) => p.toJson()).toList(), 'cur': cur,
            'delQ': delQ, 'delItems': delItems, 'fr': {'reqs': frReqs, 'cards': frCards}, 'myOrders': myOrders,
          }));
      return true;
    } catch (_) {
      return false;
    }
  }

  void restore(Map s) {
    user = AppUser.fromJson(s['user'] as Map);
    pets = ((s['pets'] as List?) ?? []).map((e) => e.toString()).toSet();
    cart.clear();
    for (final e in (s['cart'] as List?) ?? []) {
      if (e is List && e.length == 2 && e[1] is num && (e[1] as num) > 0) cart[e[0].toString()] = (e[1] as num).toInt();
    }
    tagPets = ((s['tagPets'] as List?) ?? []).map((e) => e.toString()).toList();
    points = (s['points'] as num?)?.toInt() ?? 4;
    notes = ((s['notes'] as List?) ?? []).whereType<Map>().map(Note.fromJson).toList();
    orders = (s['orders'] as num?)?.toInt() ?? 0;
    profiles = ((s['profiles'] as List?) ?? []).whereType<Map>().map(Pet.fromJson).where((p) => p.k.isNotEmpty).toList();
    cur = s['cur'] as String?;
    delQ = ((s['delQ'] as List?) ?? []).map((e) => e.toString()).toList();
    delItems = ((s['delItems'] as List?) ?? []).whereType<Map>().map((e) => {'t': e['t'].toString(), 'id': e['id'].toString()}).toList();
    final fr = s['fr'];
    if (fr is Map && fr['reqs'] is List) {
      frReqs = _maps(fr['reqs']);
      frCards = {for (final e in ((fr['cards'] as Map?) ?? {}).entries) e.key.toString(): Map<String, dynamic>.from(e.value as Map)};
    } else {
      frReqs = [];
      frCards = {};
    }
    myOrders = _maps(s['myOrders']);
    for (final p in profiles) {
      pets.add(p.k);
    }
    syncProfiles();
  }

  void resetLocal() {
    pets.clear();
    cart.clear();
    points = 4;
    notes = [];
    orders = 0;
    profiles = [];
    cur = null;
    delQ = [];
    delItems = [];
    frReqs = [];
    frCards = {};
    frLoaded = false;
    myOrders = [];
  }

  /* ---------- pet profiles ---------- */
  Pet newProfile(String k) => Pet(id: uuid(), k: k, name: petBy(k).n);

  /// every chosen animal type gets a profile; profiles of types no longer chosen are returned so the server copy can go too
  List<Pet> syncProfiles() {
    for (final k in pets) {
      if (!profiles.any((p) => p.k == k)) profiles.add(newProfile(k));
    }
    final gone = profiles.where((p) => !pets.contains(p.k)).toList();
    profiles = profiles.where((p) => pets.contains(p.k)).toList();
    if (!profiles.any((p) => p.id == cur)) cur = profiles.isEmpty ? null : profiles.first.id;
    return gone;
  }

  /* ---------- the server ---------- */
  Future<T?> _enqueue<T>(Future<T> Function() job) {
    final c = Completer<T?>();
    _queue = _queue.then((_) async {
      try {
        c.complete(await job());
      } catch (e) {
        debugPrint('cloud $e');
        c.complete(null);
      }
    });
    return c.future;
  }

  Future<bool> pushPet(Pet p) async {
    p.dirty = true;
    save();
    if (!cloudOn) return false;
    final r = await _enqueue(() async {
      if (!profiles.contains(p)) return false; // deleted meanwhile
      if (p.photo.startsWith('data:')) {
        // a new photo: upload it under a fresh random name
        final path = '${user!.id}/${uuid()}.jpg';
        await sb.storage.from('pet-photos').uploadBinary(path, base64Decode(p.photo.split(',').last), fileOptions: const FileOptions(contentType: 'image/jpeg'));
        final old = p.photoPath;
        p.photoPath = path;
        p.photo = photoUrl(path);
        if (old.isNotEmpty) unawaited(sb.storage.from('pet-photos').remove([old]).then((_) {}, onError: (_) {}));
      }
      final data = await sb.from('pets').upsert(p.toRow(tags: hasTags)).select(hasTags ? 'share_code, tag_code' : 'share_code').single();
      p.code = (data['share_code'] ?? '').toString();
      if (data['tag_code'] != null) p.tag = data['tag_code'].toString();
      p.cloud = true;
      p.dirty = false;
      save();
      if ([...p.logs.map((x) => x.dirty || !x.synced), ...p.memos.map((x) => x.dirty || !x.synced)].any((x) => x)) {
        for (final x in p.logs) {
          if (!x.synced) x.dirty = true;
        }
        for (final x in p.memos) {
          if (!x.synced) x.dirty = true;
        }
        pushItems();
      }
      changed();
      return true;
    });
    return r == true;
  }

  void removePetCloud(Pet p) {
    if (!p.cloud) return;
    if (!cloudOn) {
      delQ.add(p.id);
      save();
      return;
    }
    _enqueue(() async {
      try {
        await sb.from('pets').delete().eq('id', p.id);
      } catch (e) {
        delQ.add(p.id);
        save();
        rethrow;
      }
      if (p.photoPath.isNotEmpty) await sb.storage.from('pet-photos').remove([p.photoPath]);
    });
  }

  Future<void> pushAvatar() async {
    if (!cloudOn) return;
    await _enqueue(() async {
      final u = user!, old = u.avatarPath;
      String? path;
      if (u.photo.startsWith('data:')) {
        path = '${u.id}/${uuid()}.jpg';
        await sb.storage.from('avatars').uploadBinary(path, base64Decode(u.photo.split(',').last), fileOptions: const FileOptions(contentType: 'image/jpeg'));
      } else if (u.photo.isNotEmpty) {
        path = u.avatarPath.isEmpty ? null : u.avatarPath;
      }
      await sb.from('profiles').update({'avatar_path': path}).eq('id', u.id);
      u.avatarPath = path ?? '';
      u.avatarDirty = false;
      save();
      if (old.isNotEmpty && old != path) await sb.storage.from('avatars').remove([old]);
    });
  }

  /// pull the server copy and merge it with the phone's copy
  Future<bool> cloudLoad() async {
    if (!cloudOn) return false;
    unawaited(_checkPush());
    lastLoad = DateTime.now().millisecondsSinceEpoch;
    final uid = user!.id;
    for (final id in delQ.toList()) {
      await sb.from('pets').delete().eq('id', id);
      delQ.remove(id);
    }
    const base = 'id, kind, name, sex, birth, breed, weight, photo_path, share_code';
    final prof = await sb.from('profiles').select('name, phone, avatar_path').eq('id', uid).maybeSingle();
    List<Map<String, dynamic>> rows;
    try {
      rows = await sb.from('pets').select('$base, tag_code, lost, lost_note, tag_phone').order('created_at');
      hasTags = true;
    } catch (_) {
      // QR-tag columns come with supabase/features.sql; before that file is run, load the pets without them
      hasTags = false;
      rows = await sb.from('pets').select(base).order('created_at');
    }
    if (prof != null) {
      _profSeen = uid;
      final u = user!;
      u.name = (prof['name'] ?? u.name).toString();
      if ((prof['phone'] ?? '').toString().isNotEmpty) u.phone = prof['phone'].toString();
      final ap = (prof['avatar_path'] ?? '').toString();
      if (u.avatarDirty) {
        unawaited(pushAvatar()); // changed here while offline
      } else if (ap.isNotEmpty && ap != u.avatarPath) {
        // changed on another phone
        try {
          final bytes = await sb.storage.from('avatars').download(ap);
          u.photo = 'data:image/jpeg;base64,${base64Encode(bytes)}';
          u.avatarPath = ap;
        } catch (_) {}
      } else if (ap.isEmpty && u.avatarPath.isNotEmpty) {
        u.photo = '';
        u.avatarPath = '';
      }
    }
    final byId = {for (final r in rows) r['id'].toString(): r};
    final next = <Pet>[], toPush = <Pet>[];
    for (final p in profiles) {
      final r = byId.remove(p.id);
      if (r != null && !p.dirty) {
        p.applyRow(r); // server copy wins
        next.add(p);
      } else if (r != null || !p.cloud) {
        // a local change not sent yet, or never uploaded
        if (!isUUID(p.id)) {
          final old = p.id;
          p.id = uuid();
          if (cur == old) cur = p.id;
        }
        next.add(p);
        toPush.add(p);
      }
      // else: uploaded before but no longer on the server = deleted on another phone
    }
    for (final r in byId.values) {
      next.add(Pet.fromRow(r)); // added on another phone
    }
    profiles = next;
    pets = next.map((p) => p.k).toSet();
    if (!next.any((p) => p.id == cur)) cur = next.isEmpty ? null : next.first.id;
    save();
    changed();
    for (final p in toPush) {
      unawaited(pushPet(p));
    }
    unawaited(svcAfterLoad().catchError((e) => debugPrint('services $e')));
    await loadItems();
    await loadFriends().catchError((e) {
      debugPrint('friends $e');
      return false;
    });
    await Future.wait([loadChats(), loadMyOrders().catchError((_) {})]);
    startRealtime();
    startOrdersLive();
    changed();
    return true;
  }

  void dropItem(String t, {required String id, required bool synced}) {
    if (synced) delItems.add({'t': t, 'id': id});
  }

  Future<void> pushItems() async {
    if (!cloudOn) return;
    await _enqueue(() async {
      final dels = delItems.toList();
      delItems.clear();
      for (final t in ['health_logs', 'memos']) {
        final ids = dels.where((d) => d['t'] == t).map((d) => d['id']!).toList();
        if (ids.isNotEmpty) {
          try {
            await sb.from(t).delete().inFilter('id', ids);
          } catch (e) {
            delItems.addAll(dels.where((d) => d['t'] == t));
            save();
            rethrow;
          }
        }
      }
      for (final p in profiles) {
        if (!p.cloud) continue; // its pet goes up first; pushPet calls back here when done
        final logs = p.logs.where((x) => x.dirty).toList();
        if (logs.isNotEmpty) {
          for (final x in logs) {
            if (!isUUID(x.id)) x.id = uuid();
          }
          await sb.from('health_logs').upsert(logs.map((x) => x.toRow(p.id)).toList());
          for (final x in logs) {
            x.dirty = false;
            x.synced = true;
          }
        }
        final memos = p.memos.where((x) => x.dirty).toList();
        if (memos.isNotEmpty) {
          for (final x in memos) {
            if (!isUUID(x.id)) x.id = uuid();
          }
          await sb.from('memos').upsert(memos.map((x) => x.toRow(p.id)).toList());
          for (final x in memos) {
            x.dirty = false;
            x.synced = true;
          }
        }
      }
      save();
    });
  }

  // read every row (Supabase returns at most 1000 per request)
  Future<List<Map<String, dynamic>>> _fetchAll(String t) async {
    final out = <Map<String, dynamic>>[];
    for (var from = 0;; from += 1000) {
      final data = await sb.from(t).select('*').order('id').range(from, from + 999);
      out.addAll(data);
      if (data.length < 1000) return out;
    }
  }

  List<T> _merge<T>(List<T> local, List<Map<String, dynamic>> rows, T Function(Map) from, String Function(T) idOf, bool Function(T) dirtyOf, bool Function(T) syncedOf, void Function(T) touch) {
    final byId = {for (final r in rows) r['id'].toString(): r};
    final out = <T>[];
    for (final x in local) {
      final r = byId.remove(idOf(x));
      if (r != null && !dirtyOf(x)) {
        out.add(from(r)); // server copy wins
      } else if (r != null || !syncedOf(x)) {
        touch(x);
        out.add(x); // a local change, or from before the server
      }
      // else: synced before, gone from the server = deleted on another phone
    }
    out.addAll(byId.values.map(from)); // added on another phone
    return out;
  }

  Future<void> loadItems() async {
    if (!cloudOn) return;
    await pushItems(); // queued deletes and edits first, so they don't come back from the server
    final res = await Future.wait([_fetchAll('health_logs'), _fetchAll('memos')]);
    final gone = delItems.map((d) => d['id']).toSet();
    for (final p in profiles) {
      if (!p.cloud) {
        for (final x in p.logs) {
          x.dirty = true;
        }
        for (final x in p.memos) {
          x.dirty = true;
        }
        continue;
      }
      p.logs = _merge<HealthLog>(p.logs, res[0].where((r) => r['pet_id'] == p.id && !gone.contains(r['id'])).toList(), HealthLog.fromRow, (x) => x.id, (x) => x.dirty, (x) => x.synced, (x) {
        if (!isUUID(x.id)) x.id = uuid();
        x.dirty = true;
      });
      p.memos = _merge<Memo>(p.memos, res[1].where((r) => r['pet_id'] == p.id && !gone.contains(r['id'])).toList(), Memo.fromRow, (x) => x.id, (x) => x.dirty, (x) => x.synced, (x) {
        if (!isUUID(x.id)) x.id = uuid();
        x.dirty = true;
      });
    }
    save();
    unawaited(pushItems());
  }

  /// back from the background: catch up on what changed while the phone slept
  void onResume() {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - lastCat > 60000) {
      lastCat = now;
      refreshCatalog();
    }
    if (cloudOn && now - lastLoad > 60000) {
      cloudLoad().catchError((_) => false);
    } else {
      loadChats(); // messages that came while the phone slept
    }
    chatHere(true);
    if (chatOpen != null) {
      markChatRead(chatOpen!); // what is on the screen is being looked at again
      loadChat(chatOpen!);
    }
  }

  /* ---------- sign up / in / out ---------- */
  /* ---------- signing in with Google ---------- */
  /// switched on in Supabase, and possible here
  bool hasGoogle = false;

  Future<void> probeGoogle() async {
    if (!canGoogle) return;
    hasGoogle = prefs.getBool('zoomies.google') ?? false; // what it was the last time, until the server answers
    try {
      final r = await http.get(Uri.parse('$sbUrl/auth/v1/settings'), headers: {'apikey': sbKey}).timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return;
      final on = ((jsonDecode(r.body) as Map)['external'] as Map?)?['google'] == true;
      if (on != hasGoogle) {
        hasGoogle = on;
        unawaited(prefs.setBool('zoomies.google', on));
        changed();
      }
    } catch (_) {}
  }

  /// leaves for Google's page; what was opened with a link waits here until the return
  Future<bool> startGoogle() async {
    await prefs.setString('zoomies.gtry', jsonEncode({'at': DateTime.now().millisecondsSinceEpoch, 'code': pendingCode, 'tag': pendingTag, 'chat': pendingChat}));
    try {
      if (await sb.auth.signInWithOAuth(OAuthProvider.google, redirectTo: appAddress(), queryParams: {'prompt': 'select_account'})) return true;
    } catch (e) {
      debugPrint('google $e');
    }
    unawaited(prefs.remove('zoomies.gtry'));
    return false;
  }

  /// true when this start is the return from Google's page (within an hour)
  bool takeGoogleTry() {
    final s = prefs.getString('zoomies.gtry');
    if (s == null) return false;
    unawaited(prefs.remove('zoomies.gtry'));
    try {
      final m = jsonDecode(s) as Map;
      if (DateTime.now().millisecondsSinceEpoch - (m['at'] as num) > 3600000) return false;
      pendingCode ??= m['code'] as String?;
      pendingTag ??= m['tag'] as String?;
      pendingChat ??= m['chat'] as String?;
      return true;
    } catch (_) {
      return false;
    }
  }

  bool googleBusy = false; // back from Google's page, and being signed in

  Future<void> finishGoogle(String code) async {
    googleBusy = true;
    changed();
    try {
      await sb.auth.exchangeCodeForSession(code).timeout(const Duration(seconds: 20));
    } catch (e) {
      debugPrint('google $e');
    }
    googleBusy = false;
    changed();
  }

  /// this account signs in with Google, so it has no password to ask for
  bool get viaGoogle => (sb.auth.currentUser?.appMetadata['providers'] as List? ?? const []).contains('google');

  /// Google gives no phone number: the server has been asked, and there is none
  bool get noPhone => viaGoogle && cloudOn && _profSeen == user!.id && user!.phone.isEmpty;
  String _profSeen = '';

  /// Google was added a moment ago to an account made earlier with a password (supabase/google.sql then drops that password)
  bool get justLinked {
    final l = sb.auth.currentUser?.identities ?? const <UserIdentity>[];
    final g = l.where((i) => i.provider == 'google').firstOrNull;
    return g != null && l.any((i) => i.provider == 'email') && DateTime.now().millisecondsSinceEpoch - parseTime(g.createdAt ?? '') < 300000;
  }

  /// the last step for a new person from Google: name, phone, and whether this is an organisation
  Future<bool> saveFinish(String name, String phone, bool org) async {
    try {
      await sb.from('profiles').update({'name': name, 'phone': phone}).eq('id', user!.id).timeout(const Duration(seconds: 15));
      if (org) await sb.auth.updateUser(UserAttributes(data: {'account': 'org'}));
    } catch (e) {
      debugPrint('finish $e');
      return false;
    }
    user!
      ..name = name
      ..phone = phone;
    if (org) orgAccount = true;
    save();
    return true;
  }

  /* ---------- a forgotten password ---------- */
  /// the code was sent a moment ago: reading the e-mail may close the app, so it waits here for an hour
  ({String email, int at})? get resetSent {
    try {
      final m = jsonDecode(prefs.getString('zoomies.reset') ?? '') as Map;
      final at = (m['at'] as num).toInt();
      if (DateTime.now().millisecondsSinceEpoch - at < 3600000) return (email: m['e'] as String, at: at);
    } catch (_) {}
    return null;
  }

  Future<void> sendReset(String email) async {
    await sb.auth.resetPasswordForEmail(email).timeout(const Duration(seconds: 20));
    await prefs.setString('zoomies.reset', jsonEncode({'e': email, 'at': DateTime.now().millisecondsSinceEpoch}));
  }

  void clearReset() => unawaited(prefs.remove('zoomies.reset'));

  /// the new password is in place: whoever else was signed in to this account is out, and gets no more notifications
  Future<void> dropOthers() async {
    try {
      await sb.auth.signOut(scope: SignOutScope.others).timeout(const Duration(seconds: 10));
      // this phone puts its own address back by itself once the app opens
      await sb.from('push_subscriptions').delete().eq('user_id', sb.auth.currentUser!.id).timeout(const Duration(seconds: 6));
    } catch (e) {
      debugPrint('others $e');
    }
  }

  void signedInAs(User u, Map? local) {

    final lu = local?['user'];
    final mine = lu is Map && (lu['id'] == u.id || (lu['email'] ?? '').toString().toLowerCase() == (u.email ?? '').toLowerCase());
    if (mine) {
      restore(local!);
    } else {
      resetLocal();
    }
    final meta = u.userMetadata ?? {};
    orgAccount = meta['account'] == 'org';
    final prev = mine ? user : null;
    user = AppUser(
        id: u.id, email: u.email ?? '', name: (prev != null && prev.name.isNotEmpty) ? prev.name : (meta['name'] ?? 'Zoomies').toString(),
        phone: (prev != null && prev.phone.isNotEmpty) ? prev.phone : (meta['phone'] ?? '').toString(),
        photo: prev?.photo ?? '', avatarPath: prev?.avatarPath ?? '', avatarDirty: prev?.avatarDirty ?? false, address: prev?.address ?? '', addrLat: prev?.addrLat, addrLng: prev?.addrLng);
    signedIn = true;
    save();
  }

  void stopLive() {
    _pushSeen = false;
    for (final c in [_frChan, _ordChan, _svcChan, _chatChan, _inbox]) {
      if (c != null) sb.removeChannel(c);
    }
    _frChan = _ordChan = _svcChan = _chatChan = _inbox = null;
    _pingT?.cancel();
    _pingT = null;
    feed.clear();
    hasChat = hasPlus = false;
    convos = {};
    groups = [];
    statuses = [];
    typing.clear();
    _urls.clear();
    chatUnread = {};
    chatMsgs = {};
    chatDone.clear();
    chatOpen = null;
    appts = [];
    found = [];
    myReqs = [];
    _clearComplaints();
    scores = {for (final e in scores.entries) e.key: PlaceScore(score: e.value.score, votes: e.value.votes)}; // the averages stay, my own part goes
    _clearOrg();
  }

  void clearSession() {
    user = null;
    orgAccount = false;
    signedIn = false;
    notes = [];
    orders = 0;
    pets.clear();
    cart.clear();
    filter = 'all';
    points = 4;
    profiles = [];
    cur = null;
    delQ = [];
    delItems = [];
    frReqs = [];
    frCards = {};
    frLoaded = false;
    myOrders = [];
    coAddr = coPhone = '';
    coPay = 'cod';
    coLat = coLng = null;
    coStars = 0;
    reminders = {};
    hasRemind = false;
    backStack.clear();
  }

  /// keep the account on this device so the user can log back in; only end the session
  /* ---------- notifications while the app is closed ---------- */
  /// 'on', 'off', 'denied', 'install' or '' (see platform_web.dart and platform_io.dart)
  String get push => cloudOn ? pushState(user!.id) : '';
  bool _pushSeen = false, _pushBusy = false;
  static const _pushShut = 'zoomies.pushOff'; // turned off here by hand: it stays off

  /// Android: once the phone allows notifications they are on, without a tap in the app
  Future<void> autoPush() async {
    if (_pushBusy || !pushAllowed() || push != 'off' || prefs.getBool(_pushShut) == true) return;
    _pushBusy = true;
    await setPush(true);
    _pushBusy = false;
  }

  /// turns them on or off on this phone; returns what to tell the person
  Future<String> setPush(bool on) async {
    unawaited(prefs.setBool(_pushShut, !on));
    if (!on) {
      await _dropPush();
      changed();
      return 'Утасны мэдэгдэл унтраалаа.';
    }
    try {
      final me = user!.id, s = await pushOn(pushKey);
      if (s == null) {
        changed();
        return 'Мэдэгдлийг зөвшөөрөөгүй байна.';
      }
      await _savePush(s);
      if (user?.id == me) pushMark(me);
      changed();
      return 'Утасны мэдэгдэл асаалаа.';
    } catch (e) {
      debugPrint('push $e');
      return 'Мэдэгдэл асааж чадсангүй. Дахин оролдоно уу.';
    }
  }

  Future<void> _savePush(({String endpoint, String p256dh, String auth}) s) => sb.rpc('save_push', params: {'p_endpoint': s.endpoint, 'p_p256dh': s.p256dh, 'p_auth': s.auth}).timeout(const Duration(seconds: 15));

  /// nothing more for this person on this phone. Once the browser has let go of the address it is dead, even if the server is not told
  Future<void> _dropPush() async {
    if (pushOwner().isEmpty) return;
    pushMark('');
    try {
      final e = await pushOff();
      if (e.isNotEmpty) await sb.from('push_subscriptions').delete().eq('endpoint', e).timeout(const Duration(seconds: 4));
    } catch (_) {}
  }

  /// once after the app opens: browsers change the address now and then; and it must belong to whoever is signed in
  Future<void> _checkPush() async {
    if (_pushSeen || !cloudOn) return;
    _pushSeen = true;
    if (pushOwner().isNotEmpty && pushOwner() != user!.id) await _dropPush();
    if (push != 'on') return autoPush();
    try {
      final s = await pushOn(pushKey, ask: false);
      if (s != null) await _savePush(s);
    } catch (e) {
      debugPrint('push $e');
    }
  }

  Future<void> logout() async {
    signedIn = false;
    save();
    stopLive();
    await _dropPush(); // the next person on this phone must not get my notifications
    try {
      await sb.auth.signOut();
    } catch (_) {}
    clearSession();
    changed();
  }

  /// the account was deleted on the server: forget everything on this phone too
  Future<void> forgetAccount() async {
    stopLive();
    await _dropPush();
    try {
      await sb.auth.signOut();
    } catch (_) {}
    await prefs.remove(_key);
    resetLocal();
    clearSession();
    changed();
  }

  /* ---------- catalog ---------- */
  void _applyPetTypes(List rows) {
    if (rows.isEmpty) return;
    final all = {for (final p in builtinPets) p.k: p};
    final act = <PetType>[];
    for (final r in rows) {
      if (r is! Map || r['id'] == null || r['name'] == null) continue;
      final id = r['id'].toString(), photo = (r['photo'] ?? '').toString();
      final b = builtinPets.where((p) => p.k == id).firstOrNull;
      final ownPic = b != null && (photo.isEmpty || photo == builtinFile[id]);
      final p = PetType(id, r['name'].toString(), asset: ownPic ? b.asset : (b != null && photo.isEmpty ? b.asset : ''), url: ownPic || !photo.startsWith('http') ? '' : photo);
      all[id] = p;
      if (r['active'] != false) act.add(p);
    }
    petAll = all;
    petTypes = act;
  }

  Future<void> loadPetTypes() async {
    try {
      final data = await sb.from('pet_types').select('id, name, photo, active, sort').order('sort').order('created_at');
      if (data.isNotEmpty) {
        _applyPetTypes(data);
        prefs.setString('zoomies.pettypes.v1', jsonEncode(data));
      }
    } catch (_) {}
  }

  List<Product> _toProducts(List raw) {
    final out = <Product>[];
    for (var i = 0; i < raw.length; i++) {
      final x = raw[i];
      if (x is! Map) continue;
      final name = (x['name'] ?? '').toString().trim();
      final price = (num.tryParse((x['price'] ?? '').toString().replaceAll(RegExp(r'[^\d.]'), '')) ?? 0).round();
      if (name.isEmpty || price <= 0) continue;
      final petsRaw = x['pets'] is List ? x['pets'] as List : [x['pets']];
      final art = x['art'] is List && (x['art'] as List).isNotEmpty && artKinds.contains((x['art'] as List)[0]) ? x['art'] as List : null;
      final fu = (x['featured_until'] ?? '').toString();
      out.add(Product(
        id: (x['id'] ?? 'item${i + 1}').toString(), n: name, d: (x['description'] ?? '').toString().trim(), price: max(0, price),
        pets: petsRaw.map((k) => (k ?? '').toString().trim().toLowerCase()).where((k) => petAll.containsKey(k)).toList(),
        isNew: x['new'] == true || x['new'] == 'true' || x['is_new'] == true, pack: max(0, int.tryParse((x['pack_g'] ?? x['pack'] ?? '0').toString()) ?? 0),
        photo: (x['photo'] ?? '').toString().trim(), art: art, featuredUntil: isDate(fu) ? fu : '',
      ));
    }
    return out;
  }

  Future<void> loadProducts() async {
    // pack_g (food bag size) and featured_until come with later SQL files; before those, load without them
    const base = 'id, name, description, price, pets, is_new, photo, art, active';
    for (final cols in ['$base, pack_g, featured_until', '$base, pack_g', base]) {
      try {
        final data = await sb.from('products').select(cols).order('sort').order('created_at');
        products = _toProducts(data.where((x) => x['active'] == true).toList());
        shopKnown = true;
        prefs.setString('zoomies.catalog.v1', jsonEncode({'products': products.map((p) => p.toJson()).toList(), 'at': DateTime.now().millisecondsSinceEpoch}));
        return;
      } on PostgrestException catch (_) {
        continue;
      } catch (_) {
        return;
      }
    }
  }

  Future<void> loadClinics() async {
    try {
      final r = await Future.wait([
        sb.from('clinics').select('*').eq('active', true).order('sort').order('created_at'),
        sb.from('vets').select('*').eq('active', true).order('sort').order('created_at'),
      ]);
      clinics = r[0];
      // a closed clinic takes its vets with it
      vets = r[1].where((v) => v['clinic_id'] == null || clinics.any((c) => c['id'] == v['clinic_id'])).toList();
      prefs.setString('zoomies.clinics.v1', jsonEncode({'CLINICS': clinics, 'VETS': vets}));
    } catch (_) {}
  }

  Future<void> loadAdopt() async {
    try {
      final r = await Future.wait([
        sb.from('adoptions').select('*').eq('active', true).neq('status', 'adopted').order('sort').order('created_at', ascending: false),
        sb.from('shelters').select('*').eq('active', true).order('sort'),
      ]);
      shelters = r[1];
      adopt = r[0].where((x) => shelters.any((h) => h['id'] == x['shelter_id'])).toList();
      prefs.setString('zoomies.adopt.v1', jsonEncode({'a': adopt, 's': shelters}));
    } catch (_) {}
  }

  Future<void> loadCatalog() async {
    await Future.wait([loadPetTypes().then((_) => loadProducts()), loadClinics(), loadAdopt(), probeOrgs(), loadScores()]);
    lastCat = DateTime.now().millisecondsSinceEpoch;
  }

  Future<void> refreshCatalog() async {
    await loadCatalog();
    cart.removeWhere((id, _) => prodBy(id) == null);
    changed();
    if (org != null) unawaited(_orgSoon()); // the admin may have edited my page
  }

  /// the catalog updates live: anything saved in the admin panel reaches open apps within a second
  void startCatalogLive() {
    if (_catChan != null) return;
    var ch = sb.channel('catalog');
    for (final t in ['products', 'clinics', 'vets', 'pet_types', 'adoptions', 'shelters']) {
      ch = ch.onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: t, callback: (_) {
        _catT?.cancel();
        _catT = Timer(const Duration(milliseconds: 400), refreshCatalog);
      });
    }
    _catChan = ch..subscribe();
  }

  /* ---------- ratings: 1–5 stars for a vet, a clinic or a shelter ---------- */
  PlaceScore scoreOf(String kind, Object? id) => scores['$kind:$id'] ?? const PlaceScore();

  Future<void> loadScores() async {
    final me = user?.id;
    try {
      final r = _maps(await sb.rpc('place_scores'));
      if (user?.id != me) return; // signed in or out meanwhile: "mine" would be another account's
      scores = {
        for (final x in r)
          '${x['kind']}:${x['id']}': PlaceScore(
            score: num.tryParse('${x['score']}')?.toDouble() ?? 0,
            votes: (x['votes'] as num?)?.toInt() ?? 0,
            mine: (x['mine'] as num?)?.toInt() ?? 0,
            own: x['own'] == true,
          ),
      };
      hasRatings = true;
    } on PostgrestException catch (e) {
      if (const ['PGRST202', '42883'].contains(e.code)) hasRatings = false; // ratings.sql has not been run
    } catch (_) {} // offline: keep what is known
  }

  /// gives [stars] (or takes my rating back when null); returns what went wrong, if anything
  Future<String?> ratePlace(String kind, Object? id, int? stars) async {
    if (!cloudOn) return 'Үнэлгээ өгөхийн тулд нэвтэрч орно уу.';
    try {
      await sb.rpc('rate_place', params: {'p_kind': kind, 'p_id': id, 'p_stars': stars});
    } on PostgrestException catch (e) {
      if (e.message.contains('own page')) return 'Өөртөө үнэлгээ өгөх боломжгүй.';
      if (e.message.contains('not found')) return 'Энэ мэдээлэл шинэчлэгдсэн байна. Дахин нээнэ үү.';
      return 'Үнэлгээ хадгалагдсангүй. Дахин оролдоно уу.';
    } catch (_) {
      return 'Интернэт холболтоо шалгаад дахин оролдоно уу.';
    }
    await loadScores();
    changed();
    return null;
  }

  /* ---------- featured placement ---------- */
  bool featOn(Object? r) {
    final fu = r is Product ? r.featuredUntil : r is Map ? (r['featured_until'] ?? '').toString() : '';
    return isDate(fu) && fu.compareTo(todayStr()) >= 0;
  }

  String _idOf(Object? r) => r is Product ? r.id : r is Map ? (r['id'] ?? '').toString() : '';
  double _rank(String id) => _featRank.putIfAbsent(id, () => Random().nextDouble());
  List<T> featFirst<T>(List<T> list, [Object? Function(T)? of]) {
    final o = of ?? (x) => x;
    final on = list.where((x) => featOn(o(x))).toList();
    if (on.isEmpty) return list;
    on.sort((a, b) => _rank(_idOf(o(a))).compareTo(_rank(_idOf(o(b)))));
    return [...on, ...list.where((x) => !featOn(o(x)))];
  }

  /* ---------- friends on the server ---------- */
  Future<bool> loadFriends({bool notify = false}) async {
    if (!cloudOn) return false;
    final data = _maps(await sb.from('friend_requests').select('id, from_pet, to_pet, status, created_at, responded_at').inFilter('status', ['pending', 'accepted']));
    final mine = profiles.map((p) => p.id).toSet();
    final others = data.expand((r) => [r['from_pet'].toString(), r['to_pet'].toString()]).where((id) => !mine.contains(id)).toSet().toList();
    final cards = <String, Map<String, dynamic>>{};
    if (others.isNotEmpty) {
      final c = await sb.rpc('pet_cards', params: {'ids': others});
      for (final x in _maps(c)) {
        cards[x['id'].toString()] = x;
      }
    }
    final before = {for (final r in frReqs) r['id'].toString(): r['status']};
    final first = !frLoaded;
    frReqs = data;
    frCards = cards;
    frLoaded = true;
    // a request answered, cancelled or answered on another phone leaves the bell
    final pendingIds = data.where((r) => r['status'] == 'pending').map((r) => 'fr-${r['id']}').toSet();
    notes.removeWhere((n) => n.id.startsWith('fr-') && !pendingIds.contains(n.id));
    // a friendship that ended takes its chat with it
    final friendIds = {...data.where((r) => r['status'] == 'accepted').map((r) => r['id'].toString()), ...groups.map((g) => g.id)};
    notes.removeWhere((n) => n.id.startsWith('chat-') && !friendIds.contains(n.id.substring(5)));
    chatMsgs.removeWhere((t, _) => !friendIds.contains(t));
    chatUnread.removeWhere((t, _) => !friendIds.contains(t));
    for (final r in data) {
      final inc = mine.contains(r['to_pet']);
      final other = cards[(inc ? r['from_pet'] : r['to_pet']).toString()];
      final my = profiles.where((p) => p.id == (inc ? r['to_pet'] : r['from_pet'])).firstOrNull;
      if (other == null || my == null) continue;
      final id = r['id'].toString();
      if (r['status'] == 'pending' && inc && !before.containsKey(id) && !notes.any((n) => n.id == 'fr-$id')) {
        addNote('friend', 'Найзын хүсэлт', '${other['name']} (${other['owner_name']}) ${my.name}-тэй найз болохыг хүсэж байна.', action: 'freq:$id', id: 'fr-$id', ring: !first);
        if (notify) toast('${other['name']}-ээс ${my.name}-д найзын хүсэлт ирлээ!');
      }
      if (r['status'] == 'accepted' && !inc && before[id] == 'pending') {
        addNote('friend', 'Найзууд боллоо', '${other['name']} таны ${my.name}-ийн хүсэлтийг зөвшөөрлөө.', action: 'fpet:${my.id}:${other['id']}', id: 'fa-$id');
        if (notify) toast('${my.name} ба ${other['name']} найзууд боллоо!');
      }
    }
    save();
    changed();
    return true;
  }

  ({List<(Map<String, dynamic>, PetCard)> friends, List<(Map<String, dynamic>, PetCard)> incoming, List<(Map<String, dynamic>, PetCard)> outgoing}) friendsOf(String petId) {
    final f = <(Map<String, dynamic>, PetCard)>[], i = <(Map<String, dynamic>, PetCard)>[], o = <(Map<String, dynamic>, PetCard)>[];
    for (final r in frReqs) {
      if (r['from_pet'] != petId && r['to_pet'] != petId) continue;
      final card = frCards[(r['from_pet'] == petId ? r['to_pet'] : r['from_pet']).toString()];
      if (card == null) continue;
      final it = (r, PetCard.fromServer(card));
      if (r['status'] == 'accepted') {
        f.add(it);
      } else if (r['to_pet'] == petId) {
        i.add(it);
      } else {
        o.add(it);
      }
    }
    f.sort((a, b) => (b.$1['responded_at'] ?? '').toString().compareTo((a.$1['responded_at'] ?? '').toString()));
    return (friends: f, incoming: i, outgoing: o);
  }

  Map<String, dynamic>? relation(String mine, String other) =>
      frReqs.where((r) => (r['from_pet'] == mine && r['to_pet'] == other) || (r['from_pet'] == other && r['to_pet'] == mine)).firstOrNull;

  void startRealtime() {
    if (!cloudOn || _frChan != null) return;
    _frChan = sb.channel('friend-requests').onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'friend_requests', callback: (_) {
      _frT?.cancel();
      _frT = Timer(const Duration(milliseconds: 250), () => loadFriends(notify: true).catchError((_) => false));
    })
      ..subscribe();
  }

  Future<void> respondReq(String reqId, bool accept) async {
    final r = frReqs.where((x) => x['id'] == reqId).firstOrNull;
    if (r == null) return;
    dynamic res;
    try {
      res = await sb.rpc('respond_friend_request', params: {'req': reqId, 'accept': accept});
    } catch (_) {
      res = false;
    }
    if (res == false) {
      toast('Хариулж чадсангүй. Дахин оролдоно уу.');
      return;
    }
    final other = PetCard.fromServer(frCards[r['from_pet'].toString()] ?? {});
    final my = profiles.where((p) => p.id == r['to_pet']).firstOrNull;
    notes.removeWhere((n) => n.id == 'fr-$reqId');
    await loadFriends().catchError((_) => false);
    changed();
    toast(accept ? '${my?.name ?? ''} ба ${other.n} найзууд боллоо!' : 'Хүсэлтээс татгалзлаа.');
  }

  Future<bool> removeReq(String reqId) async {
    try {
      await sb.from('friend_requests').delete().eq('id', reqId);
    } catch (_) {
      toast('Хасаж чадсангүй. Дахин оролдоно уу.');
      return false;
    }
    await loadFriends().catchError((_) => false);
    return true;
  }

  /* ---------- notifications ---------- */
  void addNote(String type, String t, String b, {String action = 'none', String? id, bool ring = true}) {
    notes.insert(0, Note(id: id ?? 'n${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}${Random().nextInt(1 << 20).toRadixString(36)}', type: type, t: t, b: b, action: action, time: DateTime.now().millisecondsSinceEpoch));
    if (notes.length > 30) notes = notes.sublist(0, 30);
    save();
    if (ring) onBellRing?.call();
    changed();
  }

  void seedNotes() {
    final now = DateTime.now().millisecondsSinceEpoch;
    final fresh = products.where((p) => p.isNew && p.pets.any(pets.contains)).firstOrNull ?? products.where((p) => p.isNew).firstOrNull;
    notes = [
      Note(id: 'seed-gift', type: 'gift', t: 'Эхний захиалгад 10% хөнгөлөлт', b: '${user!.name}, Zoomies-д тавтай морил! Хөнгөлөлт сагсанд автоматаар тооцогдоно.', action: 'cart', time: now),
      if (fresh != null) Note(id: 'seed-new', type: 'new', t: 'Бүтээгдэхүүнүүд', b: '${fresh.n} одоо худалдаанд гарлаа.', action: 'product:${fresh.id}', time: now - 60000),
      Note(id: 'seed-star', type: 'star', t: 'Танд $points бонус од байна', b: '10 од цуглуулбал 10,000₮ хөнгөлөлт эдэлнэ.', action: 'stars', time: now - 120000),
    ];
    save();
  }

  int get unread => notes.where((n) => !n.read).length;

  /* ---------- cart and orders ---------- */
  ({int count, int sub, int ship, int disc, int stars, int starsMax, int starDisc, int total}) cartTotals() {
    var count = 0, sub = 0;
    cart.forEach((id, q) {
      final p = prodBy(id);
      if (p == null) return;
      count += q;
      sub += q * p.price;
    });
    final ship = sub == 0 || sub >= 50000 ? 0 : 5000;
    // 10% off the first order; signed in, the server decides with the same rule
    final first = cloudOn ? !myOrders.any((o) => o['status'] != 'cancelled') : orders == 0;
    final disc = first ? (sub * 0.1 / 100).round() * 100 : 0;
    // bonus stars: spent in steps of 10, 1 star = 1,000₮ off the goods (never the delivery)
    final starsMax = max(0, min((points ~/ 10) * 10, ((sub - disc) ~/ 10000) * 10));
    final stars = min(coStars, starsMax), starDisc = stars * 1000;
    return (count: count, sub: sub, ship: ship, disc: disc, stars: stars, starsMax: starsMax, starDisc: starDisc, total: sub - disc - starDisc + ship);
  }

  void addToCart(String id, int qty) {
    cart[id] = (cart[id] ?? 0) + qty;
    save();
    changed();
  }

  List<Pet> tagReady() => profiles.where((x) => x.cloud && x.tag.isNotEmpty).toList();

  List<Map<String, dynamic>> recentOrders() => myOrders.where((o) {
        if (['new', 'paid', 'delivering'].contains(o['status'])) return true;
        return DateTime.now().millisecondsSinceEpoch - parseTime(o['created_at'] as String?) < 21 * 86400000;
      }).toList();

  Future<void> loadMyOrders() async {
    if (!cloudOn) return;
    try {
      myOrders = _maps(await sb.from('orders').select('id, number, total, status, payment_method, created_at, items').eq('user_id', user!.id).order('created_at', ascending: false).limit(20));
      save();
    } catch (_) {}
    // star balance lives on the server (supabase/stars.sql); without that file the phone's own count stays
    try {
      final s = await sb.rpc('my_stars');
      if (s is num) {
        points = s.toInt();
        save();
      }
    } catch (_) {}
    changed();
  }

  void startOrdersLive() {
    if (!cloudOn || _ordChan != null) return;
    _ordChan = sb
        .channel('my-orders')
        .onPostgresChanges(
            event: PostgresChangeEvent.update, schema: 'public', table: 'orders',
            filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'user_id', value: user!.id),
            callback: (payload) {
              final o = payload.newRecord;
              final was = myOrders.where((x) => x['id'] == o['id']).firstOrNull?['status'];
              loadMyOrders();
              final s = o['status'];
              if (s != null && s != was) {
                final msg = {
                  'paid': '#${o['number']} захиалгын төлбөр баталгаажлаа.',
                  'delivering': '#${o['number']} захиалга хүргэлтэд гарлаа. Удахгүй холбогдоно.',
                  'done': '#${o['number']} захиалга хүргэгдлээ. Баярлалаа!',
                  'cancelled': '#${o['number']} захиалга цуцлагдлаа.',
                }[s];
                if (msg != null) {
                  addNote(s == 'delivering' ? 'truck' : 'box', orderStatus[s]!.$1, msg);
                  toast(msg);
                }
              }
            })
      ..subscribe();
  }

  /// Sends the order. Returns null when it went through (the done screen is filled in), or an error message.
  Future<String?> checkout() async {
    final addr = coAddr.trim(), phone = coPhone.trim();
    final items = cart.entries.map((e) => {'id': e.key, 'qty': e.value}).toList();
    final useStars = cartTotals().stars;
    final args = <String, dynamic>{'p_items': items, 'p_address': addr, 'p_phone': phone, 'p_payment': coPay};
    if (useStars > 0) args['p_stars'] = useStars; // only sent when used, so a server without stars.sql still takes plain orders
    if (coLat != null && coLng != null) {
      args['p_lat'] = coLat;
      args['p_lng'] = coLng;
    }
    dynamic data;
    String? err;
    Future<void> go() async {
      try {
        data = await sb.rpc('place_order', params: args);
        err = null;
      } on PostgrestException catch (e) {
        err = e.message;
      } catch (e) {
        err = e.toString();
      }
    }

    await go();
    // a server without delivery.sql does not know the map spot yet: the order still goes, without it
    if (err != null && args['p_lat'] != null && RegExp(r'p_lat|p_lng|function|schema cache', caseSensitive: false).hasMatch(err!)) {
      args.remove('p_lat');
      args.remove('p_lng');
      await go();
    }
    if (err != null) {
      final m = err!;
      final gone = RegExp('unavailable', caseSensitive: false).hasMatch(m);
      final starsMsg = RegExp('not enough stars', caseSensitive: false).hasMatch(m)
          ? 'Бонус од хүрэлцэхгүй байна. Одны тоо шинэчлэгдлээ.'
          : RegExp('stars exceed', caseSensitive: false).hasMatch(m)
              ? 'Бонус одны хөнгөлөлт барааны дүнгээс хэтэрч байна.'
              : (useStars > 0 && RegExp(r'p_stars|function|schema cache', caseSensitive: false).hasMatch(m))
                  ? 'Бонус од ашиглах боломж түр ажиллахгүй байна. Одгүйгээр захиалж болно.'
                  : '';
      if (gone) unawaited(refreshCatalog());
      if (starsMsg.isNotEmpty) {
        coStars = 0;
        await loadMyOrders();
      }
      return gone ? 'Сагсанд байгаа зарим бараа одоо худалдаанд байхгүй байна. Сагсаа шалгана уу.' : (starsMsg.isNotEmpty ? starsMsg : 'Захиалга илгээж чадсангүй. Дахин оролдоно уу.');
    }
    final o = Map<String, dynamic>.from(data as Map);
    final total = (o['total'] as num?)?.toInt() ?? 0;
    final used = (o['stars_used'] as num?)?.toInt() ?? 0;
    final earned = (o['stars_earned'] as num?)?.toInt() ?? max(1, total ~/ 10000);
    // QR collars: tell the server which pets they are for, so the admin gets each pet's code
    final tagFor = ((o['items'] as List?) ?? []).any((it) => it is Map && it['id'] == tagId) ? tagPets.where((x) => tagReady().any((r) => r.id == x)).toList() : <String>[];
    if (tagFor.isNotEmpty) {
      try {
        await sb.rpc('order_tags', params: {'p_order': o['id'], 'p_pets': tagFor});
      } catch (e) {
        debugPrint('order_tags $e');
      }
    }
    tagPets = [];
    points = max(0, points - used + earned);
    coStars = 0;
    orders += 1;
    cart.clear();
    if (user!.phone.isEmpty) user!.phone = phone;
    user!.address = addr;
    myOrders.insert(0, o);
    save();
    addNote('box', '#${o['number']} захиалга илгээгдлээ', '${fmt(total)}-ийн захиалгыг хүлээн авлаа. Удахгүй холбогдоно.', ring: false);
    addNote('star', '+$earned бонус од', 'Одоо танд $points од байна. 10 од = 10,000₮ хөнгөлөлт.', action: 'stars', ring: false);
    doneText = o['payment_method'] == 'transfer'
        ? '${user!.name}, таны #${o['number']} захиалгыг хүлээн авлаа. Төлбөр орсны дараа ${o['phone'] ?? phone} дугаарт залгаж хүргэнэ.'
        : '${user!.name}, таны #${o['number']} дугаартай ${fmt(total)}-ийн захиалгыг хүлээн авлаа. ${o['phone'] ?? phone} дугаарт залгаж хүргэнэ.';
    doneAward = used > 0 ? '$used од ашиглаж ${fmt((o['stars_discount'] as num?) ?? used * 1000)} хэмнэлээ · +$earned од авлаа' : '+$earned бонус од авлаа';
    unawaited(loadMyOrders()); // the server's star balance is the real one
    changed();
    return null;
  }

  /* ---------- food stock ---------- */
  String get _foodKey => 'zoomies.food.${user?.id.isNotEmpty == true ? user!.id : (user?.email ?? 'local')}';
  void saveFoodLocal() => prefs.setString(_foodKey, jsonEncode(food));
  void loadFoodLocal() {
    try {
      final j = jsonDecode(prefs.getString(_foodKey) ?? '{}');
      food = {for (final e in (j as Map).entries) e.key.toString(): Map<String, dynamic>.from(e.value as Map)};
    } catch (_) {
      food = {};
    }
  }

  /// grams used since the bag was opened, and the average of the last 7 days that have a food entry
  Map<String, dynamic>? foodOutlook(Pet p) {
    final f = food[p.id];
    if (f == null) return null;
    final logs = p.logs.where((l) => l.type == 'food' && (l.amount ?? 0) > 0).toList();
    final opened = (f['opened'] ?? todayStr()).toString();
    final used = logs.where((l) => l.date.compareTo(opened) >= 0).fold<int>(0, (a, l) => a + l.amount!);
    final since = addDays(todayStr(), -7);
    final recent = logs.where((l) => l.date.compareTo(since) > 0).toList();
    final days = recent.map((l) => l.date).toSet().length;
    final perDay = days > 0 ? recent.fold<int>(0, (a, l) => a + l.amount!) / days : 0.0;
    final pack = (f['pack_g'] as num?)?.toInt() ?? 0;
    final left = max(0, pack - used);
    return {...f, 'used': used, 'left': left, 'perDay': perDay, 'daysLeft': perDay > 0 ? (left / perDay).floor() : null, 'pct': pack > 0 ? left / pack : 0.0};
  }

  void saveFood(Pet p, Map<String, dynamic>? f) {
    if (f != null) {
      food[p.id] = {'product_id': f['product_id'], 'product_name': f['product_name'], 'pack_g': f['pack_g'], 'opened': f['opened']};
    } else {
      food.remove(p.id);
    }
    saveFoodLocal();
    changed();
    if (hasSvc && cloudOn && p.cloud) {
      final q = f != null
          ? sb.from('food_stocks').upsert({'pet_id': p.id, 'product_id': f['product_id'], 'product_name': f['product_name'], 'pack_g': f['pack_g'], 'opened': f['opened'], 'reminded_on': null})
          : sb.from('food_stocks').delete().eq('pet_id', p.id);
      q.then((_) {}, onError: (e) => debugPrint('food $e'));
    }
  }

  Future<void> loadFood() async {
    if (!hasSvc || !cloudOn) return;
    try {
      final data = await sb.from('food_stocks').select('pet_id, product_id, product_name, pack_g, opened');
      food = {for (final r in data) r['pet_id'].toString(): {'product_id': r['product_id'], 'product_name': r['product_name'], 'pack_g': r['pack_g'], 'opened': r['opened'], 'noted': food[r['pet_id']]?['noted']}};
      saveFoodLocal();
    } catch (_) {}
  }

  /* ---------- reminders to feed and walk ---------- */
  /// only where a notification can reach this phone at all
  bool get canRemind => hasRemind && cloudOn && push.isNotEmpty;

  Future<void> loadReminders() async {
    if (!cloudOn) return;
    try {
      final me = user!.id, out = <String, Map<String, String>>{};
      for (final r in await sb.from('care_reminders').select('pet_id, slot, at')) {
        (out[r['pet_id'].toString()] ??= {})[r['slot'].toString()] = hm(r['at']);
      }
      if (user?.id != me) return;
      reminders = out;
      hasRemind = true;
    } catch (_) {}
  }

  /// [at] null = no longer. One after the other, so the last choice is the one that stays
  Future<bool> setReminder(String pet, String slot, String? at) {
    final old = reminders[pet]?[slot];
    at == null ? reminders[pet]?.remove(slot) : (reminders[pet] ??= {})[slot] = at;
    changed();
    final done = _remindQ.then((_) async {
      try {
        final t = sb.from('care_reminders');
        await (at == null ? t.delete().eq('pet_id', pet).eq('slot', slot) : t.upsert({'pet_id': pet, 'slot': slot, 'at': at})).timeout(const Duration(seconds: 12));
        return true;
      } catch (e) {
        debugPrint('remind $e');
        if (reminders[pet]?[slot] == at) {
          old == null ? reminders[pet]?.remove(slot) : (reminders[pet] ??= {})[slot] = old;
          changed();
        }
        return false;
      }
    });
    _remindQ = done;
    return done;
  }

  /// once a day a low bag goes in the bell
  void foodReminder(Pet p) {
    final o = foodOutlook(p);
    if (o == null) return;
    final dl = o['daysLeft'] as int?;
    if (dl == null || dl > foodLead || food[p.id]!['noted'] == todayStr()) return;
    food[p.id]!['noted'] = todayStr();
    saveFoodLocal();
    final prod = o['product_id'] != null ? prodBy(o['product_id'].toString()) : null;
    addNote('box', '${p.name}-ийн хоол ${dl <= 0 ? 'дууссан' : '$dl хоногийн дараа дуусна'}', '${o['product_name']}${prod != null ? ' · Нэг товчоор дахин захиалаарай' : ''}', action: prod != null ? 'reorder:${p.id}' : 'tab:home');
  }

  /* ---------- vet appointments, finders, adoption requests ---------- */
  List<Pet> cloudPets() => profiles.where((p) => p.cloud).toList();
  bool canBook(Map? c) => c != null && c['booking'] != false && hasSvc && cloudOn && cloudPets().isNotEmpty;

  Future<void> loadAppts() async {
    if (!cloudOn) return;
    try {
      appts = _maps(await sb.from('appointments').select('*').eq('user_id', user!.id).order('day').order('at'));
      hasSvc = true; // the table exists = features.sql has been run
    } catch (_) {
      hasSvc = false;
    }
  }

  Future<void> loadFound() async {
    if (!hasSvc || !cloudOn) return;
    try {
      found = _maps(await sb.from('found_reports').select('*').order('created_at', ascending: false).limit(60));
    } catch (_) {}
  }

  Future<void> loadMyReqs() async {
    if (!hasSvc || !cloudOn) return;
    try {
      myReqs = _maps(await sb.from('adoption_requests').select('*').eq('user_id', user!.id).order('created_at', ascending: false));
    } catch (_) {}
  }

  Future<void> svcAfterLoad() async {
    loadFoodLocal();
    await loadAppts();
    await Future.wait([loadFood(), loadReminders(), loadFound(), loadMyReqs(), loadOrg().catchError((_) {}), loadScores()]);
    await loadComplaints();
    changed();
    startSvcLive();
  }

  Map<String, dynamic>? clinicById(Object? id) => clinics.where((c) => c['id'] == id).firstOrNull;
  Map<String, dynamic>? vetById(Object? id) => vets.where((c) => c['id'] == id).firstOrNull;
  Map<String, dynamic> shelterOf(Map a) => shelters.where((s) => s['id'] == a['shelter_id']).firstOrNull ?? {};

  void startSvcLive() {
    if (!hasSvc || _svcChan != null || !cloudOn) return;
    final me = user!.id;
    _svcChan = sb
        .channel('services')
        .onPostgresChanges(event: PostgresChangeEvent.insert, schema: 'public', table: 'found_reports', callback: (payload) async {
          final r = payload.newRecord;
          final p = profiles.where((x) => x.id == r['pet_id']).firstOrNull;
          if (p == null) return;
          await loadFound();
          addNote('friend', '${p.name}-г олсон хүн мэдэгдлээ!', '${(r['message'] ?? '').toString().isNotEmpty ? r['message'] : 'QR хүзүүвчийг уншуулсан байна.'}${r['lat'] != null ? ' · Байршлыг газрын зураг дээр харах' : ''}', action: 'found:${r['id']}');
          toast('${p.name}-г олсон хүн мэдэгдлээ!');
        })
        .onPostgresChanges(
            event: PostgresChangeEvent.update, schema: 'public', table: 'appointments',
            filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'user_id', value: me),
            callback: (payload) async {
              final a = payload.newRecord;
              final was = appts.where((x) => x['id'] == a['id']).firstOrNull?['status'];
              await loadAppts();
              changed();
              if (a['status'] != was && (a['status'] == 'confirmed' || a['status'] == 'cancelled')) {
                final c = clinicById(a['clinic_id']);
                final msg = '${a['pet_name']} · ${c?['name'] ?? ''} · ${prettyDate(a['day'].toString()).substring(5)} ${hm(a['at'])}';
                final ok = a['status'] == 'confirmed';
                addNote(ok ? 'box' : 'new', ok ? 'Цаг баталгаажлаа' : 'Цаг цуцлагдлаа', msg + ((a['note'] ?? '').toString().isNotEmpty ? ' · ${a['note']}' : ''), action: 'tab:vets');
                toast(ok ? 'Эмчийн цаг баталгаажлаа!' : 'Эмнэлэг цагийг цуцаллаа.');
              }
            })
        .onPostgresChanges(
            event: PostgresChangeEvent.update, schema: 'public', table: 'adoption_requests',
            filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'user_id', value: me),
            callback: (payload) async {
              final r = payload.newRecord;
              final was = myReqs.where((x) => x['id'] == r['id']).firstOrNull?['status'];
              await loadMyReqs();
              changed();
              if (r['status'] != was && reqStatus.containsKey(r['status'])) {
                final a = adopt.where((x) => x['id'] == r['adoption_id']).firstOrNull;
                addNote('friend', '${a?['name'] ?? 'Үрчлэлт'}: ${reqStatus[r['status']]!.$1}',
                    r['status'] == 'approved' ? 'Баяр хүргэе! Асрамжийн газар тантай холбогдоно.' : 'Үрчлэх хүсэлтийн төлөв шинэчлэгдлээ.', action: 'tab:adopt');
              }
            })
        .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'food_stocks', callback: (_) => loadFood().then((_) => changed()))
      ..subscribe();
  }

  /* ---------- my organisation: a clinic or a shelter run from the app (supabase/orgs.sql) ---------- */
  String get orgStatus => (org?['status'] ?? '').toString();
  bool get isClinicOrg => org?['kind'] == 'clinic';

  /// is orgs.sql in place? asked before sign-up offers the choice (a signed-out phone gets no rows, only a yes)
  Future<void> probeOrgs() async {
    try {
      await sb.from('organizations').select('id').limit(1);
      hasOrgs = true;
    } on PostgrestException catch (e) {
      if (_noTable(e)) hasOrgs = false;
    } catch (_) {} // offline: keep what is known
  }

  bool _noTable(PostgrestException e) => const ['PGRST205', '42P01'].contains(e.code);

  void _clearOrg() {
    if (_orgChan != null) sb.removeChannel(_orgChan!);
    _orgChan = null;
    org = orgPlace = null;
    _orgSeen = null;
    orgVets = [];
    orgAppts = [];
    orgBlocks = null;
    orgPets = [];
    orgReqs = [];
    orgLoaded = false;
  }

  /// the application and, once approved, the page with everything on it (hidden vets and animals too)
  Future<void> loadOrg() async {
    if (!cloudOn) return;
    final me = user!.id;
    try {
      final o = await sb.from('organizations').select('*').eq('user_id', me).maybeSingle();
      Map<String, dynamic>? place;
      List<Map<String, dynamic>> vs = [], aps = [], ps = [], rs = [];
      List<Map<String, dynamic>>? bs;
      if (o != null && o['status'] == 'approved') {
        final clinic = o['kind'] == 'clinic', pid = o[clinic ? 'clinic_id' : 'shelter_id'];
        if (pid != null) {
          place = await sb.from(clinic ? 'clinics' : 'shelters').select('*').eq('id', pid).maybeSingle();
          if (clinic) {
            final r = await Future.wait([
              sb.from('vets').select('*').eq('clinic_id', pid).order('sort').order('created_at'),
              sb.from('appointments').select('*').eq('clinic_id', pid).gte('day', addDays(todayStr(), -60)).order('day').order('at'),
            ]);
            vs = _maps(r[0]);
            aps = _maps(r[1]);
            if (place?.containsKey('week') == true) bs = _maps(await sb.from('clinic_blocks').select('*').eq('clinic_id', pid).gte('day', todayStr()).order('day').order('at'));
          } else {
            ps = _maps(await sb.from('adoptions').select('*').eq('shelter_id', pid).order('sort').order('created_at', ascending: false));
            if (ps.isNotEmpty) rs = _maps(await sb.from('adoption_requests').select('*').inFilter('adoption_id', [for (final p in ps) p['id']]).order('created_at', ascending: false).limit(200));
          }
        }
      }
      if (user?.id != me) return; // signed out meanwhile
      org = o;
      orgPlace = place;
      orgVets = vs;
      orgAppts = aps;
      orgBlocks = bs;
      orgPets = ps;
      orgReqs = rs;
      hasOrgs = orgLoaded = true;
      _loadOrgSeen(me);
    } on PostgrestException catch (e) {
      if (!_noTable(e)) rethrow;
      hasOrgs = false;
      changed();
      return;
    }
    changed();
    _startOrgLive();
  }

  Future<void> _orgSoon() async {
    _orgT?.cancel();
    _orgT = Timer(const Duration(milliseconds: 300), () => loadOrg().catchError((_) {}));
  }

  /// what waits for an answer: new bookings or new adoption requests
  int get orgWaiting => isClinicOrg
      ? orgAppts.where((a) => a['status'] == 'requested' && a['day'].toString().compareTo(todayStr()) >= 0).length
      : orgReqs.where((r) => r['status'] == 'new').length;

  /* what is new on my organisation's page since I last opened it: a booking or a request, or the admin's decision */
  Set<String>? _orgSeen; // null until the saved list is read
  String get _orgSeenKey => 'zoomies.orgseen.${user?.id}';
  List<String> get _orgMarks => [
        'is-$orgStatus',
        for (final r in isClinicOrg ? orgAppts : orgReqs)
          if (isClinicOrg ? r['status'] == 'requested' && r['day'].toString().compareTo(todayStr()) >= 0 : r['status'] == 'new') r['id'].toString(),
        for (final c in clinicComplaints)
          if (complaintWaits(c)) 'c-${c['id']}',
      ];
  int get orgNews => org == null || _orgSeen == null ? 0 : _orgMarks.where((m) => !_orgSeen!.contains(m)).length;

  void _loadOrgSeen(String me) {
    if (org == null || _orgSeen != null) return;
    final saved = prefs.getStringList(_orgSeenKey);
    _orgSeen = {...?saved};
    if (saved == null) {
      // the first time on this phone: how it stands today is not news, what waits for an answer is
      _orgSeen!.add('is-$orgStatus');
      unawaited(prefs.setStringList(_orgSeenKey, [..._orgSeen!]));
    }
  }

  /// my organisation's page is open: nothing on it is new any more, and the bell's notes about it are read
  void orgSaw() {
    final unread = notes.where((n) => n.action == 'tab:org' && !n.read).toList();
    if (orgNews == 0 && unread.isEmpty) return;
    for (final n in unread) {
      n.read = true;
    }
    if (_orgSeen != null) {
      _orgSeen = {..._orgMarks};
      unawaited(prefs.setStringList(_orgSeenKey, [..._orgSeen!]));
    }
    save();
    changed();
  }

  void _startOrgLive() {
    if (org == null || _orgChan != null || !cloudOn) return;
    _orgChan = sb
        .channel('my-org')
        .onPostgresChanges(
            event: PostgresChangeEvent.update, schema: 'public', table: 'organizations',
            filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'user_id', value: user!.id),
            callback: (payload) {
              final s = payload.newRecord['status'], was = orgStatus;
              if (s != was) {
                final (t, b) = switch (s) {
                  'approved' => ('Байгууллага баталгаажлаа', 'Одоо мэдээллээ апп-аасаа удирдаарай.'),
                  'declined' => ('Байгууллагын хүсэлт буцаагдлаа', (payload.newRecord['note'] ?? 'Мэдээллээ шалгаад дахин илгээнэ үү.').toString()),
                  'blocked' => ('Байгууллагын хуудас түр хаагдлаа', (payload.newRecord['note'] ?? '').toString()),
                  _ => ('', ''),
                };
                if (t.isNotEmpty) {
                  addNote(s == 'approved' ? 'box' : 'new', t, b, action: 'tab:org');
                  toast(t);
                }
              }
              _orgSoon();
            })
        .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'appointments', callback: (payload) {
          final r = payload.newRecord;
          if (!isClinicOrg || r['clinic_id'] == null || r['clinic_id'] != orgPlace?['id']) return; // my own booking somewhere else
          if (payload.eventType == PostgresChangeEvent.insert) {
            addNote('box', 'Шинэ цаг захиалга', '${r['pet_name']} · ${prettyDate(r['day'].toString()).substring(5)} ${hm(r['at'])}', action: 'tab:org');
            toast('Шинэ цаг захиалга ирлээ!');
          }
          _orgSoon();
        })
        .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: 'adoption_requests', callback: (payload) {
          final r = payload.newRecord;
          final a = orgPets.where((x) => x['id'] == r['adoption_id']).firstOrNull;
          if (isClinicOrg || a == null) return;
          if (payload.eventType == PostgresChangeEvent.insert) {
            addNote('friend', 'Шинэ үрчлэх хүсэлт', '${r['name']} · ${a['name']}', action: 'tab:org');
            toast('Шинэ үрчлэх хүсэлт ирлээ!');
          }
          _orgSoon();
        })
      ..subscribe();
  }

  /// a photo into the organisation's own folder; returns its public address
  Future<String> orgUpload(String dataUrl) async {
    final path = 'orgs/${user!.id}/${uuid()}.jpg';
    await sb.storage.from('catalog').uploadBinary(path, base64Decode(dataUrl.split(',').last), fileOptions: const FileOptions(contentType: 'image/jpeg'));
    return '$sbUrl/storage/v1/object/public/catalog/$path';
  }

  /// a replaced photo is deleted, if it is one of ours
  void orgDropPhoto(Object? url) {
    final at = '/object/public/catalog/orgs/${user?.id}/', s = (url ?? '').toString(), i = s.indexOf(at);
    if (i < 0) return;
    sb.storage.from('catalog').remove(['orgs/${user!.id}/${s.substring(i + at.length)}']).then((_) {}, onError: (_) {});
  }

  void markFoundSeen() {
    final ids = found.where((r) => r['seen'] != true).map((r) => r['id']).toList();
    if (ids.isEmpty) return;
    for (final r in found) {
      r['seen'] = true;
    }
    changed();
    sb.from('found_reports').update({'seen': true}).inFilter('id', ids).then((_) {}, onError: (_) {});
  }

  /* ---------- navigation ---------- */
  static const tabs = ['feed', 'shop', 'home', 'vets', 'adopt', 'qr'];
  void go(String s, {bool back = false}) {
    if (s == 'welcome') backStack.clear();
    if (tabs.contains(s)) {
      if (screen == 'app' && tab == s) return;
      if (screen == 'app' && !back) {
        backStack.add(tab);
        if (backStack.length > 20) backStack.removeAt(0);
      }
      screenBack = back;
      tab = s;
      screen = 'app';
      if (s == 'qr') Future.delayed(const Duration(milliseconds: 1500), markFoundSeen);
    } else {
      screenBack = back;
      screen = s;
    }
    changed();
  }

  /// the phone's Back button: true when the app took a step back itself
  bool stepBack() {
    if (screen == 'done') {
      go('home', back: true);
      return true;
    }
    if (screen == 'forgot') {
      go('login', back: true);
      return true;
    }
    if (screen == 'signup' || screen == 'login') {
      go('welcome', back: true);
      return true;
    }
    if (screen == 'pets') {
      petsBack();
      return true;
    }
    if (screen == 'org' && pets.isNotEmpty) {
      go('home', back: true);
      return true;
    }
    if (screen == 'app') {
      String? prev;
      while (backStack.isNotEmpty && (prev = backStack.removeLast()) == tab) {
        prev = null;
      }
      if (prev != null) {
        go(prev, back: tabs.indexOf(prev) < tabs.indexOf(tab));
        return true;
      }
      if (tab != 'home') {
        go('home', back: true);
        return true;
      }
    }
    return false;
  }

  void enterApp() {
    if (pets.isNotEmpty) {
      filter = 'all';
      if (notes.isEmpty) seedNotes();
      go('home');
    } else if (orgAccount || org != null) {
      go('org'); // an organisation without pets of its own
    } else {
      editPets = false;
      openPets();
    }
  }

  void openPets() {
    petsBefore = {...pets};
    go('pets', back: editPets);
  }

  void petsBack() {
    if (editPets) {
      if (petsBefore != null) pets = {...petsBefore!};
      go(pets.isEmpty && (orgAccount || org != null) ? 'org' : 'home', back: true);
    } else if (orgAccount || org != null) {
      go('org', back: true);
    } else {
      go(viaGoogle ? 'finish' : 'signup', back: true);
    }
  }
}

final st = Store();

/// Small fetch helper for the map services (OpenStreetMap)
Future<dynamic> getJson(String url) async {
  final r = await http.get(Uri.parse(url), headers: {'Accept': 'application/json'});
  if (r.statusCode != 200) throw Exception(r.statusCode);
  return jsonDecode(utf8.decode(r.bodyBytes));
}
