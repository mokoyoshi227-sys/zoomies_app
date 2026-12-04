import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

/// The Zoomies palette (same values as the CSS variables of the web app).
class Z {
  static const forest = Color(0xFF0A3A0E);
  static const pine = Color(0xFF0F4C17);
  static const mint = Color(0xFFE7F7E3);
  static const leaf = Color(0xFFA8E09E);
  static const leafSoft = Color(0xFFCDEFC6);
  static const orange = Color(0xFFF26B12);
  static const orangeDeep = Color(0xFFD9560A);
  static const card = Colors.white;
  static const ink = Color(0xFF0E2E12);
  static const muted = Color(0xFF4F6E52);
  static const danger = Color(0xFFC7361B);
  static const welcome = Color(0xFFE3A21A);

  static const ease = Cubic(.22, 1, .36, 1);
  static const spring = Cubic(.34, 1.56, .64, 1);

  static TextStyle ui({double size = 14, FontWeight weight = FontWeight.w500, Color color = ink, double? height, double? spacing}) =>
      GoogleFonts.montserrat(fontSize: size, fontWeight: weight, color: color, height: height, letterSpacing: spacing);

  static TextStyle logo({double size = 20, FontWeight weight = FontWeight.w700, Color color = pine, double? height}) =>
      GoogleFonts.fredoka(fontSize: size, fontWeight: weight, color: color, height: height);

  static TextStyle h({double size = 19, Color color = pine}) => ui(size: size, weight: FontWeight.w600, color: color, spacing: -.3);

  static TextStyle lbl() => ui(size: 12, weight: FontWeight.w800, color: muted, spacing: .7);

  static List<BoxShadow> soft([double a = .06]) => [BoxShadow(color: pine.withValues(alpha: a), blurRadius: 16, offset: const Offset(0, 6))];

  static ThemeData theme() {
    final base = ThemeData(useMaterial3: true, colorScheme: ColorScheme.fromSeed(seedColor: pine, primary: pine, secondary: orange, surface: mint));
    return base.copyWith(
      scaffoldBackgroundColor: mint,
      textTheme: GoogleFonts.montserratTextTheme(base.textTheme).apply(bodyColor: ink, displayColor: ink),
      splashFactory: InkSparkle.splashFactory,
      textSelectionTheme: const TextSelectionThemeData(cursorColor: pine, selectionHandleColor: pine),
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
