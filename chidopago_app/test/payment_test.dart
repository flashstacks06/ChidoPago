import 'package:chidopago_app/app.dart';
import 'package:chidopago_app/data/models.dart';
import 'package:chidopago_app/features/payments/payment_screen.dart';
import 'package:chidopago_app/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'fakes.dart';

PaymentDetail detail({String? reason, double amount = 15.5, int credit = 0, PayStatus status = PayStatus.porResolver}) => PaymentDetail(
      payment: Payment(folio: 7, module: 'Centro', amount: amount, status: status, datePaid: DateTime(2026, 12, 6, 12, 41), creditPesos: credit, reason: reason),
      transactionId: '01JF9ABCDEFGHJKMNPQRSTUV8KQ2',
      receivedAt: DateTime(2026, 12, 6, 12, 41, 3),
      minPesos: 1,
      maxPesos: 10,
    );

void main() {
  group('timeline', () {
    test('monto fuera de rango: no hubo crédito y se explica el rango', () {
      final s = timeline(detail(reason: 'monto fuera de rango', amount: 15));
      expect(s.map((e) => e.title), ['Pago recibido por CoDi', 'No se envió crédito']);
      expect(s.last.ok, isFalse);
      expect(s.last.detail, contains('\$1 a \$10'));
    });

    test('centavos: se acreditaron los pesos enteros y quedan los centavos', () {
      final d = detail(reason: centsReason, amount: 15.5, credit: 15);
      final s = timeline(d);
      expect(s.map((e) => e.title), ['Pago recibido por CoDi', 'Crédito enviado al módulo', 'Quedan \$0.50 por devolver']);
      expect(refundAmount(d.payment), closeTo(0.5, 1e-9));
    });

    test('sin acreditar se devuelve todo el monto', () {
      expect(refundAmount(detail(reason: 'monto fuera de rango', amount: 15).payment), 15);
    });

    test('módulo desvinculado', () {
      expect(timeline(detail(reason: 'módulo desvinculado')).last.detail, contains('ya no estaba vinculado'));
    });

    test('un pago ya resuelto agrega el cierre', () {
      expect(timeline(detail(reason: 'monto fuera de rango', status: PayStatus.reembolsada)).last.title, 'Reembolso registrado');
      expect(timeline(detail(reason: 'monto fuera de rango', status: PayStatus.entregadaManual)).last.title, 'Marcado como entregado');
    });
  });

  testWidgets('abrir un pago por resolver y registrar el reembolso', (tester) async {
    final tokens = MemoryTokens()..value = 'tok';
    final repo = FakeRepo();
    final state = AppState(repo: repo, tokens: tokens);
    await state.init();
    tester.view.physicalSize = const Size(390 * 2, 1100 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChidoPagoApp(state: state));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('nav-Pagos')));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Folio #1238'));
    await tester.pumpAndSettle();

    expect(find.text('Pago por resolver'), findsOneWidget);
    expect(find.text('No se envió crédito'), findsOneWidget);
    expect(find.text('Ya le di su agua · marcar entregado'), findsOneWidget);

    await tester.tap(find.text('Registrar reembolso por SPEI'));
    await tester.pumpAndSettle();
    // La hoja explica que el reembolso lo hace el dueño desde su banco.
    expect(find.textContaining('ChidoPago no devuelve dinero'), findsOneWidget);
    expect(find.text('Registrar reembolso de \$15.50'), findsOneWidget);

    await tester.tap(find.text('Ya hice el reembolso'));
    await tester.pumpAndSettle();

    expect(repo.resolved[1238], PayStatus.reembolsada);
    expect(find.text('Reembolso registrado'), findsWidgets); // snackbar y paso de la línea de tiempo
    expect(find.text('Registrar reembolso por SPEI'), findsNothing); // ya no hay acciones
    expect(find.text('Pago #1238'), findsOneWidget);
  });

  testWidgets('cancelar la confirmación no resuelve el pago', (tester) async {
    final tokens = MemoryTokens()..value = 'tok';
    final repo = FakeRepo();
    final state = AppState(repo: repo, tokens: tokens);
    await state.init();
    tester.view.physicalSize = const Size(390 * 2, 1100 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChidoPagoApp(state: state));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('nav-Pagos')));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Folio #1238'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ya le di su agua · marcar entregado'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    expect(repo.resolved, isEmpty);
    expect(find.text('Pago por resolver'), findsOneWidget);
  });
}
