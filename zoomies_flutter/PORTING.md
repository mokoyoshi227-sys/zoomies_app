# Zoomies → Flutter port

The Flutter app is a full rewrite of the web app (`../index.html`) on the same Supabase backend
(same tables, RPCs, storage buckets and realtime channels). Targets: Android and Web.

Toolchain: Flutter 3.50.1 at `C:\flutter` (Material is `package:material_ui`, Cupertino is `package:cupertino_ui`).

## Layout
- `lib/config.dart` – server URL/key, public app address, bank details
- `lib/theme.dart` – colours (CSS variables), fonts (Montserrat, Fredoka)
- `lib/icons.dart` – the web app's SVG line icons (`Ico`)
- `lib/art.dart` – peeking dog/cat, product drawings, paw mark
- `lib/util.dart` – dates, money, phone, distances
- `lib/models.dart` – Pet, HealthLog, Memo, Product, Note, AppUser, status tables
- `lib/store.dart` – app state + offline-first sync (pets, logs, memos, friends, orders, services, realtime)
- `lib/widgets/common.dart` – toast, sheets, buttons, swipe button, fields, wheels, pictures
- `lib/platform/` – web vs phone differences (link hash, file save)
- `lib/screens/` – one file per screen / area

## Status
| Area | Done |
|---|---|
| Foundation (config, theme, icons, models, store) | ✅ |
| Splash, welcome, sign up, log in, pet picker | ✅ |
| Home: pet card, photo viewer, health log, food, memos, friends, recs | ✅ |
| Shop: grid, product, search, categories, cart, checkout, done | ✅ |
| Vets: clinics, vets, booking, appointments | ✅ |
| QR collars, finder page | ✅ |
| Adoption, shelters | ✅ |
| Profile, notifications, privacy, delete account | ✅ |
| Maps (address picker, place map, directions) | ✅ |
| Share card / tag image | ✅ |

`flutter analyze`: no issues. `flutter build web --release`: builds. Checked in the browser: welcome, log in,
home, shop, QR, vets (clinic sheet), adoption. Not yet tried by hand: booking, checkout, finder page,
delete account (they write to the live database).

## Build
- Web: `flutter build web --release` → `build/web` (local preview: `.claude/launch.json` entry `zoomies-flutter`, port 5700)
- Android: needs the Android SDK + Java (not installed yet), then `flutter build apk --release`
- GitHub Pages still serves the old web app; switching it to `build/web` is a separate, deliberate step.

Not ported: Web Push (needs FCM on Android); the old self-contained `#pet=` link.
