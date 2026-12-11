import 'package:chidopago_app/app.dart';
import 'package:chidopago_app/features/appointments/report_screen.dart';
import 'package:chidopago_app/data/tech_link.dart';
import 'package:chidopago_app/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'fakes.dart';

class _NoBle implements TechLink {
  @override
  Stream<List<TechModule>> scan() => const Stream.empty();
  @override
  Future<void> stopScan() async {}
  @override
  Future<TechSession> connect(TechModule m) => throw TechException('sin Bluetooth en pruebas');
}

void main() {
  test('los horarios ofrecidos son futuros y de dos horas', () {
    final now = DateTime(2026, 12, 6, 18, 40); // domingo en la tarde
    final s = nextSlots(now: now);
    expect(s.length, 3);
    expect(s.first.$1, DateTime(2026, 12, 7, 10));
    for (final (a, b) in s) {
      expect(a.isAfter(now.add(const Duration(hours: 1))), isTrue);
      expect(b.difference(a), const Duration(hours: 2));
    }
  });

  testWidgets('el dueño reporta un problema y ve su cita', (t) async {
    t.view.physicalSize = const Size(390 * 2, 1400 * 2);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final repo = FakeRepo();
    final state = AppState(repo: repo, tokens: MemoryTokens()..value = 'tok');
    await state.init();
    await t.pumpWidget(ChidoPagoApp(state: state));
    await t.pumpAndSettle();
    await t.tap(find.text('Sucursal Centro').first);
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Reportar un problema'));
    await t.tap(find.text('Reportar un problema'));
    await t.pumpAndSettle();
    await t.tap(find.text('La pantalla no enciende'));
    await t.pumpAndSettle();
    await t.tap(find.text('Pedir visita técnica'));
    await t.pumpAndSettle();
    expect(repo.appts.single.problem, 'pantalla');
    expect(find.text('Tu cita'), findsOneWidget);
    expect(find.text('Mario López'), findsOneWidget);

    await t.tap(find.text('Ya se arregló'));
    await t.pumpAndSettle();
    expect(repo.appts.single.status, 'RESUELTA');
    expect(find.text('Ya se arregló'), findsNothing);
  });

  testWidgets('el técnico acepta una cita nueva', (t) async {
    t.view.physicalSize = const Size(390 * 2, 1100 * 2);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final repo = FakeRepo()..isTech = true;
    await repo.createAppointment(moduleId: 'centro', problem: 'pago_sin_agua', start: DateTime.now().add(const Duration(days: 1)), end: DateTime.now().add(const Duration(days: 1, hours: 2)));
    final state = AppState(repo: repo, tokens: MemoryTokens()..value = 'tok');
    await state.init();
    await t.pumpWidget(ChidoPagoApp(state: state, techLink: _NoBle()));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('nav-Citas')));
    await t.pumpAndSettle();
    expect(find.text('Mis citas'), findsOneWidget);
    expect(find.text('Urgente'), findsOneWidget);
    await t.tap(find.text('Aceptar cita'));
    await t.pumpAndSettle();
    expect(repo.accepted, ['a1']);
    expect(find.text('Aceptar cita'), findsNothing);
    expect(find.text('Aceptada'), findsOneWidget);
  });
}
