import 'package:chidopago_app/data/models.dart';
import 'package:chidopago_app/data/repo.dart';
import 'package:chidopago_app/state/app_state.dart';

class MemoryTokens implements TokenStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String token) async => value = token;
  String? profile;
  List<SavedAccount> accounts = [];
  @override
  Future<List<SavedAccount>> readAccounts() async => accounts;
  @override
  Future<void> writeAccounts(List<SavedAccount> a) async => accounts = a;
  @override
  Future<void> clear() async {
    value = null;
    profile = null;
  }

  @override
  Future<String?> readProfile() async => profile;
  @override
  Future<void> writeProfile(String json) async => profile = json;
}

class FakeRepo implements Repo {
  @override
  String? token;

  static final modules_ = [
    ModuleInfo(id: 'centro', name: 'Sucursal Centro', online: true, todayTotal: 620, todayPayments: 43, minPesos: 1, maxPesos: 100, lastPaymentAt: DateTime.now().subtract(const Duration(minutes: 3)), hourly: const [.2, 1], qrString: '0002010212...', concept: 'Purificadora Lupita'),
    const ModuleInfo(id: 'lomas', name: 'Sucursal Lomas', online: false, todayTotal: 168, todayPayments: 13, minPesos: 1, maxPesos: 100),
  ];

  @override
  Future<String> login(String email, String password) async => 'tok';
  @override
  Future<String> register(String email, String password, String businessName) async => 'tok';
  @override
  Future<Today> today() async =>
      const Today(business: 'Purificadora Lupita', businessNumber: 'CP-48213', total: 1245, count: 87, average: 14.3, toResolve: 1);
  @override
  Future<List<ModuleInfo>> modules() async => modules_;
  @override
  Future<ModuleInfo> module(String id) async => modules_.firstWhere((m) => m.id == id);
  final locations = <(String, String)>[];
  @override
  Future<void> setLocation(String moduleId, String location) async => locations.add((moduleId, location));
  final myDisplays = <(String, DisplaySettings)>[];
  @override
  Future<DisplaySettings> setMyDisplay(String moduleId, DisplaySettings s) async {
    myDisplays.add((moduleId, s));
    return s;
  }
  @override
  Future<PaymentsPage> payments({String? module, PayStatus? status, int? before, int limit = 50}) async {
    final all = [
      Payment(folio: 1240, module: 'Sucursal Centro', amount: 10, status: PayStatus.entregada, datePaid: DateTime.now()),
      Payment(folio: 1238, module: 'Sucursal Centro', amount: 15.5, status: PayStatus.porResolver, datePaid: DateTime.now()),
    ];
    return PaymentsPage(items: [for (final p in all) if (status == null || p.status == status) p]);
  }

  /// Estado de los pagos del fake, para que resolver se refleje al recargar.
  final resolved = <int, PayStatus>{};

  @override
  Future<PaymentDetail> payment(int folio) async => PaymentDetail(
        payment: Payment(
          folio: folio,
          module: 'Sucursal Centro',
          amount: 15.5,
          status: resolved[folio] ?? PayStatus.porResolver,
          datePaid: DateTime(2026, 12, 6, 12, 41),
          creditPesos: 0,
          reason: 'monto fuera de rango',
        ),
        transactionId: '01JF9ABCDEFGHJKMNPQRSTUV8KQ2',
        receivedAt: DateTime(2026, 12, 6, 12, 41, 3),
        minPesos: 1,
        maxPesos: 10,
      );

  /// Rol que devuelve el fake: pon `isTech = true` para probar las pantallas de técnico.
  bool isTech = false;
  final testCharges = <(String, int)>[];
  final coinSets = <(String, CoinSettings)>[];
  static const _coin = CoinSettings(onMs: 50, offMs: 50, nc: false);
  static final managed = [
    const ManagedModule(id: 'cp-0001', name: 'Purificadora Chida', online: true, minPesos: 1, maxPesos: 200, coin: _coin, businessNumber: 'CP-48213'),
    const ManagedModule(id: 'cp-0002', name: 'Sucursal Lomas', online: false, minPesos: 1, maxPesos: 100, coin: _coin, businessNumber: 'CP-51907'),
  ];

  BankAccount bankAccount = const BankAccount(status: BankStatus.active);
  final bankSent = <(String, String, bool, String?)>[];
  @override
  Future<BankAccount> bank() async => bankAccount;
  @override
  Future<BankAccount> registerBank({required String holder, required String clabe, required bool isBusiness, String? taxId}) async {
    bankSent.add((holder, clabe, isBusiness, taxId));
    return bankAccount = BankAccount(status: BankStatus.pending, holder: holder, last4: clabe.substring(14));
  }

  String name = '';
  @override
  Future<Profile> updateName(String n) async {
    name = n;
    return profile();
  }

  @override
  Future<Profile> profile() async => Profile(
        name: name,
        email: isTech ? 'tecnico@chidopago.test' : 'lupita@correo.com',
        businessName: isTech ? 'Técnico ChidoPago' : 'Purificadora Lupita',
        businessNumber: isTech ? 'TC-10001' : 'CP-48213',
        isTech: isTech,
      );
  @override
  Future<List<ManagedModule>> techModules() async => managed;
  @override
  Future<({int folio, String status})> testCharge(String moduleId, int pesos) async {
    testCharges.add((moduleId, pesos));
    return (folio: 1300 + testCharges.length, status: 'ACREDITADA');
  }

  @override
  Future<ManagedModule> setCoin(String moduleId, CoinSettings s) async {
    coinSets.add((moduleId, s));
    final m = managed.firstWhere((m) => m.id == moduleId);
    return ManagedModule(id: m.id, name: m.name, online: m.online, minPesos: m.minPesos, maxPesos: m.maxPesos, coin: s, configVersion: 2);
  }

  final created = <Map<String, Object?>>[];
  String? createError;
  final claims = <(String, String)>[];
  final unlinks = <String>[];
  @override
  Future<void> unlinkModule(String moduleId) async => unlinks.add(moduleId);
  @override
  Future<String> claimModule({required String deviceUid, required String businessNumber}) async {
    claims.add((deviceUid, businessNumber));
    return 'pase-de-prueba-0123456789';
  }

  @override
  Future<ManagedModule> createModule({required String id, required String name, String? businessNumber, int? minPesos, int? maxPesos}) async {
    if (createError != null) throw createError!;
    created.add({'id': id, 'name': name, 'business': businessNumber, 'min': minPesos, 'max': maxPesos});
    return ManagedModule(id: id, name: name, online: false, minPesos: minPesos ?? 1, maxPesos: maxPesos ?? 200, coin: _coin, businessNumber: businessNumber);
  }

  final displaySets = <(String, DisplaySettings)>[];
  @override
  Future<ManagedModule> setDisplay(String moduleId, DisplaySettings s) async {
    displaySets.add((moduleId, s));
    final m = managed.firstWhere((m) => m.id == moduleId);
    return ManagedModule(id: m.id, name: m.name, online: m.online, minPesos: m.minPesos, maxPesos: m.maxPesos, coin: m.coin, configVersion: 3, display: s);
  }

  @override
  Future<Payment> resolvePayment(int folio, Resolution how) async {
    resolved[folio] = how == Resolution.entregado ? PayStatus.entregadaManual : PayStatus.reembolsada;
    return (await payment(folio)).payment;
  }

  // --- Citas ---
  final List<Appointment> appts = [];
  @override
  Future<List<Appointment>> appointments() async => List.of(appts);
  @override
  Future<Appointment> appointment(String id) async => appts.firstWhere((a) => a.id == id);
  @override
  Future<Appointment> createAppointment({required String moduleId, required String problem, String? details, required DateTime start, required DateTime end, String? replaces}) async {
    final a = Appointment(
      id: 'a${appts.length + 1}',
      moduleId: moduleId,
      moduleName: 'Sucursal Centro',
      businessName: 'Purificadora Lupita',
      problem: problem,
      details: details ?? '',
      windowStart: start,
      windowEnd: end,
      status: 'ASIGNADA',
      createdAt: DateTime.now(),
      assignedAt: DateTime.now(),
      acceptBy: DateTime.now().add(const Duration(minutes: 20)),
      techName: 'Mario López',
    );
    appts.add(a);
    return a;
  }

  @override
  Future<Appointment> resolveAppointment(String id) async {
    final a = appts.firstWhere((x) => x.id == id);
    final r = Appointment(id: a.id, moduleId: a.moduleId, moduleName: a.moduleName, businessName: a.businessName, problem: a.problem, windowStart: a.windowStart, windowEnd: a.windowEnd, status: 'RESUELTA', createdAt: a.createdAt, techName: a.techName);
    appts[appts.indexOf(a)] = r;
    return r;
  }

  @override
  Future<List<Appointment>> techAppointments() async => [for (final a in appts) if (a.open) a];
  final accepted = <String>[];
  @override
  Future<Appointment> acceptAppointment(String id) async {
    accepted.add(id);
    final a = appts.firstWhere((x) => x.id == id);
    final r = Appointment(id: a.id, moduleId: a.moduleId, moduleName: a.moduleName, businessName: a.businessName, problem: a.problem, windowStart: a.windowStart, windowEnd: a.windowEnd, status: 'ACEPTADA', createdAt: a.createdAt, acceptedAt: DateTime.now(), techName: a.techName);
    appts[appts.indexOf(a)] = r;
    return r;
  }
}
