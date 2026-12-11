import 'api.dart';
import 'models.dart';

/// Lo que la app necesita del backend. [ApiRepo] es la implementación real;
/// los tests usan un fake.
abstract class Repo {
  String? token;
  Future<String> login(String email, String password);
  Future<String> register(String email, String password, String businessName);
  Future<Today> today();
  Future<List<ModuleInfo>> modules();
  Future<ModuleInfo> module(String id);

  /// El dueño nombra la ubicación de su módulo y cambia cómo se ve su pantalla.
  Future<void> setLocation(String moduleId, String location);
  Future<DisplaySettings> setMyDisplay(String moduleId, DisplaySettings s);
  Future<PaymentsPage> payments({String? module, PayStatus? status, int? before, int limit = 50});
  Future<PaymentDetail> payment(int folio);
  Future<Payment> resolvePayment(int folio, Resolution how);

  // --- Citas ---
  Future<List<Appointment>> appointments();
  Future<Appointment> appointment(String id);
  Future<Appointment> createAppointment({required String moduleId, required String problem, String? details, required DateTime start, required DateTime end, String? replaces});
  Future<Appointment> resolveAppointment(String id);

  /// Cuenta de banco del negocio: su avance en pey y su registro.
  Future<BankAccount> bank();
  Future<BankAccount> registerBank({required String holder, required String clabe, required bool isBusiness, String? taxId});

  /// Quién es (dueño o técnico).
  Future<Profile> profile();

  /// Pone o cambia el nombre de la persona de la cuenta.
  Future<Profile> updateName(String name);

  // --- Solo técnicos ---
  /// Todos los módulos, con los ajustes de su monedero.
  Future<List<ManagedModule>> techModules();

  /// Manda un cobro de prueba: el módulo da los pulsos como con un pago real, sin pasar por pey.
  Future<({int folio, String status})> testCharge(String moduleId, int pesos);

  /// Cambia ancho de pulso y NA/NC por internet; el módulo los aplica al recibirlos.
  Future<ManagedModule> setCoin(String moduleId, CoinSettings s);

  /// Cambia logo, color y subtítulo de la pantalla del módulo, por internet.
  Future<ManagedModule> setDisplay(String moduleId, DisplaySettings s);

  /// Da de alta un módulo nuevo (ya flasheado con ese id): el servidor crea su QR fijo en pey y publica su config.
  Future<ManagedModule> createModule({required String id, required String name, String? businessNumber, int? minPesos, int? maxPesos});

  /// Autoriza vincular un módulo de fábrica (por su `deviceUid`) a un negocio. Devuelve el pase que se le entrega por BLE.
  Future<String> claimModule({required String deviceUid, required String businessNumber});

  /// El servidor deja de acreditar al módulo y le quita su clave. El historial se conserva.
  Future<void> unlinkModule(String moduleId);

  /// Citas asignadas al técnico y aceptar una.
  Future<List<Appointment>> techAppointments();
  Future<Appointment> acceptAppointment(String id);
}

class ApiRepo implements Repo {
  ApiRepo(this._api);
  final ApiClient _api;

  @override
  String? get token => _api.token;
  @override
  set token(String? v) => _api.token = v;

  @override
  Future<String> login(String email, String password) async {
    final j = await _api.post('/auth/login', {'email': email, 'password': password});
    return j['token'] as String;
  }

  @override
  Future<String> register(String email, String password, String businessName) async {
    final j = await _api.post('/auth/register', {'email': email, 'password': password, 'businessName': businessName});
    return j['token'] as String;
  }

  @override
  Future<Today> today() async => Today.fromJson(await _api.get('/me/today'));

  @override
  Future<List<ModuleInfo>> modules() async =>
      [for (final m in await _api.get('/me/modules') as List) ModuleInfo.fromJson(m as Map<String, dynamic>)];

  @override
  Future<ModuleInfo> module(String id) async =>
      ModuleInfo.fromJson(await _api.get('/me/modules/${Uri.encodeComponent(id)}'));

  @override
  Future<void> setLocation(String moduleId, String location) async =>
      await _api.put('/me/modules/${Uri.encodeComponent(moduleId)}/location', {'location': location});

  @override
  Future<DisplaySettings> setMyDisplay(String moduleId, DisplaySettings s) async {
    final j = await _api.put('/me/modules/${Uri.encodeComponent(moduleId)}/display', s.toJson());
    if (j['configPublished'] != true) throw ApiException('Se guardó, pero el servidor no pudo avisar al módulo. Vuelve a enviar.');
    return DisplaySettings.fromJson(j);
  }

  @override
  Future<PaymentsPage> payments({String? module, PayStatus? status, int? before, int limit = 50}) async =>
      PaymentsPage.fromJson(await _api.get('/me/payments', query: {
        'limit': '$limit',
        'module': ?module,
        'status': ?status?.api,
        'before': ?before?.toString(),
      }));

  @override
  Future<PaymentDetail> payment(int folio) async => PaymentDetail.fromJson(await _api.get('/me/payments/$folio'));

  @override
  Future<Payment> resolvePayment(int folio, Resolution how) async =>
      Payment.fromJson(await _api.post('/me/payments/$folio/resolve', {'action': how.api}));

  @override
  Future<List<Appointment>> appointments() async => [for (final a in await _api.get('/me/appointments') as List) Appointment.fromJson(a as Map<String, dynamic>)];
  @override
  Future<Appointment> appointment(String id) async => Appointment.fromJson(await _api.get('/me/appointments/$id'));
  @override
  Future<Appointment> createAppointment({required String moduleId, required String problem, String? details, required DateTime start, required DateTime end, String? replaces}) async =>
      Appointment.fromJson(await _api.post('/me/appointments', {
        'moduleId': moduleId,
        'problem': problem,
        if (details != null && details.isNotEmpty) 'details': details,
        'windowStart': start.toUtc().toIso8601String(),
        'windowEnd': end.toUtc().toIso8601String(),
        'replaces': ?replaces,
      }));
  @override
  Future<Appointment> resolveAppointment(String id) async => Appointment.fromJson(await _api.post('/me/appointments/$id/resolve', {}));
  @override
  Future<List<Appointment>> techAppointments() async => [for (final a in await _api.get('/tech/appointments') as List) Appointment.fromJson(a as Map<String, dynamic>)];
  @override
  Future<Appointment> acceptAppointment(String id) async => Appointment.fromJson(await _api.post('/tech/appointments/$id/accept', {}));

  @override
  Future<BankAccount> bank() async => BankAccount.fromJson(await _api.get('/me/bank'));

  @override
  Future<BankAccount> registerBank({required String holder, required String clabe, required bool isBusiness, String? taxId}) async =>
      BankAccount.fromJson(await _api.post('/me/bank', {'holder': holder, 'clabe': clabe, 'entity': isBusiness ? 'BUSINESS' : 'PERSON', 'taxId': ?taxId}));

  @override
  Future<Profile> profile() async => Profile.fromJson(await _api.get('/me/profile'));

  @override
  Future<Profile> updateName(String name) async => Profile.fromJson(await _api.put('/me/profile', {'name': name}));

  @override
  Future<List<ManagedModule>> techModules() async =>
      [for (final m in await _api.get('/tech/modules') as List) ManagedModule.fromJson(m as Map<String, dynamic>)];

  @override
  Future<({int folio, String status})> testCharge(String moduleId, int pesos) async {
    final j = await _api.post('/tech/modules/${Uri.encodeComponent(moduleId)}/test-charge', {'pesos': pesos});
    return (folio: (j['folio'] as num).toInt(), status: j['status'] as String);
  }

  @override
  Future<ManagedModule> setCoin(String moduleId, CoinSettings s) async =>
      ManagedModule.fromJson(await _api.put('/tech/modules/${Uri.encodeComponent(moduleId)}/coin', {'onMs': s.onMs, 'offMs': s.offMs, 'nc': s.nc}));

  @override
  Future<ManagedModule> setDisplay(String moduleId, DisplaySettings s) async =>
      ManagedModule.fromJson(await _api.put('/tech/modules/${Uri.encodeComponent(moduleId)}/display', s.toJson()));

  @override
  Future<void> unlinkModule(String moduleId) => _api.post('/tech/modules/${Uri.encodeComponent(moduleId)}/unlink', {});

  @override
  Future<String> claimModule({required String deviceUid, required String businessNumber}) async =>
      (await _api.post('/tech/modules/claim', {'deviceUid': deviceUid, 'businessNumber': businessNumber}))['token'] as String;

  @override
  Future<ManagedModule> createModule({required String id, required String name, String? businessNumber, int? minPesos, int? maxPesos}) async =>
      ManagedModule.fromJson(await _api.post('/tech/modules', {
        'id': id,
        'name': name,
        'businessNumber': ?businessNumber,
        'minPesos': ?minPesos,
        'maxPesos': ?maxPesos,
      }));
}
