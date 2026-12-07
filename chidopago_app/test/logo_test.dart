import 'dart:typed_data';
import 'package:chidopago_app/core/logo.dart';
import 'package:chidopago_app/data/models.dart';
import 'package:chidopago_app/features/tech/display_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

bool bit(Uint8List b, int x, int y) => b[y * 6 + (x >> 3)] & (0x80 >> (x & 7)) != 0;

/// Cuadro negro de 100x100 sobre fondo blanco de 200x100 (apaisado).
img.Image sample() {
  final i = img.Image(width: 200, height: 100)..clear(img.ColorRgb8(255, 255, 255));
  img.fillRect(i, x1: 50, y1: 0, x2: 149, y2: 99, color: img.ColorRgb8(0, 0, 0));
  return i;
}

void main() {
  darkTests();
  test('el logo mide 288 bytes y conserva la forma, centrada y sin deformar', () {
    final b = logoToBits(sample());
    expect(b.length, logoBytes);
    // 200x100 -> 48x24, centrado: el cuadro negro ocupa x 12..35 y las filas 12..35 del lienzo.
    expect(bit(b, 24, 24), isTrue); // centro: negro
    expect(bit(b, 2, 24), isFalse); // a la izquierda: blanco
    expect(bit(b, 24, 2), isFalse); // arriba (fuera de la franja de 24 px): blanco de relleno
  });

  test('invertir cambia negro por blanco', () {
    final b = logoToBits(sample(), invert: true);
    expect(bit(b, 24, 24), isFalse);
    expect(bit(b, 2, 2), isTrue);
  });

  test('lo transparente cuenta como blanco, no como negro', () {
    final i = img.Image(width: 20, height: 20, numChannels: 4); // todo transparente
    expect(logoToBits(i).every((x) => x == 0), isTrue);
  });

  test('base64 de ida y vuelta, y se rechaza lo que no mide 288 bytes', () {
    final b = logoToBits(sample());
    expect(logoFromBase64(logoToBase64(b)), b);
    expect(logoFromBase64(null), isNull);
    expect(logoFromBase64(''), isNull);
    expect(logoFromBase64('AAAA'), isNull); // 3 bytes
    expect(logoFromBase64('no es base64!!'), isNull);
  });

  test('DisplaySettings viaja como JSON del backend', () {
    final b = logoToBits(sample());
    final s = DisplaySettings(logo: b, accent: 0x1B7F3B, tagline: ' Agua purificada ');
    final j = s.toJson();
    expect(j['accent'], '#1B7F3B');
    expect(j['tagline'], 'Agua purificada');
    expect(DisplaySettings.fromJson(j), s);
    expect(const DisplaySettings().toJson(), {'logo': null, 'accent': '#0277BD', 'tagline': null, 'darkAuto': false, 'darkFrom': 20, 'darkTo': 6});
  });

  testWidgets('el editor: sube un logo, elige color, escribe subtítulo y lo envía', (t) async {
    t.view.physicalSize = const Size(390 * 2, 1400 * 2);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final sent = <DisplaySettings>[];
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: DisplayEditor(
            initial: const DisplaySettings(),
            name: 'Purificadora Chida',
            pick: () async => sample(),
            save: (s) async {
              sent.add(s);
              return s;
            },
          ),
        ),
      ),
    ));
    // Sin cambios no hay nada que enviar.
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Enviar pantalla al módulo')).onPressed, isNull);

    await t.tap(find.text('Subir mi logo'));
    await t.pumpAndSettle();
    expect(find.text('Invertir (logo claro sobre fondo oscuro)'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Color #1B7F3B'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Agua purificada');
    await t.pumpAndSettle();
    await t.tap(find.text('Enviar pantalla al módulo'));
    await t.pumpAndSettle();

    expect(sent, hasLength(1));
    expect(sent.single.logo, isNotNull);
    expect(sent.single.logo!.length, logoBytes);
    expect(sent.single.accent, 0x1B7F3B);
    expect(sent.single.tagline, 'Agua purificada');
    expect(find.text('Enviado al módulo'), findsOneWidget);

    // "Genérico" quita el logo propio.
    await t.tap(find.text('Genérico'));
    await t.pumpAndSettle();
    await t.tap(find.text('Enviar pantalla al módulo'));
    await t.pumpAndSettle();
    expect(sent.last.logo, isNull);
  });

  testWidgets('si la imagen no se puede leer se avisa y no se pierde lo que había', (t) async {
    t.view.physicalSize = const Size(390 * 2, 1400 * 2);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: DisplayEditor(initial: const DisplaySettings(), name: 'X', pick: () async => throw 'No se pudo leer esa imagen. Prueba con un PNG o JPG.', save: (s) async => s),
        ),
      ),
    ));
    await t.tap(find.text('Subir mi logo'));
    await t.pumpAndSettle();
    expect(find.textContaining('No se pudo leer esa imagen'), findsOneWidget);
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Enviar pantalla al módulo')).onPressed, isNull);
  });
}

void darkTests() {
  testWidgets('el interruptor de modo oscuro se queda activo, muestra el horario y se envía', (t) async {
    t.view.physicalSize = const Size(390 * 2, 1800 * 2);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final sent = <DisplaySettings>[];
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: DisplayEditor(initial: const DisplaySettings(), name: 'X', pick: () async => null, save: (s) async { sent.add(s); return s; }),
        ),
      ),
    ));
    final sw = find.widgetWithText(Row, 'Modo oscuro automático');
    await t.tap(find.descendant(of: sw, matching: find.byType(Switch)));
    await t.pumpAndSettle();
    expect(t.widget<Switch>(find.descendant(of: sw, matching: find.byType(Switch))).value, true);
    expect(find.text('Desde'), findsWidgets);
    await t.tap(find.text('Enviar pantalla al módulo'));
    await t.pumpAndSettle();
    expect(sent.single.darkAuto, true);
    expect(t.widget<Switch>(find.descendant(of: sw, matching: find.byType(Switch))).value, true);
  });

  test('modo oscuro viaja en el JSON', () {
    const s = DisplaySettings(darkAuto: true, darkFrom: 21, darkTo: 5);
    final j = s.toJson();
    expect([j['darkAuto'], j['darkFrom'], j['darkTo']], [true, 21, 5]);
    expect(DisplaySettings.fromJson(j), s);
    expect(DisplaySettings.fromJson({'accent': '#0277BD'}).darkAuto, false); // servidor viejo
  });
}
