import 'package:flutter/widgets.dart';
import 'app.dart';
import 'data/api.dart';
import 'data/live.dart';
import 'data/repo.dart';
import 'state/app_state.dart';

/// URL del backend. En producción debe ser https. Se cambia con
/// `--dart-define=API_BASE=https://...`.
const apiBase = String.fromEnvironment('API_BASE', defaultValue: 'https://chidopago.duckdns.org');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final api = ApiClient(baseUrl: apiBase);
  final state = AppState(
    repo: ApiRepo(api),
    tokens: SecureTokenStore(),
    liveFactory: (token) => SocketLiveFeed(apiBase, token),
  );
  api.onUnauthorized = state.logout; // sesión vencida: volver a Login
  await state.init();
  runApp(ChidoPagoApp(state: state));
}
