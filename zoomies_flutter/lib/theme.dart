import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

/// The Zoomies palette: sky blue, navy and periwinkle on white, or on deep navy in dark mode.
/// The colours that change with the mode are getters; [lime] (now sky blue), periwinkle and [navy] never change.
/// The older names stay as aliases, so every screen picks up the new colours.
class Z {
  /// dark mode: set from the saved choice at start, flipped by the moon / sun button
  static bool dark = false;

  static const lime = Color(0xFFBEF0FF);
  static const navy = Color(0xFF070F36); // always navy: text and marks on sky blue or periwinkle
  static const blue = Color(0xFF899DFE);
  static const _light = Color(0xFFEEF1FF); // the "ink" of dark mode

  /// the main ink: navy on light pages, near-white on dark ones (also the fill of selected chips and pills)
  static Color get pine => dark ? _light : navy;
  static Color get forest => pine;
  static Color get ink => pine;
  static Color get orangeDeep => pine;

  /// text and marks that sit on a [pine] fill
  static Color get onPine => dark ? navy : Colors.white;
  static Color get cream => onPine;

  /// page and sheet background; boxes on it are [card]
  static Color get mint => dark ? const Color(0xFF0A0F26) : const Color(0xFFF5F5F7);
  static Color get card => dark ? const Color(0xFF161D3E) : Colors.white;
  static Color get line => dark ? const Color(0x1FFFFFFF) : const Color(0x14070F36); // hairline borders
  static Color get muted => dark ? const Color(0xA6EEF1FF) : const Color(0xA6070F36);
  static Color get limeSoft => dark ? const Color(0xFF282D47) : const Color(0xFFDDF7FF); // pastel tiles
  static Color get blueSoft => dark ? const Color(0xFF1F2752) : const Color(0xFFE5E9FF);

  /// the bottom bar: white, or in dark mode a little lighter than the page and its boxes, so it still stands out
  static Color get bar => dark ? const Color(0xFF1D2549) : Colors.white;

  /// chats and calls: the violet of their design, one step lighter for the other side's bubbles, and as an ink on the page
  static Color get chat => dark ? const Color(0xFF29245F) : const Color(0xFF564CD6);
  static Color get chatSoft => dark ? const Color(0xFF3E3889) : const Color(0xFF6E64E8);
  static Color get chatInk => dark ? const Color(0xFFA9A2FF) : const Color(0xFF564CD6);
  static const chatFill = Color(0xFF564CD6);
  static const online = Color(0xFF3DDC5B);

  static const leaf = lime;
  static const leafSoft = Color(0xB3BEF0FF);

  /// a see-through sky blue or periwinkle tile tint; on dark pages it would turn muddy, so it becomes a solid soft tile there
  static Color tint(Color c) => !dark || c.a >= 1 ? c : (c.g > .8 ? limeSoft : blueSoft);
  static const orange = blue;
  static const accentSoft = Color(0x33899DFE);
  static const danger = Color(0xFFC7361B);
  static Color get dangerInk => dark ? const Color(0xFFFF8E78) : danger; // as small text: readable on dark pages too

  static const ease = Cubic(.22, 1, .36, 1);
  static const spring = Cubic(.34, 1.56, .64, 1);

  static TextStyle ui({double size = 14, FontWeight weight = FontWeight.w500, Color? color, double? height, double? spacing}) =>
      GoogleFonts.manrope(fontSize: size, fontWeight: weight, color: color ?? ink, height: height, letterSpacing: spacing);

  static TextStyle logo({double size = 20, FontWeight weight = FontWeight.w700, Color? color, double? height}) =>
      GoogleFonts.fredoka(fontSize: size, fontWeight: weight, color: color ?? pine, height: height);

  static TextStyle h({double size = 20, Color? color}) => ui(size: size, weight: FontWeight.w800, color: color ?? pine, spacing: -.5);

  static TextStyle lbl() => ui(size: 12, weight: FontWeight.w800, color: muted, spacing: .7);

  /// a soft drop shadow: navy on light pages, black (a little stronger) on dark ones
  static Color shade(double a) => dark ? Colors.black.withValues(alpha: (a * 3).clamp(0, 1)) : navy.withValues(alpha: a);
  static List<BoxShadow> soft([double a = .06]) => [BoxShadow(color: shade(a), blurRadius: 16, offset: const Offset(0, 6))];

  static ThemeData theme() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: dark ? Brightness.dark : Brightness.light,
      colorScheme: ColorScheme.fromSeed(seedColor: navy, brightness: dark ? Brightness.dark : Brightness.light, primary: pine, onPrimary: onPine, secondary: orange, surface: mint, onSurface: ink),
    );
    return base.copyWith(
      scaffoldBackgroundColor: mint,
      textTheme: GoogleFonts.manropeTextTheme(base.textTheme).apply(bodyColor: ink, displayColor: ink),
      splashFactory: InkSparkle.splashFactory,
      textSelectionTheme: TextSelectionThemeData(cursorColor: pine, selectionHandleColor: pine),
    );
  }
}

Color hexColor(String s) {
  var h = s.replaceAll('#', '');
  if (h.length == 3) h = h.split('').map((c) => c + c).join();
  if (h.length == 6) h = 'FF$h';
  return Color(int.tryParse(h, radix: 16) ?? 0xFF000000);
}

String colorHex(Color c) {
  int ch(double v) => (v * 255).round().clamp(0, 255);
  return '#${[ch(c.r), ch(c.g), ch(c.b)].map((v) => v.toRadixString(16).padLeft(2, '0')).join()}';
}
