import 'dart:typed_data';
import '../core/logo.dart';
// Modelos que devuelve el backend (backend/src/dto.ts, routes/me.ts).

enum PayStatus {
  pagada('PAGADA'),
  acreditada('ACREDITADA'),
  entregada('ENTREGADA'),
  porResolver('POR_RESOLVER'),
  reembolsada('REEMBOLSADA'),
  entregadaManual('ENTREGADA_MANUAL');

  const PayStatus(this.api);
  final String api;

  static PayStatus parse(String s) =>
      PayStatus.values.firstWhere((v) => v.api == s, orElse: () => throw FormatException('estado desconocido: $s'));
}

class Payment {
  const Payment({
    required this.folio,
    required this.module,
    required this.amount,
    required this.status,
    required this.datePaid,
    this.creditPesos = 0,
    this.reason,
  });
  final int folio;
  final String module;
  final double amount;
  final PayStatus status;
  final DateTime datePaid;

  /// Pesos enteros que se mandaron como crédito al módulo (0 si no se pudo).
  final int creditPesos;

  /// Por qué quedó "por resolver" (texto del backend), si aplica.
  final String? reason;

  factory Payment.fromJson(Map<String, dynamic> j) => Payment(
        folio: j['folio'] as int,
        module: (j['module'] as String?) ?? '',
        amount: (j['amount'] as num).toDouble(),
        status: PayStatus.parse(j['status'] as String),
        datePaid: DateTime.parse(j['datePaid'] as String),
        creditPesos: (j['creditPesos'] as num?)?.toInt() ?? 0,
        reason: j['reason'] as String?,
      );
}

/// Detalle de un pago (GET /me/payments/:folio): lo de la lista más lo necesario
/// para explicar qué pasó y ubicar el pago en el banco.
class PaymentDetail {
  const PaymentDetail({
    required this.payment,
    required this.transactionId,
    required this.receivedAt,
    required this.minPesos,
    required this.maxPesos,
    this.deliveredAt,
  });
  final Payment payment;
  final String transactionId;
  final DateTime receivedAt;
  final DateTime? deliveredAt;
  final int minPesos, maxPesos;

  factory PaymentDetail.fromJson(Map<String, dynamic> j) => PaymentDetail(
        payment: Payment.fromJson(j),
        transactionId: j['transactionId'] as String,
        receivedAt: DateTime.parse(j['receivedAt'] as String),
        deliveredAt: _date(j['deliveredAt']),
        minPesos: j['minPesos'] as int,
        maxPesos: j['maxPesos'] as int,
      );
}

/// Cómo cierra el dueño un pago por resolver.
enum Resolution {
  entregado('entregado'),
  reembolsado('reembolsado');

  const Resolution(this.api);
  final String api;
}

class PaymentsPage {
  const PaymentsPage({required this.items, this.nextBefore});
  final List<Payment> items;
  final int? nextBefore;

  factory PaymentsPage.fromJson(Map<String, dynamic> j) => PaymentsPage(
        items: [for (final p in j['items'] as List) Payment.fromJson(p as Map<String, dynamic>)],
        nextBefore: j['nextBefore'] as int?,
      );
}

class ModuleInfo {
  const ModuleInfo({
    required this.id,
    required this.name,
    required this.online,
    required this.todayTotal,
    required this.todayPayments,
    required this.minPesos,
    required this.maxPesos,
    this.statusAt,
    this.lastPaymentAt,
    this.hourly = const [],
    this.qrString,
    this.concept,
    this.location = '',
    this.display = const DisplaySettings(),
    this.active = true,
  });
  final String id, name;

  /// false: un técnico lo desvinculó; conserva el historial pero ya no cobra con CoDi.
  final bool active;

  /// Nombre de ubicación que puso el dueño; si no hay, se muestra el del negocio.
  final String location;
  String get title => location.isEmpty ? name : location;

  /// Cómo se ve su pantalla (solo en el detalle).
  final DisplaySettings display;
  final bool online;
  final DateTime? statusAt, lastPaymentAt;
  final double todayTotal;
  final int todayPayments, minPesos, maxPesos;
  final List<double> hourly; // 0..1, solo en el detalle
  final String? qrString, concept;

  factory ModuleInfo.fromJson(Map<String, dynamic> j) => ModuleInfo(
        active: (j['active'] as bool?) ?? true,
        id: j['id'] as String,
        name: j['name'] as String,
        online: j['online'] as bool,
        statusAt: _date(j['statusAt']),
        lastPaymentAt: _date(j['lastPaymentAt']),
        todayTotal: (j['todayTotal'] as num).toDouble(),
        todayPayments: j['todayPayments'] as int,
        minPesos: j['minPesos'] as int,
        maxPesos: j['maxPesos'] as int,
        hourly: [for (final v in (j['hourly'] as List?) ?? const []) (v as num).toDouble()],
        qrString: j['qrString'] as String?,
        concept: j['concept'] as String?,
        location: (j['location'] as String?) ?? '',
        display: DisplaySettings.fromJson(j),
      );
}

/// Cómo va la cuenta de banco del negocio en pey.
enum BankStatus {
  none,
  pending,
  processing,
  active,
  error;

  static BankStatus parse(String? s) => BankStatus.values.firstWhere((v) => v.name.toUpperCase() == s, orElse: () => BankStatus.pending);
}

class BankAccount {
  const BankAccount({required this.status, this.holder, this.last4, this.error});
  final BankStatus status;
  final String? holder, last4, error;
  bool get needsForm => status == BankStatus.none || status == BankStatus.error;

  factory BankAccount.fromJson(Map<String, dynamic> j) => BankAccount(
        status: BankStatus.parse(j['status'] as String?),
        holder: j['holder'] as String?,
        last4: j['last4'] as String?,
        error: j['error'] as String?,
      );
}

class Today {
  const Today({required this.business, required this.businessNumber, required this.total, required this.count, required this.average, required this.toResolve, this.bankStatus = BankStatus.active, this.yesterday = 0, this.best30 = 0});
  final BankStatus bankStatus;
  final String business, businessNumber;
  final double total, average;
  final int count, toResolve;

  /// Lo cobrado ayer y el mejor día de los últimos 30 (el garrafón lleno). 0 si el servidor aún no los manda.
  final double yesterday, best30;

  factory Today.fromJson(Map<String, dynamic> j) => Today(
        business: j['business'] as String,
        businessNumber: j['businessNumber'] as String,
        total: (j['total'] as num).toDouble(),
        count: j['count'] as int,
        average: (j['average'] as num).toDouble(),
        toResolve: j['toResolve'] as int,
        yesterday: (j['yesterday'] as num?)?.toDouble() ?? 0,
        best30: (j['best30'] as num?)?.toDouble() ?? 0,
        bankStatus: j['bankStatus'] == null ? BankStatus.active : BankStatus.parse(j['bankStatus'] as String),
      );
}

DateTime? _date(Object? v) => v == null ? null : DateTime.parse(v as String);

/// Ajustes del monedero que el módulo aplica a la señal hacia la máquina (característica MONEDERO).
class CoinSettings {
  const CoinSettings({required this.onMs, required this.offMs, required this.nc});

  /// Mismos límites que el firmware (coin_settings.h): él descarta lo que quede fuera.
  static const minMs = 20, maxMs = 1000;

  final int onMs, offMs;

  /// false = NA (el pulso cierra el contacto); true = NC (el pulso lo abre).
  final bool nc;

  factory CoinSettings.fromJson(Map<String, dynamic> j) =>
      CoinSettings(onMs: (j['on'] as num).toInt(), offMs: (j['off'] as num).toInt(), nc: j['nc'] == true);
  Map<String, dynamic> toJson() => {'on': onMs, 'off': offMs, 'nc': nc};

  CoinSettings copyWith({int? onMs, int? offMs, bool? nc}) => CoinSettings(onMs: onMs ?? this.onMs, offMs: offMs ?? this.offMs, nc: nc ?? this.nc);

  @override
  bool operator ==(Object other) => other is CoinSettings && other.onMs == onMs && other.offMs == offMs && other.nc == nc;
  @override
  int get hashCode => Object.hash(onMs, offMs, nc);
}

/// Pantalla del módulo: logo propio (null = el genérico), color de acento y subtítulo.
class DisplaySettings {
  const DisplaySettings({this.logo, this.accent = 0x0277BD, this.tagline = '', this.darkAuto = false, this.darkFrom = 20, this.darkTo = 6});

  /// Colores que se ofrecen (todos legibles sobre el fondo blanco de la pantalla).
  static const palette = [0x0277BD, 0x1B7F3B, 0xA04A00, 0x6A1B9A, 0xC62828, 0x10212E];
  static const maxTagline = 40;

  final Uint8List? logo;
  final int accent; // 0xRRGGBB
  final String tagline;

  /// Modo oscuro automático del Inicio: activo y horas de inicio y fin (0-23, hora local del módulo).
  final bool darkAuto;
  final int darkFrom, darkTo;

  DisplaySettings copyWith({Uint8List? logo, bool clearLogo = false, int? accent, String? tagline, bool? darkAuto, int? darkFrom, int? darkTo}) =>
      DisplaySettings(
        logo: clearLogo ? null : (logo ?? this.logo),
        accent: accent ?? this.accent,
        tagline: tagline ?? this.tagline,
        darkAuto: darkAuto ?? this.darkAuto,
        darkFrom: darkFrom ?? this.darkFrom,
        darkTo: darkTo ?? this.darkTo,
      );

  static String hex(int rgb) => '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';

  factory DisplaySettings.fromJson(Map<String, dynamic> j) => DisplaySettings(
        logo: logoFromBase64(j['logo'] as String?),
        accent: int.tryParse(((j['accent'] as String?) ?? '#0277BD').replaceFirst('#', ''), radix: 16) ?? 0x0277BD,
        tagline: (j['tagline'] as String?) ?? '',
        darkAuto: (j['darkAuto'] as bool?) ?? false,
        darkFrom: (j['darkFrom'] as int?) ?? 20,
        darkTo: (j['darkTo'] as int?) ?? 6,
      );

  Map<String, dynamic> toJson() => {
        'logo': logo == null ? null : logoToBase64(logo!),
        'accent': hex(accent),
        'tagline': tagline.trim().isEmpty ? null : tagline.trim(),
        'darkAuto': darkAuto,
        'darkFrom': darkFrom,
        'darkTo': darkTo,
      };

  @override
  bool operator ==(Object other) =>
      other is DisplaySettings && other.accent == accent &&
      other.tagline.trim() == tagline.trim() &&
      other.darkAuto == darkAuto &&
      other.darkFrom == darkFrom &&
      other.darkTo == darkTo &&
      _sameBits(other.logo, logo);
  @override
  int get hashCode => Object.hash(accent, tagline.trim(), darkAuto, darkFrom, darkTo, logo == null ? 0 : Object.hashAll(logo!));

  static bool _sameBits(Uint8List? a, Uint8List? b) {
    if (a == null || b == null) return a == b;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// Quién inició sesión. El rol decide qué pantallas ve: dueño o técnico.
class Profile {
  const Profile({required this.email, required this.businessName, required this.businessNumber, required this.isTech, this.name = ''});
  final String email, businessName, businessNumber;

  /// Nombre de la persona (vacío si aún no lo ha puesto).
  final String name;
  String get displayName => name.isNotEmpty ? name : businessName;
  final bool isTech;

  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
        email: j['email'] as String,
        businessName: j['businessName'] as String,
        businessNumber: j['businessNumber'] as String,
        isTech: j['role'] == 'TECH',
        name: (j['name'] as String?) ?? '',
      );

  Map<String, dynamic> toJson() => {'email': email, 'businessName': businessName, 'businessNumber': businessNumber, 'role': isTech ? 'TECH' : 'OWNER', 'name': name};
}

/// Un módulo visto por el técnico: cualquiera de la red, con los ajustes de su monedero.
class ManagedModule {
  const ManagedModule({
    required this.id,
    required this.name,
    required this.online,
    required this.minPesos,
    required this.maxPesos,
    required this.coin,
    this.configVersion = 1,
    this.configPublished = true,
    this.businessNumber,
    this.businessName,
    this.display = const DisplaySettings(),
  });
  final String id, name;
  final bool online;
  final int minPesos, maxPesos, configVersion;

  /// Dueño del módulo (null si todavía no está vinculado a un negocio).
  final String? businessNumber, businessName;
  final DisplaySettings display;
  final CoinSettings coin;

  /// Solo en la respuesta de un cambio: false si el servidor no pudo avisar al módulo (se puede reintentar).
  final bool configPublished;

  factory ManagedModule.fromJson(Map<String, dynamic> j) => ManagedModule(
        id: j['id'] as String,
        name: j['name'] as String,
        online: j['online'] as bool,
        minPesos: j['minPesos'] as int,
        maxPesos: j['maxPesos'] as int,
        configVersion: (j['configVersion'] as num?)?.toInt() ?? 1,
        coin: CoinSettings(onMs: (j['pulseOnMs'] as num).toInt(), offMs: (j['pulseOffMs'] as num).toInt(), nc: j['coinNc'] == true),
        configPublished: j['configPublished'] != false,
        businessNumber: j['businessNumber'] as String?,
        businessName: j['businessName'] as String?,
        display: DisplaySettings.fromJson(j),
      );
}

/// Problemas que el dueño puede reportar al pedir una visita.
const appointmentProblems = {
  'pago_sin_agua': 'Pagan con CoDi y no da agua',
  'pantalla': 'La pantalla no enciende',
  'internet': 'Dice que no hay internet',
  'otro': 'Otro problema',
};

/// Visita técnica por un problema de un módulo.
class Appointment {
  const Appointment({
    required this.id,
    required this.moduleId,
    required this.moduleName,
    required this.businessName,
    required this.problem,
    required this.windowStart,
    required this.windowEnd,
    required this.status,
    required this.createdAt,
    this.details = '',
    this.assignedAt,
    this.acceptedAt,
    this.acceptBy,
    this.techName,
    this.pendingPayments = 0,
  });
  final String id, moduleId, moduleName, businessName, problem, status, details;
  final DateTime windowStart, windowEnd, createdAt;
  final DateTime? assignedAt, acceptedAt, acceptBy;
  final String? techName;
  final int pendingPayments;

  bool get open => status == 'ASIGNADA' || status == 'ACEPTADA';
  bool get accepted => status == 'ACEPTADA';
  String get problemText => appointmentProblems[problem] ?? 'Otro problema';

  factory Appointment.fromJson(Map<String, dynamic> j) {
    DateTime? d(String k) => j[k] == null ? null : DateTime.parse(j[k] as String);
    return Appointment(
      id: j['id'] as String,
      moduleId: j['moduleId'] as String,
      moduleName: j['moduleName'] as String,
      businessName: j['businessName'] as String,
      problem: j['problem'] as String,
      details: (j['details'] as String?) ?? '',
      windowStart: DateTime.parse(j['windowStart'] as String),
      windowEnd: DateTime.parse(j['windowEnd'] as String),
      status: j['status'] as String,
      createdAt: DateTime.parse(j['createdAt'] as String),
      assignedAt: d('assignedAt'),
      acceptedAt: d('acceptedAt'),
      acceptBy: d('acceptBy'),
      techName: j['techName'] as String?,
      pendingPayments: (j['pendingPayments'] as num?)?.toInt() ?? 0,
    );
  }
}
