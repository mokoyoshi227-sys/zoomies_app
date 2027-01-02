import 'dart:typed_data';

import 'config.dart';
import 'status_look.dart';
import 'util.dart';

String _s(Object? v) => v == null ? '' : v.toString();
bool _b(Object? v) => v == true;

/// One health-log entry: food, walk, med or vaccine.
class HealthLog {
  HealthLog({required this.id, required this.type, required this.date, this.time = '', this.note = '', this.amount, this.minutes, this.km = 0, this.name = '', this.dose = '', this.due = '', this.synced = false, this.dirty = true});
  String id, type, date, time, note, name, dose, due;
  int? amount, minutes;
  double km;
  bool synced, dirty;

  Map<String, dynamic> toJson() => {'id': id, 'type': type, 'date': date, 'time': time, 'note': note, 'amount': amount, 'minutes': minutes, 'km': km, 'name': name, 'dose': dose, 'due': due, 'synced': synced, 'dirty': dirty};
  factory HealthLog.fromJson(Map j) => HealthLog(
      id: _s(j['id']), type: _s(j['type']), date: _s(j['date']), time: _s(j['time']), note: _s(j['note']),
      amount: (j['amount'] as num?)?.round(), minutes: (j['minutes'] as num?)?.round(), km: (j['km'] as num?)?.toDouble() ?? 0,
      name: _s(j['name']), dose: _s(j['dose']), due: _s(j['due']), synced: _b(j['synced']), dirty: j['dirty'] != false);

  Map<String, dynamic> toRow(String petId) => {
        'id': id, 'pet_id': petId, 'type': type, 'log_date': date, 'log_time': time.isEmpty ? null : time,
        'amount_g': type == 'food' ? amount : null, 'minutes': type == 'walk' ? minutes : null, 'km': type == 'walk' ? km : null,
        'name': name.isEmpty ? null : name, 'dose': type == 'med' && dose.isNotEmpty ? dose : null, 'due': type == 'vaccine' && due.isNotEmpty ? due : null,
        'note': note.isEmpty ? null : note,
      };
  factory HealthLog.fromRow(Map r) => HealthLog(
      id: _s(r['id']), type: _s(r['type']), date: _s(r['log_date']), time: hm(r['log_time']), note: _s(r['note']),
      amount: (r['amount_g'] as num?)?.round(), minutes: (r['minutes'] as num?)?.round(), km: (r['km'] as num?)?.toDouble() ?? 0,
      name: _s(r['name']), dose: _s(r['dose']), due: _s(r['due']), synced: true, dirty: false);
}

/// A note per pet that can be ticked off.
class Memo {
  Memo({required this.id, required this.text, this.done = false, this.doneDate = '', required this.date, required this.at, this.synced = false, this.dirty = true});
  String id, text, doneDate, date;
  bool done, synced, dirty;
  int at;
  Map<String, dynamic> toJson() => {'id': id, 'text': text, 'done': done, 'doneDate': doneDate, 'date': date, 'at': at, 'synced': synced, 'dirty': dirty};
  factory Memo.fromJson(Map j) => Memo(id: _s(j['id']), text: _s(j['text']), done: _b(j['done']), doneDate: _s(j['doneDate']), date: _s(j['date']), at: (j['at'] as num?)?.toInt() ?? 0, synced: _b(j['synced']), dirty: j['dirty'] != false);
  Map<String, dynamic> toRow(String petId) => {
        'id': id, 'pet_id': petId, 'body': text, 'done': done, 'done_date': done && doneDate.isNotEmpty ? doneDate : null, 'added_on': date,
        'created_at': DateTime.fromMillisecondsSinceEpoch(at == 0 ? DateTime.now().millisecondsSinceEpoch : at).toUtc().toIso8601String(),
      };
  factory Memo.fromRow(Map r) => Memo(id: _s(r['id']), text: _s(r['body']), done: _b(r['done']), doneDate: _s(r['done_date']), date: _s(r['added_on']), at: parseTime(r['created_at'] as String?), synced: true, dirty: false);
}

/// One of the user's pets.
class Pet {
  Pet({required this.id, required this.k, required this.name, this.photo = '', this.photoPath = '', this.sex = '', this.birth = '', this.breed = '', this.weight = '', this.code = '', this.tag = '', this.lost = false, this.lostNote = '', this.tagPhone = false, this.cloud = false, this.dirty = false, List<HealthLog>? logs, List<Memo>? memos})
      : logs = logs ?? [],
        memos = memos ?? [];
  String id, k, name, photo, photoPath, sex, birth, breed, weight, code, tag, lostNote;
  bool lost, tagPhone, cloud, dirty;
  List<HealthLog> logs;
  List<Memo> memos;

  Map<String, dynamic> toJson() => {
        'id': id, 'k': k, 'name': name, 'photo': photo, 'photoPath': photoPath, 'sex': sex, 'birth': birth, 'breed': breed, 'weight': weight, 'code': code, 'tag': tag,
        'lost': lost, 'lostNote': lostNote, 'tagPhone': tagPhone, 'cloud': cloud, 'dirty': dirty,
        'logs': logs.map((x) => x.toJson()).toList(), 'memos': memos.map((x) => x.toJson()).toList(),
      };
  factory Pet.fromJson(Map j) => Pet(
        id: _s(j['id']), k: _s(j['k']), name: _s(j['name']), photo: _s(j['photo']), photoPath: _s(j['photoPath']), sex: _s(j['sex']), birth: _s(j['birth']), breed: _s(j['breed']), weight: _s(j['weight']),
        code: _s(j['code']), tag: _s(j['tag']), lost: _b(j['lost']), lostNote: _s(j['lostNote']), tagPhone: _b(j['tagPhone']), cloud: _b(j['cloud']), dirty: _b(j['dirty']),
        logs: ((j['logs'] as List?) ?? []).whereType<Map>().map(HealthLog.fromJson).toList(),
        memos: ((j['memos'] as List?) ?? []).whereType<Map>().map(Memo.fromJson).toList(),
      );

  Map<String, dynamic> toRow({required bool tags}) => {
        'id': id, 'kind': k, 'name': name, 'sex': sex.isEmpty ? null : sex, 'birth': birth.isEmpty ? null : birth, 'breed': breed.isEmpty ? null : breed,
        'weight': weight.isEmpty ? null : double.tryParse(weight), 'photo_path': photoPath.isEmpty ? null : photoPath,
        if (tags) ...{'lost': lost, 'lost_note': lostNote.isEmpty ? null : lostNote, 'tag_phone': tagPhone},
      };

  /// server copy wins: everything but the local health log and memos
  void applyRow(Map r) {
    id = _s(r['id']);
    k = _s(r['kind']);
    name = _s(r['name']);
    sex = _s(r['sex']);
    birth = _s(r['birth']);
    breed = _s(r['breed']);
    weight = r['weight'] != null ? num0(r['weight'] as num, 2) : '';
    photoPath = _s(r['photo_path']);
    photo = photoPath.isEmpty ? '' : photoUrl(photoPath);
    code = _s(r['share_code']);
    cloud = true;
    dirty = false;
    tag = _s(r['tag_code']);
    lost = _b(r['lost']);
    lostNote = _s(r['lost_note']);
    tagPhone = _b(r['tag_phone']);
  }

  factory Pet.fromRow(Map r) => Pet(id: '', k: '', name: '')..applyRow(r);
}

/// A snapshot of another pet (a friend's card, a shared link).
class PetCard {
  PetCard({required this.id, required this.n, required this.k, this.s = '', this.b = '', this.br = '', this.w = '', this.o = '', this.ph = ''});
  final String id, n, k, s, b, br, w, o, ph;
  factory PetCard.fromServer(Map c) => PetCard(
      id: _s(c['id']), n: _s(c['name']), k: _s(c['kind']), s: _s(c['sex']), b: _s(c['birth']), br: _s(c['breed']),
      w: c['weight'] != null ? num0(c['weight'] as num, 2) : '', o: _s(c['owner_name']), ph: c['photo_path'] != null ? photoUrl(c['photo_path'] as String) : '');
  factory PetCard.ofPet(Pet p, String owner) => PetCard(id: p.id, n: p.name, k: p.k, s: p.sex, b: p.birth, br: p.breed, w: p.weight, o: owner, ph: p.photo);
}

/// One message in a chat. [thread] is the chat it is in: a friendship's id or a group's. [at] is the server's
/// time as text (exact, for loading older ones); [state] tells how a message written on this phone is doing:
/// ok, sending or failed. [kind]: text, sticker, image, video, voice, file, call or note (a line about the group).
class ChatMsg {
  ChatMsg({required this.id, required this.thread, required this.pet, required this.text, required this.at, this.deleted = false, this.read = false, this.state = 'ok', this.kind = 'text', this.media, this.bytes, this.mime = '', this.ext = ''});
  final String id, thread, pet, kind;
  String text, at, state;
  bool deleted, read;

  /// about its file: path, name, size, mime, dur, w, h, wave, thumb; about a call: video, out, dur
  Map<String, dynamic>? media;

  /// the file itself, on the phone that sends it
  Uint8List? bytes;
  final String mime, ext;

  int get time => parseTime(at);
  String get path => _s(media?['path']);
  String get name => _s(media?['name']);
  double get dur => (media?['dur'] as num?)?.toDouble() ?? 0;
  factory ChatMsg.fromRow(Map r) => ChatMsg(
      id: _s(r['id']), thread: _s(r['thread'] ?? r['grp']), pet: _s(r['from_pet']), text: _s(r['body']), at: _s(r['created_at']), deleted: _b(r['deleted']), read: r['read_at'] != null,
      kind: r['kind'] == null ? 'text' : _s(r['kind']), media: r['media'] is Map ? Map<String, dynamic>.from(r['media'] as Map) : null);

  /// one line for the chat list, the bell and notifications
  String get line => deleted ? 'Устгасан мессеж' : lineOf(kind, text, media);
  static String lineOf(String kind, String text, Map? media) => switch (kind) {
        'image' => text.isEmpty ? 'Зураг' : text,
        'video' => text.isEmpty ? 'Бичлэг' : text,
        'voice' => 'Дуут мессеж',
        'file' => _s(media?['name']).isEmpty ? 'Файл' : _s(media?['name']),
        'call' => callLine(media),
        _ => text,
      };
  static String callLine(Map? m) {
    final what = m?['video'] == true ? 'Видео дуудлага' : 'Дуудлага';
    return switch (m?['out']) {
      'done' => '$what · ${durText((m?['dur'] as num?)?.toDouble() ?? 0)}',
      'declined' => '$what · Аваагүй',
      'busy' => '$what · Завгүй байсан',
      _ => 'Аваагүй ${what.toLowerCase()}',
    };
  }
}

/// "0:07", "12:30", "1:02:05"
String durText(double s) {
  final t = s.round(), h = t ~/ 3600, m = t % 3600 ~/ 60;
  return '${h > 0 ? '$h:' : ''}${h > 0 ? pad2(m) : m}:${pad2(t % 60)}';
}

/// a group I am in; [people] also holds pets that wrote here and have left ("gone")
class ChatGroup {
  ChatGroup({required this.id, required this.name, required this.myPet, required this.admin, required this.people});
  final String id, name, myPet;
  final bool admin;
  final List<({PetCard card, bool admin, bool gone, bool me})> people;
  List<({PetCard card, bool admin, bool gone, bool me})> get now => people.where((p) => !p.gone).toList();
  factory ChatGroup.fromRow(Map r) => ChatGroup(id: _s(r['id']), name: _s(r['name']), myPet: _s(r['my_pet']), admin: _b(r['admin']), people: [
        for (final p in (r['people'] as List? ?? []).whereType<Map>()) (card: PetCard.fromServer(p), admin: _b(p['admin']), gone: _b(p['gone']), me: _b(p['me'])),
      ]);
}

/// what somebody shares with their friends for 24 hours
class ChatStatus {
  ChatStatus(Map r)
      : id = _s(r['id']), mine = _b(r['mine']), who = _s(r['who']), kind = _s(r['kind']), text = _s(r['body']), time = parseTime(_s(r['created_at'])),
        media = r['media'] is Map ? Map<String, dynamic>.from(r['media'] as Map) : null, look = StatusLook.from(r['look']), seen = _b(r['seen']), views = [for (final v in (r['views'] as List? ?? [])) _s(v)],
        card = PetCard.fromServer({'id': r['pet'], 'name': r['pet_name'], 'kind': r['pet_kind'], 'photo_path': r['photo_path'], 'owner_name': r['owner_name']});
  final String id, who, kind, text;
  final bool mine;
  final int time;
  final Map<String, dynamic>? media;
  final StatusLook? look; // words placed on it
  final List<String> views;
  final PetCard card;
  bool seen;
}

/// the stars of a vet, a clinic or a shelter: the average, how many rated, my own (0 = none), and whether it is my own page
class PlaceScore {
  const PlaceScore({this.score = 0, this.votes = 0, this.mine = 0, this.own = false});
  final double score;
  final int votes, mine;
  final bool own;
  String get text => score.toStringAsFixed(1);
}

class Product {
  Product({required this.id, required this.n, this.d = '', required this.price, required this.pets, this.isNew = false, this.pack = 0, this.photo = '', this.art, this.featuredUntil = ''});
  final String id, n, d, photo, featuredUntil;
  final int price, pack;
  final List<String> pets;
  final bool isNew;
  final List<dynamic>? art;
  Map<String, dynamic> toJson() => {'id': id, 'name': n, 'description': d, 'price': price, 'pets': pets, 'new': isNew, 'pack_g': pack, 'photo': photo, 'art': art, 'featured_until': featuredUntil};
}

/// A notification in the bell.
class Note {
  Note({required this.id, required this.type, required this.t, required this.b, this.action = 'none', required this.time, this.read = false});
  final String id, type, t, b, action;
  final int time;
  bool read;
  Map<String, dynamic> toJson() => {'id': id, 'type': type, 't': t, 'b': b, 'action': action, 'time': time, 'read': read};
  factory Note.fromJson(Map j) => Note(id: _s(j['id']), type: _s(j['type']), t: _s(j['t']), b: _s(j['b']), action: _s(j['action']), time: (j['time'] as num?)?.toInt() ?? 0, read: _b(j['read']));
}

class AppUser {
  AppUser({this.id = '', required this.email, required this.name, this.phone = '', this.photo = '', this.avatarPath = '', this.avatarDirty = false, this.address = '', this.addrLat, this.addrLng});
  String id, email, name, phone, photo, avatarPath, address;
  bool avatarDirty;
  double? addrLat, addrLng;
  Map<String, dynamic> toJson() => {'id': id, 'email': email, 'name': name, 'phone': phone, 'photo': photo, 'avatarPath': avatarPath, 'avatarDirty': avatarDirty, 'address': address, 'addrLat': addrLat, 'addrLng': addrLng};
  factory AppUser.fromJson(Map j) => AppUser(
      id: _s(j['id']), email: _s(j['email']), name: _s(j['name']), phone: _s(j['phone']), photo: _s(j['photo']), avatarPath: _s(j['avatarPath']), avatarDirty: _b(j['avatarDirty']),
      address: _s(j['address']), addrLat: (j['addrLat'] as num?)?.toDouble(), addrLng: (j['addrLng'] as num?)?.toDouble());
}

/// The kinds of pet (built-in six plus any added in the admin panel).
class PetType {
  const PetType(this.k, this.n, {this.asset = '', this.url = ''});
  final String k, n, asset, url;
}

const builtinPets = [
  PetType('dog', 'Нохой', asset: 'assets/img/dog.png'),
  PetType('cat', 'Муур', asset: 'assets/img/cat2.webp'),
  PetType('bird', 'Шувуу', asset: 'assets/img/bird.webp'),
  PetType('fish', 'Загас', asset: 'assets/img/fish.webp'),
  PetType('rabbit', 'Туулай', asset: 'assets/img/rabbit.webp'),
  PetType('hamster', 'Шишүүхэй', asset: 'assets/img/hamster.png'),
];
const builtinFile = {'dog': 'dog.png', 'cat': 'cat2.webp', 'bird': 'bird.webp', 'fish': 'fish.webp', 'rabbit': 'rabbit.webp', 'hamster': 'hamster.png'};

class HType {
  const HType(this.n, this.i, this.c, this.bg, this.unit, this.m);
  final String n, i, unit, m;
  final int c, bg;
}

const ht = {
  'food': HType('Хооллолт', 'food', 0xFF070F36, 0xFFBEF0FF, 'гр', 'Хоол (гр)'),
  'walk': HType('Салхилуулалт', 'dogwalk', 0xFF070F36, 0xFF899DFE, 'мин', 'Алхалт (мин)'),
  'med': HType('Эм тариа', 'pill', 0xFF070F36, 0xB3BEF0FF, 'удаа', 'Эм (удаа)'),
  'vaccine': HType('Вакцин', 'syringe', 0xFF070F36, 0x66899DFE, 'удаа', 'Вакцин (удаа)'),
};
const hkeys = ['food', 'walk', 'med', 'vaccine'];

const orderStatus = {
  'new': ('Хүлээн авсан', 0xFF070F36),
  'paid': ('Төлөгдсөн', 0xFF070F36),
  'delivering': ('Хүргэлтэд гарсан', 0xFF070F36),
  'done': ('Хүргэгдсэн', 0xFF070F36),
  'cancelled': ('Цуцлагдсан', 0xFFC7361B),
};
const apStatus = {
  'requested': ('Хүлээгдэж буй', 0xFF070F36),
  'confirmed': ('Баталгаажсан', 0xFF070F36),
  'cancelled': ('Цуцлагдсан', 0xFFC7361B),
  'done': ('Болсон', 0xFF070F36),
};
const reqStatus = {
  'new': ('Хүсэлт илгээсэн', 0xFF070F36),
  'contacted': ('Холбогдож байна', 0xFF070F36),
  'approved': ('Зөвшөөрсөн', 0xFF070F36),
  'declined': ('Татгалзсан', 0xFFC7361B),
};
const payOpts = [
  ('cod', 'Хүргэлтээр төлөх', 'Бэлэн, карт эсвэл QPay-ээр хүргэлтийн үед'),
  ('transfer', 'Дансаар шилжүүлэх', 'Захиалгын дараа дансаар шилжүүлнэ'),
];
const noteLook = {
  'gift': ('gift', 0xFF070F36, 0xB3BEF0FF),
  'box': ('box', 0xFF070F36, 0xA6BEF0FF),
  'star': ('star', 0xFF070F36, 0xB3BEF0FF),
  'new': ('spark', 0xFF070F36, 0x59899DFE),
  'truck': ('truck', 0xFF070F36, 0xB3BEF0FF),
  'friend': ('heart', 0xFF070F36, 0x59899DFE),
  'chat': ('chat', 0xFF070F36, 0xB3BEF0FF),
  'mail': ('mail', 0xFF070F36, 0x59899DFE),
};
const tagId = 'qrtag';
const foodLead = 5;
