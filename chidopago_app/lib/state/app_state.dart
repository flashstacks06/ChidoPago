import 'dart:async';
import 'dart:convert';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../data/live.dart';
import '../data/models.dart';
import '../data/repo.dart';

/// Una cuenta que ya inició sesión en este teléfono: se muestra en el Login para entrar con un toque.
/// Guarda el token de la sesión (en el llavero, como el token activo), nunca la contraseña.
class SavedAccount {
  const SavedAccount({required this.email, required this.businessName, required this.isTech, required this.token, this.name = ''});
  final String email, businessName, token, name;
  final bool isTech;

  Map<String, dynamic> toJson() => {'email': email, 'businessName': businessName, 'isTech': isTech, 'token': token, 'name': name};
  factory SavedAccount.fromJson(Map<String, dynamic> j) =>
      SavedAccount(email: j['email'] as String, businessName: j['businessName'] as String, isTech: j['isTech'] == true, token: j['token'] as String, name: (j['name'] as String?) ?? '');
}

abstract class TokenStore {
  Future<List<SavedAccount>> readAccounts();
  Future<void> writeAccounts(List<SavedAccount> accounts);
  Future<String?> read();
  Future<void> write(String token);
  Future<void> clear();

  /// Último perfil conocido: con él la app abre en la pantalla correcta aunque no haya red al arrancar.
  Future<String?> readProfile();
  Future<void> writeProfile(String json);
}

class SecureTokenStore implements TokenStore {
  static const _key = 'token';
  final _s = const FlutterSecureStorage();
  @override
  Future<String?> read() => _s.read(key: _key);
  @override
  Future<void> write(String token) => _s.write(key: _key, value: token);
  @override
  Future<void> clear() async {
    await _s.delete(key: _key);
    await _s.delete(key: _pkey);
  }

  // Las cuentas guardadas sobreviven a "Cerrar sesión": es justo para lo que sirven.
  @override
  Future<List<SavedAccount>> readAccounts() async {
    try {
      final raw = await _s.read(key: 'accounts');
      if (raw == null) return [];
      return [for (final a in jsonDecode(raw) as List) SavedAccount.fromJson(a as Map<String, dynamic>)];
    } catch (_) {
      return [];
    }
  }

  @override
  Future<void> writeAccounts(List<SavedAccount> accounts) => _s.write(key: 'accounts', value: jsonEncode([for (final a in accounts) a.toJson()]));

  static const _pkey = 'profile';
  @override
  Future<String?> readProfile() => _s.read(key: _pkey);
  @override
  Future<void> writeProfile(String json) => _s.write(key: _pkey, value: json);
}

/// Sesión del dueño + canal de cambios en vivo. La UI lee el repo desde aquí.
class AppState extends ChangeNotifier {
  AppState({required this.repo, required this.tokens, this.liveFactory});
  final Repo repo;
  final TokenStore tokens;
  final LiveFeed Function(String token)? liveFactory;

  List<SavedAccount> _accounts = [];
  List<SavedAccount> get accounts => List.unmodifiable(_accounts);

  bool _loggedIn = false;
  bool get loggedIn => _loggedIn;

  Profile? _profile;
  /// Quién inició sesión. El rol decide si se ven las pantallas del dueño o las del técnico.
  Profile? get profile => _profile;
  bool get isTech => _profile?.isTech ?? false;

  final _changes = StreamController<void>.broadcast();
  /// Se emite cuando el backend avisa de un pago o cambio de módulo.
  Stream<void> get changes => _changes.stream;

  /// Pide a las pantallas que recarguen (p. ej. después de resolver un pago desde la app).
  void refresh() => _changes.add(null);

  LiveFeed? _feed;
  StreamSubscription<void>? _feedSub;

  Future<void> init() async {
    _accounts = await tokens.readAccounts();
    final t = await tokens.read();
    if (t != null) {
      _start(t);
      await _loadProfile();
      if (_profile == null) {
        // Sin red al arrancar: la sesión se conserva y se usa el último perfil conocido.
        final cached = await tokens.readProfile();
        if (cached != null) {
          try {
            _profile = Profile.fromJson(jsonDecode(cached) as Map<String, dynamic>);
          } catch (_) {}
        }
      }
      if (_loggedIn) await _rememberAccount(t); // la sesión que ya estaba abierta también queda guardada
    }
  }

  // Sin el perfil la app no sabe qué pantallas mostrar; si falla (sin red) se queda como dueño.
  Future<void> _loadProfile() async {
    try {
      _profile = await repo.profile().timeout(const Duration(seconds: 6));
      await tokens.writeProfile(jsonEncode(_profile!.toJson()));
    } catch (_) {
      _profile = null;
    }
  }

  Future<void> login(String email, String password) async =>
      _open(await repo.login(email, password));

  Future<void> register(String email, String password, String businessName) async =>
      _open(await repo.register(email, password, businessName));

  Future<void> _open(String token) async {
    await tokens.write(token);
    _start(token);
    await _loadProfile(); // antes de avisar: el router decide a qué pantalla ir según el rol
    if (_profile == null) {
      // Sin perfil no se sabe el rol: no se abre como dueño por defecto (un técnico vería los cobros).
      await logout();
      throw Exception('No se pudo cargar tu perfil. Revisa tu conexión e inténtalo de nuevo.');
    }
    await _rememberAccount(token);
    notifyListeners();
  }

  Future<void> _rememberAccount(String token) async {
    final p = _profile;
    if (p == null) return;
    _accounts = [
      SavedAccount(email: p.email, businessName: p.businessName, isTech: p.isTech, token: token, name: p.name),
      ..._accounts.where((a) => a.email != p.email),
    ];
    await tokens.writeAccounts(_accounts);
  }

  /// Entra con una cuenta guardada, sin escribir la contraseña. Si su sesión ya venció, se quita de la lista.
  Future<void> loginSaved(SavedAccount a) async {
    try {
      await _open(a.token);
    } catch (e) {
      await forgetAccount(a.email);
      throw Exception('La sesión de ${a.email} venció. Escribe tu contraseña.');
    }
  }

  Future<void> updateName(String name) async {
    _profile = await repo.updateName(name);
    await tokens.writeProfile(jsonEncode(_profile!.toJson()));
    final t = await tokens.read();
    if (t != null) await _rememberAccount(t);
    notifyListeners();
  }

  Future<void> forgetAccount(String email) async {
    _accounts = _accounts.where((a) => a.email != email).toList();
    await tokens.writeAccounts(_accounts);
    notifyListeners();
  }

  void _start(String token) {
    _stopFeed();
    repo.token = token;
    _loggedIn = true;
    _feed = liveFactory?.call(token);
    _feedSub = _feed?.changes.listen(_changes.add);
  }

  void _stopFeed() {
    _feedSub?.cancel();
    _feed?.dispose();
    _feedSub = null;
    _feed = null;
  }

  Future<void> logout() async {
    if (!_loggedIn) return;
    _loggedIn = false;
    _profile = null;
    repo.token = null;
    _stopFeed();
    await tokens.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    _stopFeed();
    _changes.close();
    super.dispose();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

extension AppContext on BuildContext {
  AppState get app => AppScope.of(this);
  Repo get repo => AppScope.of(this).repo;
}
