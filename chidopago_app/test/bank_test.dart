import 'package:chidopago_app/data/models.dart';
import 'package:chidopago_app/features/bank/bank_screen.dart';
import 'package:chidopago_app/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'fakes.dart';

void main() {
  test('CLABE: valida el dígito verificador', () {
    expect(validClabe('002010077777777771'), isTrue);
    expect(validClabe('002010077777777772'), isFalse);
    expect(validClabe('12345'), isFalse);
  });

  testWidgets('registrar la cuenta: valida, confirma, envía y muestra el avance', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final repo = FakeRepo()..bankAccount = const BankAccount(status: BankStatus.none);
    final state = AppState(repo: repo, tokens: MemoryTokens());
    await t.pumpWidget(AppScope(state: state, child: const MaterialApp(home: BankScreen())));
    await t.pumpAndSettle();

    final send = find.text('Registrar mi cuenta');
    await t.enterText(find.byType(TextField).at(0), '002010077777777772');
    await t.enterText(find.byType(TextField).at(1), 'Guadalupe Ramírez');
    await t.ensureVisible(send);
    await t.tap(send);
    await t.pumpAndSettle();
    expect(find.textContaining('Revisa la CLABE'), findsOneWidget);
    expect(repo.bankSent, isEmpty);

    await t.enterText(find.byType(TextField).at(0), '002010077777777771');
    await t.ensureVisible(send);
    await t.tap(send);
    await t.pumpAndSettle();
    await t.tap(find.text('Registrar'));
    await t.pumpAndSettle();
    expect(repo.bankSent.single, ('Guadalupe Ramírez', '002010077777777771', false, null));
    expect(find.text('Tu cuenta se está registrando'), findsOneWidget);
    expect(find.textContaining('****7771'), findsOneWidget);
  });
}
