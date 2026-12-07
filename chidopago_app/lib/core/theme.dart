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
  return ThemeData(
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
    fontFamily: 'Inter',
    scaffoldBackgroundColor: C.bg,
    canvasColor: C.surface,
    colorScheme: ColorScheme.fromSeed(seedColor: C.accent, primary: dark ? C.link : C.accent, brightness: dark ? Brightness.dark : Brightness.light, surface: C.surface),
    textTheme: base.textTheme.apply(fontFamily: 'Inter', bodyColor: C.text, displayColor: C.text),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: C.surface, surfaceTintColor: Colors.transparent),
    dividerColor: C.border,
  );
}
