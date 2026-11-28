import 'package:material_ui/material_ui.dart';

/// Tokens do Quita Mobile Design Kit (04-especificacao/tokens.json). Fonte única de cores, tamanhos e espaços.
abstract final class QColors {
  static const background = Color(0xFF03110D);
  static const surface = Color(0xFF081E17);
  static const surfaceRaised = Color(0xFF103226);
  static const stroke = Color(0xFF21543F);
  static const primary = Color(0xFF00C875);
  static const primaryDark = Color(0xFF00854F);
  static const accent = Color(0xFFB7F52C);
  static const text = Color(0xFFF5FAF7);
  static const textMuted = Color(0xFFABC0B6);
  static const gold = Color(0xFFFFCA46);
  static const error = Color(0xFFFF6864);
  static const warning = Color(0xFFFFAD42);
  static const info = Color(0xFF5BA8FF);
  static const purple = Color(0xFF9D6AFF);
  static const lightBackground = Color(0xFFF3F8F4);
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightText = Color(0xFF10291E);
  static const lightAccent = Color(0xFF006B40);
  // derivados para o tema claro (contraste AA conferido em test/contrast_test.dart)
  static const lightMuted = Color(0xFF4C6658);
  static const lightRaised = Color(0xFFE4EFE8);
  static const lightStroke = Color(0xFFD5E3DA);
  static const heroA = Color(0xFF0F4A33);
  static const heroB = Color(0xFF062118);
}

abstract final class QSize {
  static const displayMoney = 34.0, title = 28.0, section = 18.0, body = 14.0, caption = 12.0, nav = 11.0;
  static const s4 = 4.0, s8 = 8.0, s12 = 12.0, s16 = 16.0, s20 = 20.0, s24 = 24.0, s32 = 32.0, s40 = 40.0;
  static const radiusCard = 20.0, radiusButton = 16.0, radiusChip = 24.0, radiusIcon = 14.0;
  static const pagePadding = 16.0, minTouch = 48.0, navHeight = 72.0, cardGap = 12.0;
}

abstract final class QMotion {
  static const fast = Duration(milliseconds: 150), normal = Duration(milliseconds: 250), chart = Duration(milliseconds: 500);
}

/// Cores semânticas dependentes do tema, acessadas por `context.q`.
class QPalette extends ThemeExtension<QPalette> {
  final Color bg, surface, raised, stroke, text, muted, accentInk, okInk, okBg, warnInk, warnBg, dangerInk, dangerBg, ring, ctaBg, ctaInk;
  const QPalette({required this.bg, required this.surface, required this.raised, required this.stroke, required this.text, required this.muted, required this.accentInk, required this.okInk, required this.okBg, required this.warnInk, required this.warnBg, required this.dangerInk, required this.dangerBg, required this.ring, required this.ctaBg, required this.ctaInk});

  static const dark = QPalette(
      bg: QColors.background, surface: QColors.surface, raised: QColors.surfaceRaised, stroke: QColors.stroke, text: QColors.text, muted: QColors.textMuted, accentInk: QColors.accent,
      okInk: Color(0xFF7CF0B5), okBg: Color(0xFF0B3524), warnInk: QColors.gold, warnBg: Color(0xFF3A2A0C), dangerInk: Color(0xFFFF8E8A), dangerBg: Color(0xFF3B1515),
      ring: QColors.accent, ctaBg: QColors.accent, ctaInk: QColors.background);
  static const light = QPalette(
      bg: QColors.lightBackground, surface: QColors.lightSurface, raised: QColors.lightRaised, stroke: QColors.lightStroke, text: QColors.lightText, muted: QColors.lightMuted, accentInk: QColors.lightAccent,
      okInk: Color(0xFF00593A), okBg: Color(0xFFDDF4E7), warnInk: Color(0xFF7A4A00), warnBg: Color(0xFFFFF1DC), dangerInk: Color(0xFFA3231F), dangerBg: Color(0xFFFDE7E6),
      ring: QColors.primary, ctaBg: QColors.lightAccent, ctaInk: Colors.white);

  @override
  QPalette copyWith() => this;
  @override
  QPalette lerp(ThemeExtension<QPalette>? other, double t) => t < .5 ? this : (other as QPalette? ?? this);
}

extension QContext on BuildContext {
  QPalette get q => Theme.of(this).extension<QPalette>()!;
  TextTheme get t => Theme.of(this).textTheme;
}

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final p = dark ? QPalette.dark : QPalette.light;
  final scheme = ColorScheme(
    brightness: b,
    primary: dark ? QColors.accent : QColors.lightAccent,
    onPrimary: dark ? QColors.background : Colors.white,
    secondary: QColors.primary,
    onSecondary: QColors.background,
    error: p.dangerInk,
    onError: dark ? QColors.background : Colors.white,
    surface: p.surface,
    onSurface: p.text,
    surfaceContainerHighest: p.raised,
    outline: p.stroke,
  );
  const f = 'PlusJakartaSans';
  const tab = [FontFeature.tabularFigures()];
  TextStyle s(double size, FontWeight w, [Color? c, double h = 1.3]) => TextStyle(fontFamily: f, fontSize: size, fontWeight: w, color: c ?? p.text, height: h, fontFeatures: tab);
  return ThemeData(
    useMaterial3: true,
    brightness: b,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.bg,
    fontFamily: f,
    extensions: [p],
    textTheme: TextTheme(
      displaySmall: s(QSize.displayMoney, FontWeight.w800, null, 1.1),
      headlineMedium: s(QSize.title, FontWeight.w800, null, 1.15),
      titleLarge: s(22, FontWeight.w800),
      titleMedium: s(QSize.section, FontWeight.w700),
      titleSmall: s(16, FontWeight.w700),
      bodyLarge: s(16, FontWeight.w500, p.text, 1.45),
      bodyMedium: s(QSize.body, FontWeight.w500, p.muted, 1.45),
      bodySmall: s(QSize.caption, FontWeight.w500, p.muted, 1.4),
      labelLarge: s(15, FontWeight.w700),
      labelMedium: s(13, FontWeight.w600, p.muted),
    ),
    dividerTheme: DividerThemeData(color: p.stroke, thickness: 1, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? QColors.surface : Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.stroke)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.stroke)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: scheme.primary, width: 2)),
      labelStyle: TextStyle(fontFamily: f, color: p.muted, fontWeight: FontWeight.w600),
      helperStyle: TextStyle(fontFamily: f, color: p.muted, fontSize: 12),
      helperMaxLines: 3,
      errorMaxLines: 3,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(QSize.minTouch),
        backgroundColor: p.ctaBg,
        foregroundColor: p.ctaInk,
        textStyle: const TextStyle(fontFamily: f, fontWeight: FontWeight.w800, fontSize: 15),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(QSize.radiusButton)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(QSize.minTouch),
        foregroundColor: p.text,
        side: BorderSide(color: p.stroke),
        textStyle: const TextStyle(fontFamily: f, fontWeight: FontWeight.w700, fontSize: 15),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(QSize.radiusButton)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: const Size(QSize.minTouch, QSize.minTouch), foregroundColor: p.accentInk, textStyle: const TextStyle(fontFamily: f, fontWeight: FontWeight.w700, fontSize: 15)),
    ),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: p.surface, showDragHandle: true, shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24)))),
    dialogTheme: DialogThemeData(backgroundColor: p.surface, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24))),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: QColors.surfaceRaised, contentTextStyle: const TextStyle(fontFamily: f, color: QColors.text, fontSize: 14), actionTextColor: QColors.accent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
  );
}
