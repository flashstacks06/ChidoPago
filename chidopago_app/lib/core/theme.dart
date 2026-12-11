import 'package:flutter/material.dart';

/// Colores de los diseños (diseno/app), en claro y en oscuro.
///
/// [dark] lo fija la app antes de pintar (ver `ChidoPagoApp`); al cambiar el modo
/// del teléfono se reconstruye todo el árbol, así que los getters siempre están al día.
class C {
  static bool dark = false;
  static Color _p(int light, int dk) => Color(dark ? dk : light);

  static Color get text => _p(0xFF10212E, 0xFFE8EFF4);
  static Color get text2 => _p(0xFF4A5A67, 0xFFA3B4C1);
  static Color get border => _p(0xFFE3EAF0, 0xFF22343F);
  static Color get border2 => _p(0xFFD5DEE6, 0xFF30444F);
  static Color get divider => _p(0xFFEEF2F5, 0xFF1B2B36);
  static Color get bg => _p(0xFFF4F7FA, 0xFF0B151D);
  static Color get surface => _p(0xFFFFFFFF, 0xFF132330);
  static Color get gray => _p(0xFF8796A3, 0xFF7C8D9A);

  /// Azul de la marca: rellenos (botones, tarjeta de Hoy). Igual en claro y oscuro.
  static const accent = Color(0xFF0277BD);

  /// Azul para texto, íconos y vínculos: en oscuro es más claro para que contraste.
  static Color get link => _p(0xFF0277BD, 0xFF5BBCF2);
  static Color get accentSoft => _p(0xFFEAF4FB, 0xFF14313F);
  static Color get chartBar => _p(0xFFCFE6F6, 0xFF24475C);
  static Color get ok => _p(0xFF1B7F3B, 0xFF5BD07E);
  static Color get okBg => _p(0xFFE3F4E8, 0xFF12301F);
  static Color get warn => _p(0xFFA04A00, 0xFFF0A35C);
  static Color get warnBg => _p(0xFFFFF3E3, 0xFF2E2112);
  static Color get warnBorder => _p(0xFFF5C995, 0xFF5A4021);
}

/// Cifras del mismo ancho: los montos no se corren al cambiar.
const tabular = [FontFeature.tabularFigures()];

ThemeData buildTheme({bool dark = false}) {
  final previous = C.dark;
  C.dark = dark;
  try {
    return _theme(dark);
  } finally {
    C.dark = previous;
  }
}

ThemeData _theme(bool dark) {
  final base = dark ? ThemeData.dark() : ThemeData.light();
  final r14 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  OutlineInputBorder field(Color c, [double w = 1]) => OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c, width: w));
  const label = TextStyle(fontFamily: 'Inter', fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: -0.1);
  return ThemeData(
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
    fontFamily: 'Inter',
    scaffoldBackgroundColor: C.bg,
    canvasColor: C.surface,
    splashFactory: InkSparkle.splashFactory,
    colorScheme: ColorScheme.fromSeed(seedColor: C.accent, primary: dark ? C.link : C.accent, brightness: dark ? Brightness.dark : Brightness.light, surface: C.surface),
    textTheme: base.textTheme.apply(fontFamily: 'Inter', bodyColor: C.text, displayColor: C.text),
    // Botones: misma altura y radio en toda la app.
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        backgroundColor: C.accent,
        foregroundColor: Colors.white,
        disabledBackgroundColor: C.border,
        disabledForegroundColor: C.gray,
        textStyle: label,
        shape: r14,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 52),
        foregroundColor: C.text,
        disabledForegroundColor: C.gray,
        side: BorderSide(color: C.border2),
        textStyle: label,
        shape: r14,
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: C.link, textStyle: label.copyWith(fontSize: 14))),
    // Campos: rellenos, con el mismo borde que el login.
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: field(C.border2),
      enabledBorder: field(C.border2),
      focusedBorder: field(C.link, 2),
      errorBorder: field(C.warn),
      focusedErrorBorder: field(C.warn, 2),
      labelStyle: TextStyle(color: C.text2, fontWeight: FontWeight.w500),
      floatingLabelStyle: TextStyle(color: C.link, fontWeight: FontWeight.w600),
      hintStyle: TextStyle(color: C.gray),
      counterStyle: TextStyle(color: C.gray, fontSize: 11),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? const Color(0xFFE8EFF4) : const Color(0xFF10212E),
      contentTextStyle: TextStyle(fontFamily: 'Inter', fontSize: 14, fontWeight: FontWeight.w600, color: dark ? const Color(0xFF10212E) : Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: C.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      titleTextStyle: TextStyle(fontFamily: 'Inter', fontSize: 19, fontWeight: FontWeight.w800, color: C.text),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: C.surface,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: C.border2,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    switchTheme: SwitchThemeData(
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      thumbColor: WidgetStateProperty.resolveWith((s) => Colors.white),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.accent : C.border2),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: C.link, strokeCap: StrokeCap.round),
    dividerColor: C.border,
    dividerTheme: DividerThemeData(color: C.divider, thickness: 1, space: 1),
  );
}

/// Escala de texto: títulos de pantalla, de sección y etiquetas pequeñas.
class Txt {
  static TextStyle get title => TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -0.8, height: 1.1, color: C.text);
  static TextStyle get section => TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -0.2, color: C.text);
  static TextStyle get eyebrow => TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.9, color: C.text2);
  static TextStyle get body2 => TextStyle(fontSize: 13, color: C.text2, height: 1.35);
}
