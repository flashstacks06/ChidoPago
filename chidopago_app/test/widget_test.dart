import 'package:chidopago_app/app.dart';
import 'package:chidopago_app/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'fakes.dart';

AppState newState() => AppState(repo: FakeRepo(), tokens: MemoryTokens());

void main() {
  testWidgets('sin sesión muestra Login; entrar lleva a Inicio y a Pagos', (tester) async {
    tester.view.physicalSize = const Size(390 * 2, 1100 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChidoPagoApp(state: newState()));
    await tester.pumpAndSettle();
    expect(find.text('Entrar'), findsWidgets);

    await tester.enterText(find.byType(TextField).first, 'lupita@correo.com');
    await tester.enterText(find.byType(TextField).last, 'contrasena1');
    await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
    await tester.pumpAndSettle();
    expect(find.text('Cobrado hoy'), findsOneWidget);
    expect(find.text('1 de 2 en línea'), findsOneWidget);
    expect(find.textContaining('Sin conexión'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('nav-Pagos')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Folio #1240'), findsOneWidget);

    await tester.tap(find.text('Por resolver'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Folio #1240'), findsNothing);
    expect(find.textContaining('Folio #1238'), findsOneWidget);
  });

  testWidgets('con sesión guardada abre Inicio; Salir regresa a Login', (tester) async {
    final tokens = MemoryTokens()..value = 'tok';
    final state = AppState(repo: FakeRepo(), tokens: tokens);
    await state.init();
    tester.view.physicalSize = const Size(390 * 2, 1100 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChidoPagoApp(state: state));
    await tester.pumpAndSettle();
    expect(find.text('Cobrado hoy'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('nav-Cuenta')));
    await tester.pumpAndSettle();
    expect(find.text('CP-48213'), findsOneWidget);
    await tester.tap(find.text('Salir'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Entrar'), findsOneWidget);
    expect(tokens.value, isNull);
  });

  testWidgets('Módulo muestra el QR fijo y permite abrirlo', (tester) async {
    final state = AppState(repo: FakeRepo(), tokens: MemoryTokens()..value = 'tok');
    await state.init();
    await tester.pumpWidget(ChidoPagoApp(state: state));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sucursal Centro'));
    await tester.pumpAndSettle();
    expect(find.text('QR fijo de CoDi'), findsOneWidget);
    await tester.tap(find.text('Ver en grande'));
    await tester.pumpAndSettle();
    expect(find.text('Escanéalo con la app de tu banco (CoDi)'), findsOneWidget);
  });

  testWidgets('el dueño nombra la ubicación y cambia la pantalla de su módulo', (t) async {
    t.view.physicalSize = const Size(390 * 2, 2400 * 2);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final repo = FakeRepo();
    final state = AppState(repo: repo, tokens: MemoryTokens()..value = 'tok');
    await state.init();
    await t.pumpWidget(ChidoPagoApp(state: state));
    await t.pumpAndSettle();
    await t.tap(find.text('Sucursal Centro').first);
    await t.pumpAndSettle();

    await t.tap(find.text('Ubicación'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Nombre de la ubicación'), 'Junto a la tienda');
    await t.pumpAndSettle();
    await t.tap(find.text('Guardar ubicación'));
    await t.pumpAndSettle();
    expect(repo.locations, [('centro', 'Junto a la tienda')]);

    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();
    await t.tap(find.text('Pantalla del módulo'));
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('Color #1B7F3B'));
    await t.pumpAndSettle();
    await t.tap(find.text('Enviar pantalla al módulo'));
    await t.pumpAndSettle();
    expect(repo.myDisplays.single.$1, 'centro');
    expect(repo.myDisplays.single.$2.accent, 0x1B7F3B);
  });
}
