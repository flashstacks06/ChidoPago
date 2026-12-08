import 'package:chidopago_app/app.dart';
import 'package:chidopago_app/data/tech_link.dart';
import 'package:chidopago_app/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'fakes.dart';

/// Sin Bluetooth real: estas pruebas son del camino por internet.
class _NoBle implements TechLink {
  @override
  Stream<List<TechModule>> scan() => const Stream.empty();
  @override
  Future<void> stopScan() async {}
  @override
  Future<TechSession> connect(TechModule m) => throw TechException('sin Bluetooth en pruebas');
}

Future<(FakeRepo, AppState)> openAs(WidgetTester t, {required bool tech}) async {
  t.view.physicalSize = const Size(390 * 2, 1100 * 2); // alta: con el encabezado de la persona la lista queda más abajo
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  final repo = FakeRepo()..isTech = tech;
  final state = AppState(repo: repo, tokens: MemoryTokens()..value = 'tok');
  await state.init();
  await t.pumpWidget(ChidoPagoApp(state: state, techLink: _NoBle()));
  await t.pumpAndSettle();
  return (repo, state);
}

void main() {
  testWidgets('un técnico con sesión llega a su inicio (Módulos cerca + red), no al del dueño', (t) async {
    await openAs(t, tech: true);
    expect(find.text('Módulos cerca'), findsOneWidget);
    expect(find.text('Módulos de la red'), findsOneWidget);
    expect(find.text('Purificadora Chida'), findsOneWidget);
    await t.scrollUntilVisible(find.textContaining('cp-0002 · CP-51907 · sin conexión'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.textContaining('cp-0002 · CP-51907 · sin conexión'), findsOneWidget);
    expect(find.text('Cobrado con CoDi'), findsNothing); // pantalla del dueño
    expect(find.byKey(const ValueKey('nav-Pagos')), findsNothing);
  });

  testWidgets('el buscador encuentra por número de módulo y por número de negocio', (t) async {
    await openAs(t, tech: true);
    await t.enterText(find.byType(TextField), 'CP-51907');
    await t.pumpAndSettle();
    expect(find.text('Sucursal Lomas'), findsOneWidget);
    expect(find.text('Purificadora Chida'), findsNothing);
    await t.enterText(find.byType(TextField), 'cp-0001');
    await t.pumpAndSettle();
    expect(find.text('Purificadora Chida'), findsOneWidget);
    expect(find.text('Sucursal Lomas'), findsNothing);
    await t.enterText(find.byType(TextField), 'zzz');
    await t.pumpAndSettle();
    expect(find.text('No hay módulos con ese número.'), findsOneWidget);
  });

  testWidgets('el Login ya no ofrece "Soy técnico": los técnicos entran con su cuenta', (t) async {
    t.view.physicalSize = const Size(390 * 2, 844 * 2);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(ChidoPagoApp(state: AppState(repo: FakeRepo(), tokens: MemoryTokens()), techLink: _NoBle()));
    await t.pumpAndSettle();
    expect(find.text('Soy técnico'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Entrar'), findsOneWidget);
  });

  testWidgets('un dueño no ve las pantallas de técnico', (t) async {
    await openAs(t, tech: false);
    expect(find.text('Cobrado con CoDi'), findsOneWidget);
    expect(find.text('Módulos cerca'), findsNothing);
  });

  testWidgets('cobro de prueba: elige el monto y lo manda al módulo', (t) async {
    final (repo, _) = await openAs(t, tech: true);
    await t.tap(find.text('Purificadora Chida'));
    await t.pumpAndSettle();
    expect(find.text('Cobro de prueba'), findsOneWidget);

    await t.tap(find.text('\$10'));
    await t.pumpAndSettle();
    await t.tap(find.text('Enviar cobro de \$10'));
    await t.pumpAndSettle();
    expect(repo.testCharges, [('cp-0001', 10)]);
    expect(find.textContaining('folio 1301'), findsOneWidget);
  });

  testWidgets('monedero a distancia: cambia NC y ancho, y se envía por internet', (t) async {
    final (repo, _) = await openAs(t, tech: true);
    await t.tap(find.text('Purificadora Chida'));
    await t.pumpAndSettle();

    await t.scrollUntilVisible(find.text('Enviar al módulo'), 200, scrollable: find.byType(Scrollable).first);
    await t.tap(find.text('NC · cerrado'));
    await t.pumpAndSettle();
    await t.drag(find.byType(Slider), const Offset(60, 0));
    await t.pumpAndSettle();
    await t.tap(find.text('Enviar al módulo'));
    await t.pumpAndSettle();
    expect(repo.coinSets, hasLength(1));
    expect(repo.coinSets.single.$1, 'cp-0001');
    expect(repo.coinSets.single.$2.nc, isTrue);
    expect(repo.coinSets.single.$2.onMs, greaterThan(50));
    expect(find.text('Enviado al módulo'), findsOneWidget);
  });

  Future<void> tapSubmit(WidgetTester t) async {
    await t.ensureVisible(find.text('Dar de alta'));
    await t.pumpAndSettle();
    await t.tap(find.text('Dar de alta'));
    await t.pumpAndSettle();
  }

  Future<void> openNewModuleForm(WidgetTester t) async {
    await t.scrollUntilVisible(find.text('Dar de alta un módulo nuevo'), 200, scrollable: find.byType(Scrollable).first);
    await t.tap(find.text('Dar de alta un módulo nuevo'));
    await t.pumpAndSettle();
    expect(find.text('Módulo nuevo'), findsOneWidget);
  }

  testWidgets('alta de módulo: valida, pide confirmar el QR, crea y abre el módulo nuevo', (t) async {
    final (repo, _) = await openAs(t, tech: true);
    await openNewModuleForm(t);

    // Con datos mal escritos no llama al servidor.
    await t.enterText(find.byType(TextField).at(0), 'CP 2');
    await t.enterText(find.byType(TextField).at(1), 'Agua Cristal');
    await tapSubmit(t);
    await t.pumpAndSettle();
    expect(find.textContaining('minúsculas, números y guiones'), findsOneWidget);
    expect(repo.created, isEmpty);

    await t.enterText(find.byType(TextField).at(0), 'cp-0050');
    await t.enterText(find.byType(TextField).at(2), 'cp-51907'); // se normaliza a mayúsculas
    await t.enterText(find.byType(TextField).at(3), '5');
    await t.enterText(find.byType(TextField).at(4), '100');
    await tapSubmit(t);
    await t.pumpAndSettle();
    // El QR de pey no se puede borrar: primero se confirma.
    expect(find.text('¿Crear el módulo?'), findsOneWidget);
    expect(find.textContaining('Agua Cristal'), findsWidgets);
    await t.tap(find.text('Revisar'));
    await t.pumpAndSettle();
    expect(repo.created, isEmpty);

    await tapSubmit(t);
    await t.pumpAndSettle();
    await t.tap(find.text('Crear'));
    await t.pumpAndSettle();
    expect(repo.created, [
      {'id': 'cp-0050', 'name': 'Agua Cristal', 'business': 'CP-51907', 'min': 5, 'max': 100}
    ]);
    // Cae en la pantalla del módulo nuevo para configurarlo (cobro de prueba, monedero, pantalla).
    expect(find.textContaining('cp-0050'), findsWidgets);
    expect(find.text('Cobro de prueba'), findsOneWidget);
  });

  testWidgets('alta de módulo: si el servidor la rechaza se muestra el motivo y se queda en el formulario', (t) async {
    final (repo, _) = await openAs(t, tech: true);
    repo.createError = 'ese número de módulo ya existe';
    await openNewModuleForm(t);
    await t.enterText(find.byType(TextField).at(0), 'cp-0001');
    await t.enterText(find.byType(TextField).at(1), 'Repetido');
    await t.enterText(find.byType(TextField).at(2), 'CP-48213');
    await tapSubmit(t);
    await t.pumpAndSettle();
    await t.tap(find.text('Crear'));
    await t.pumpAndSettle();
    expect(find.text('ese número de módulo ya existe'), findsOneWidget);
    expect(find.text('Módulo nuevo'), findsOneWidget);
  });

  testWidgets('alta de módulo: el mínimo no puede ser mayor que el máximo', (t) async {
    final (repo, _) = await openAs(t, tech: true);
    await openNewModuleForm(t);
    await t.enterText(find.byType(TextField).at(0), 'cp-0051');
    await t.enterText(find.byType(TextField).at(1), 'X');
    await t.enterText(find.byType(TextField).at(2), 'CP-48213');
    await t.enterText(find.byType(TextField).at(3), '50');
    await t.enterText(find.byType(TextField).at(4), '10');
    await tapSubmit(t);
    await t.pumpAndSettle();
    expect(find.textContaining('mínimo no puede ser mayor'), findsOneWidget);
    expect(repo.created, isEmpty);
  });

  testWidgets('Salir desde el inicio del técnico regresa al Login', (t) async {
    await openAs(t, tech: true);
    await t.scrollUntilVisible(find.text('Salir'), 200, scrollable: find.byType(Scrollable).first);
    await t.tap(find.text('Salir'));
    await t.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Entrar'), findsOneWidget);
  });
}
