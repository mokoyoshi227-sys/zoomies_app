// Server and public addresses. The publishable key is meant to be public: the database rules guard the data.
const sbUrl = 'https://wwmwubwphslhjlstdgcn.supabase.co';
const sbKey = 'sb_publishable_JMYBtktz0O-tLJpoYH-mQQ_dgDtACaL';

// collar QR codes and friend links always carry the public address, so a printed collar never points elsewhere
const publicApp = 'https://mokoyoshi227-sys.github.io/zoomies_app/';

String photoUrl(String path) => '$sbUrl/storage/v1/object/public/pet-photos/$path';
String avatarUrl(String path) => '$sbUrl/storage/v1/object/public/avatars/$path';

/// the start screen photo set in the admin panel ("Эхлэл дэлгэц"); nothing is there until one is saved
const welcomePicUrl = '$sbUrl/storage/v1/object/public/catalog/start/welcome.jpg';

String tagUrl(String code) => '$publicApp#t=$code';
String friendUrl(String code) => '$publicApp#p=$code';

/// the public half of the keys that sign notifications; the private half is only in Supabase (supabase/README.md, "Push")
const pushKey = 'BIrbUj-AdredeQqO79AXIgKo3eN0SAS0tz67uhKsnCQvzFRX4JYPwg6ZFaJNTndzSz434IwVnuypHpj2rGbuwGo';

// where bank transfers go. "copy" is what a banking app wants pasted: no MN, no spaces
const bankAccount = 'MN22 0005 00 5419091432';
const bankCopy = '220005005419091432';
const bankHolder = 'Батмөнх Молор';

const ubCenter = (47.9184, 106.9177);

/// a photo path from the catalog: server and data: URLs stay, a bare path ("photos/…") lives on the public web app
String webUrl(String p) => p.isEmpty || p.startsWith('http') || p.startsWith('data:') ? p : publicApp + p.replaceFirst(RegExp(r'^\./|^/'), '');

/// the pet-care game: the button on the home page stays, and says "soon" until this is true
const gameOpen = false;
