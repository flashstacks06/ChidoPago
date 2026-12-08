import 'dart:async';
import 'package:chidopago_app/app.dart';
import 'package:chidopago_app/data/tech_link.dart';
import 'package:chidopago_app/features/tech/tech_config_screen.dart';
import 'package:chidopago_app/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'fakes.dart';

class FakeSession implements TechSession {
  final states = StreamController<TechState>.broadcast();
  final sent = <(String, String)>[];
  bool closed = false;
  @override
  String get code => '4f2a91c3';
  @override
  Stream<TechState> get state => states.stream;
  @override
  Future<void> sendWifi(String ssid, String password) async => sent.add((ssid, password));
  TechInfo info = const TechInfo(id: 'cp-0001', uid: 'aabbccddeeff');
  final pases = <String>[];
  @override
  Future<TechInfo> readInfo() async => info;
  @override
  Future<void> sendPase(String token) async => pases.add(token);
  int unlinkSent = 0;
  @override
  Future<void> sendUnlink() async => unlinkSent++;
  int scans = 0;
  List<WifiNetwork> networks = const [
    WifiNetwork(ssid: 'Red de ejemplo', rssi: -48, secured: true),
    WifiNetwork(ssid: 'Purificadora_Lupita', rssi: -70, secured: true),
    WifiNetwork(ssid: 'Invitados', rssi: -85, secured: false),
  ];
  @override
  Future<List<WifiNetwork>> scanWifi() async {
    scans++;
    return networks;
  }

  CoinSettings coin = const CoinSettings(onMs: 50, offMs: 50, nc: false);
  final coinSent = <CoinSettings>[];
  @override
  Future<CoinSettings> readCoin() async => coin;
  @override
  Future<CoinSettings> sendCoin(CoinSettings s) async {
    coinSent.add(s);
    return coin = s;
  }

  @override
  Future<void> close() async => closed = true;
}

class FakeLink implements TechLink {
  FakeLink({this.scanError, this.connectError});
  final String? scanError, connectError;
  final session = FakeSession();
  @override
  Stream<List<TechModule>> scan() async* {
    if (scanError != null) throw TechException(scanError!);
    yield [const TechModule(id: 'a', name: 'ChidoPago-cp-0001', rssi: -52), const TechModule(id: 'b', name: 'ChidoPago-cp-0014', rssi: -88)];
  }

  @override
  Future<void> stopScan() async {}
  @override
  Future<TechSession> connect(TechModule m) async {
    if (connectError != null) throw TechException(connectError!);
    return session;
  }
}

Future<void> openTech(WidgetTester t, FakeLink link, {FakeRepo? repo}) async {
  t.view.physicalSize = const Size(390 * 2, 844 * 2);
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  // El técnico entra con su cuenta (mismo Login que el dueño); su rol lo lleva a "Módulos cerca".
  final state = AppState(repo: (repo ?? FakeRepo())..isTech = true, tokens: MemoryTokens()..value = 'tok');
  await state.init();
  await t.pumpWidget(ChidoPagoApp(state: state, techLink: link));
  await t.pumpAndSettle();
}

void main() {
  test('mensajes de Wi-Fi', () {
    expect(wifiMessage(const TechState(wifi: 'conectando')).failed, isFalse);
    expect(wifiMessage(const TechState(wifi: 'clave_incorrecta')).text, contains('contraseña'));
    expect(wifiMessage(const TechState(wifi: 'red_no_encontrada')).text, contains('2.4 GHz'));
    final partial = wifiMessage(const TechState(wifi: 'conectado', ssid: 'Casa'));
    expect(partial.ok, isFalse); // falta el servidor
    final done = wifiMessage(const TechState(wifi: 'conectado', ssid: 'Casa', mqtt: true));
    expect(done.ok, isTrue);
    expect(done.text, contains('Casa'));
  });

  test('un módulo sin vincular queda listo con solo el Wi-Fi', () {
    const s = TechState(wifi: 'conectado', ssid: 'Casa');
    expect(wifiMessage(s).ok, isFalse); // vinculado: falta el servidor
    final m = wifiMessage(s, unlinked: true);
    expect(m.ok, isTrue);
    expect(m.text, contains('vincúlalo'));
  });

  test('el código se muestra como en la pantalla del módulo', () {
    expect(formatCode('4f2a91c3'), '4F2A 91C3');
  });

  test('TechState lee el JSON del módulo', () {
    final s = TechState.fromJson({'wifi': 'conectado', 'ssid': 'Casa', 'ip': '192.168.1.40', 'mqtt': true});
    expect((s.ssid, s.ip, s.mqtt), ('Casa', '192.168.1.40', true));
    expect(TechState.fromJson({'wifi': 'conectando', 'ssid': '', 'ip': '0.0.0.0'}).ip, isNull);
  });

  testWidgets('un técnico con cuenta cae en Módulos cerca, el más fuerte primero', (t) async {
    await openTech(t, FakeLink());
    expect(find.text('Módulos cerca'), findsOneWidget);
    expect(find.text('ChidoPago-cp-0001'), findsOneWidget);
    expect(find.textContaining('señal fuerte'), findsOneWidget);
    expect(find.textContaining('señal débil'), findsOneWidget);
  });

  testWidgets('módulo de fábrica: se vincula a un negocio y recibe el pase por Bluetooth', (t) async {
    final link = FakeLink();
    link.session.info = const TechInfo(id: '', uid: 'a1b2c3d4e5f6');
    final repo = FakeRepo();
    await openTech(t, link, repo: repo);
    await t.tap(find.text('ChidoPago-cp-0001'));
    await t.pumpAndSettle();
    await t.tap(find.text('Sí, coincide'));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('Vincular a un negocio'), 300, scrollable: find.byType(Scrollable).first);
    await t.enterText(find.byType(TextField).last, 'mal');
    await t.tap(find.widgetWithText(FilledButton, 'Vincular'));
    await t.pumpAndSettle();
    expect(find.textContaining('CP-48213'), findsWidgets); // formato inválido: no se llama al servidor
    expect(repo.claims, isEmpty);
    await t.enterText(find.byType(TextField).last, 'cp-48213');
    await t.tap(find.widgetWithText(FilledButton, 'Vincular'));
    await t.pumpAndSettle();
    expect(repo.claims, [('a1b2c3d4e5f6', 'CP-48213')]);
    expect(link.session.pases, ['pase-de-prueba-0123456789']);
  });

  testWidgets('módulo ya vinculado: no ofrece vincular', (t) async {
    final link = FakeLink();
    await openTech(t, link);
    await t.tap(find.text('ChidoPago-cp-0001'));
    await t.pumpAndSettle();
    await t.tap(find.text('Sí, coincide'));
    await t.pumpAndSettle();
    expect(find.text('Vincular a un negocio'), findsNothing);
  });

  testWidgets('si falla Bluetooth se explica y se puede reintentar', (t) async {
    await openTech(t, FakeLink(scanError: 'Enciende el Bluetooth para buscar módulos'));
    expect(find.text('Enciende el Bluetooth para buscar módulos'), findsOneWidget);
    expect(find.text('Buscar de nuevo'), findsOneWidget);
  });

  testWidgets('desvincular: pide confirmar, avisa al servidor y luego al módulo', (t) async {
    final link = FakeLink();
    await openTech(t, link);
    await t.tap(find.text('ChidoPago-cp-0001'));
    await t.pumpAndSettle();
    await t.tap(find.text('Sí, coincide'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Desvincular módulo'));
    await t.pumpAndSettle();
    await t.tap(find.text('Desvincular módulo'));
    await t.pumpAndSettle();
    expect(link.session.unlinkSent, 0);
    await t.tap(find.text('Desvincular'));
    await t.pumpAndSettle();
    expect(link.session.unlinkSent, 1);
    expect(find.textContaining('Desvinculado'), findsOneWidget);
  });

  testWidgets('flujo completo: verificar código, mandar Wi-Fi y ver el resultado', (t) async {
    final link = FakeLink();
    await openTech(t, link);
    await t.tap(find.text('ChidoPago-cp-0001'));
    await t.pumpAndSettle();

    // Primero se verifica el código contra la pantalla del módulo; todavía no hay formulario.
    expect(find.text('4F2A 91C3'), findsOneWidget);
    expect(find.text('Enviar al módulo'), findsNothing);
    await t.tap(find.text('Sí, coincide'));
    await t.pumpAndSettle();
    expect(find.text('Código verificado'), findsOneWidget);

    // Las redes las escanea el módulo: se elige de la lista y solo se escribe la contraseña.
    expect(link.session.scans, 1);
    expect(find.text('Red de ejemplo'), findsOneWidget);
    await t.tap(find.text('Purificadora_Lupita'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'clave-segura');
    await t.tap(find.text('Enviar al módulo'));
    await t.pump(const Duration(milliseconds: 50)); // el indicador de progreso gira sin parar
    expect(link.session.sent, [('Purificadora_Lupita', 'clave-segura')]);
    expect(find.text('Conectando a la red…'), findsOneWidget);

    link.session.states.add(const TechState(wifi: 'conectado', ssid: 'Purificadora_Lupita', mqtt: true));
    await t.pumpAndSettle();
    expect(find.text('Listo'), findsOneWidget);
    expect(find.textContaining('ya está en línea'), findsOneWidget);
  });

  test('CoinSettings va y viene como JSON del módulo', () {
    final c = CoinSettings.fromJson({'on': 80, 'off': 40, 'nc': true});
    expect((c.onMs, c.offMs, c.nc), (80, 40, true));
    expect(c.toJson(), {'on': 80, 'off': 40, 'nc': true});
    expect(c.copyWith(nc: false), const CoinSettings(onMs: 80, offMs: 40, nc: false));
  });

  testWidgets('monedero: muestra lo del módulo, cambia NA/NC y el ancho, y lo guarda', (t) async {
    final link = FakeLink();
    await openTech(t, link);
    await t.tap(find.text('ChidoPago-cp-0001'));
    await t.pumpAndSettle();
    await t.tap(find.text('Sí, coincide'));
    await t.pumpAndSettle();

    await t.scrollUntilVisible(find.text('Guardar en el módulo'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('50 ms'), findsWidgets);
    expect(find.textContaining('NA: el contacto está abierto'), findsOneWidget);
    // Sin cambios no hay nada que guardar.
    await t.tap(find.text('Guardar en el módulo'), warnIfMissed: false);
    await t.pumpAndSettle();
    expect(link.session.coinSent, isEmpty);

    await t.tap(find.text('NC · cerrado'));
    await t.pumpAndSettle();
    expect(find.textContaining('NC: el contacto está cerrado'), findsOneWidget);
    await t.drag(find.byType(Slider), const Offset(60, 0));
    await t.pumpAndSettle();
    await t.tap(find.text('Guardar en el módulo'));
    await t.pumpAndSettle();
    expect(link.session.coinSent, hasLength(1));
    expect(link.session.coinSent.single.nc, isTrue);
    expect(link.session.coinSent.single.onMs, greaterThan(50));
    expect(find.text('Guardado en el módulo'), findsOneWidget);
  });

  testWidgets('contraseña incorrecta: avisa y deja reenviar', (t) async {
    final link = FakeLink();
    await openTech(t, link);
    await t.tap(find.text('ChidoPago-cp-0001'));
    await t.pumpAndSettle();
    await t.tap(find.text('Sí, coincide'));
    await t.pumpAndSettle();
    await t.tap(find.text('Red de ejemplo'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '12345678');
    await t.tap(find.text('Enviar al módulo'));
    await t.pump(const Duration(milliseconds: 50));
    link.session.states.add(const TechState(wifi: 'clave_incorrecta'));
    await t.pumpAndSettle();
    expect(find.textContaining('La contraseña no es correcta'), findsOneWidget);
    expect(find.text('Enviar de nuevo'), findsOneWidget);
  });

  testWidgets('no se manda un Wi-Fi sin elegir red', (t) async {
    final link = FakeLink();
    await openTech(t, link);
    await t.tap(find.text('ChidoPago-cp-0001'));
    await t.pumpAndSettle();
    await t.tap(find.text('Sí, coincide'));
    await t.pumpAndSettle();
    await t.tap(find.text('Enviar al módulo'));
    await t.pumpAndSettle();
    expect(link.session.sent, isEmpty);
    expect(find.text('Elige una red de la lista'), findsOneWidget);
  });

  testWidgets('una red abierta no pide contraseña', (t) async {
    final link = FakeLink();
    await openTech(t, link);
    await t.tap(find.text('ChidoPago-cp-0001'));
    await t.pumpAndSettle();
    await t.tap(find.text('Sí, coincide'));
    await t.pumpAndSettle();
    await t.tap(find.text('Invitados'));
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    await t.tap(find.text('Enviar al módulo'));
    await t.pump(const Duration(milliseconds: 50));
    expect(link.session.sent, [('Invitados', '')]);
  });

  testWidgets('si la red no aparece se puede escribir a mano', (t) async {
    final link = FakeLink();
    await openTech(t, link);
    await t.tap(find.text('ChidoPago-cp-0001'));
    await t.pumpAndSettle();
    await t.tap(find.text('Sí, coincide'));
    await t.pumpAndSettle();
    await t.tap(find.text('Mi red no aparece · escribirla'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'RedOculta');
    await t.enterText(find.byType(TextField).last, 'abc12345');
    await t.tap(find.text('Enviar al módulo'));
    await t.pump(const Duration(milliseconds: 50));
    expect(link.session.sent, [('RedOculta', 'abc12345')]);
  });

  testWidgets('si no se puede conectar, se muestra el motivo y se reintenta', (t) async {
    await openTech(t, FakeLink(connectError: 'No se pudo conectar. Verifica que el módulo siga en modo técnico y acércate.'));
    await t.tap(find.text('ChidoPago-cp-0001'));
    await t.pumpAndSettle();
    expect(find.text('No se pudo conectar'), findsOneWidget);
    expect(find.textContaining('modo técnico'), findsWidgets);
    expect(find.text('Reintentar'), findsOneWidget);
  });
}
