import 'package:chidopago_app/data/models.dart';
import 'package:chidopago_app/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'fakes.dart';

class _OfflineRepo extends FakeRepo {
  @override
  Future<Profile> profile() async => throw Exception('sin red');
}

void main() {
  test('la sesión se conserva al reabrir y recuerda el rol, aunque no haya red', () async {
    final tokens = MemoryTokens();
    final a = AppState(repo: FakeRepo()..isTech = true, tokens: tokens);
    await a.login('t@x.com', 'clave12345');
    expect(tokens.value, isNotNull);

    // Se reabre la app sin internet: sigue dentro y como técnico (no cae a la vista del dueño).
    final b = AppState(repo: _OfflineRepo(), tokens: tokens);
    await b.init();
    expect(b.loggedIn, true);
    expect(b.isTech, true);

    // Cerrar sesión borra todo.
    await b.logout();
    expect(tokens.value, isNull);
    expect(tokens.profile, isNull);
  });

  test('al cerrar sesión la cuenta queda guardada y se entra con un toque; quitarla la borra', () async {
    final tokens = MemoryTokens();
    final a = AppState(repo: FakeRepo()..isTech = true, tokens: tokens);
    await a.login('t@x.com', 'clave12345');
    await a.logout();
    expect(a.loggedIn, false);
    expect(a.accounts.map((x) => x.email), ['tecnico@chidopago.test']);
    expect(a.accounts.single.isTech, true);

    // Otra instancia (la app se reabrió): la lista sigue ahí y entra sin contraseña.
    final b = AppState(repo: FakeRepo()..isTech = true, tokens: tokens);
    await b.init();
    expect(b.loggedIn, false);
    await b.loginSaved(b.accounts.single);
    expect(b.loggedIn, true);
    expect(b.isTech, true);

    await b.logout();
    await b.forgetAccount('tecnico@chidopago.test');
    expect(b.accounts, isEmpty);
    expect(tokens.accounts, isEmpty);
  });
}
