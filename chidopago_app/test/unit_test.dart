import 'dart:convert';
import 'package:chidopago_app/core/format.dart';
import 'package:chidopago_app/data/api.dart';
import 'package:chidopago_app/data/models.dart';
import 'package:chidopago_app/data/repo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('money', () {
    expect(money(1245), '\$1,245');
    expect(money(14.3), '\$14.30');
    expect(money(15.5), '\$15.50');
    expect(money(0), '\$0');
  });

  test('dayLabel y timeAgo', () {
    final now = DateTime(2026, 12, 6, 12);
    expect(dayLabel(DateTime(2026, 12, 6, 9), now: now), 'HOY');
    expect(dayLabel(DateTime(2026, 12, 5, 23), now: now), 'AYER');
    expect(dayLabel(DateTime(2026, 12, 1), now: now), '1 DIC');
    expect(timeAgo(now.subtract(const Duration(minutes: 12)), now: now), 'hace 12 min');
  });

  test('ApiClient manda el token, arma la query y traduce errores', () async {
    late http.Request seen;
    var unauthorized = 0;
    final api = ApiClient(
      baseUrl: 'https://x.test',
      client: MockClient((req) async {
        seen = req;
        if (req.url.path == '/me/payments') {
          return http.Response(jsonEncode({'items': [], 'nextBefore': null}), 200);
        }
        return http.Response(jsonEncode({'error': 'no autorizado'}), 401);
      }),
    )..token = 'abc'..onUnauthorized = () => unauthorized++;
    final repo = ApiRepo(api);

    final page = await repo.payments(status: PayStatus.porResolver, before: 50);
    expect(page.items, isEmpty);
    expect(seen.headers['Authorization'], 'Bearer abc');
    expect(seen.url.queryParameters, {'limit': '50', 'status': 'POR_RESOLVER', 'before': '50'});

    await expectLater(repo.today(), throwsA(isA<ApiException>().having((e) => e.message, 'message', 'no autorizado')));
    expect(unauthorized, 1);
  });

  test('ApiClient: sin red devuelve un mensaje claro', () async {
    final api = ApiClient(baseUrl: 'https://x.test', client: MockClient((_) async => throw Exception('boom')));
    await expectLater(api.get('/health'), throwsA(isA<ApiException>()));
  });

  test('Payment.fromJson rechaza estados desconocidos', () {
    final ok = {'folio': 1, 'module': 'A', 'amount': 15.5, 'status': 'POR_RESOLVER', 'datePaid': '2026-12-06T10:00:00.000Z'};
    expect(Payment.fromJson(ok).status, PayStatus.porResolver);
    expect(() => Payment.fromJson({...ok, 'status': 'RARO'}), throwsFormatException);
  });
}
