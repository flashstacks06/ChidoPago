import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:permission_handler/permission_handler.dart';
import 'models.dart';

export 'models.dart' show CoinSettings;

/// Un módulo encontrado por Bluetooth (solo aparece en modo técnico).
class TechModule {
  const TechModule({required this.id, required this.name, required this.rssi, this.handle});
  final String id, name;
  final int rssi;

  /// Dato propio de la implementación (el dispositivo BLE).
  final Object? handle;

  String get signal => rssi >= -65 ? 'señal fuerte' : (rssi >= -80 ? 'señal media' : 'señal débil');
}

/// Quién es el módulo: `id` vacío = de fábrica, sin vincular. `uid` es su identificador de hardware (MAC).
class TechInfo {
  const TechInfo({required this.id, required this.uid});
  final String id, uid;
  bool get unlinked => id.isEmpty;
}

/// Lo que el módulo reporta sobre su conexión (característica ESTADO).
class TechState {
  const TechState({required this.wifi, this.ssid, this.ip, this.mqtt = false, this.link = ''});
  final String wifi; // conectado | conectando | red_no_encontrada | clave_incorrecta
  final String? ssid, ip;
  final bool mqtt;

  /// Avance de la vinculación ("Vinculando…", "Pase vencido…"); vacío si no hay.
  final String link;

  factory TechState.fromJson(Map<String, dynamic> j) => TechState(
        wifi: (j['wifi'] as String?) ?? 'conectando',
        ssid: (j['ssid'] as String?)?.isEmpty ?? true ? null : j['ssid'] as String,
        ip: (j['ip'] as String?) == '0.0.0.0' ? null : j['ip'] as String?,
        mqtt: j['mqtt'] == true,
        link: (j['link'] as String?) ?? '',
      );
}

/// Una red de 2.4 GHz que ve el módulo.
class WifiNetwork {
  const WifiNetwork({required this.ssid, required this.rssi, required this.secured});
  final String ssid;
  final int rssi;
  final bool secured;

  factory WifiNetwork.fromJson(Map<String, dynamic> j) => WifiNetwork(ssid: j['s'] as String, rssi: (j['r'] as num).toInt(), secured: j['c'] != false);

  /// De 1 a 4 barras.
  int get bars => rssi >= -55 ? 4 : (rssi >= -67 ? 3 : (rssi >= -78 ? 2 : 1));
}

class TechException implements Exception {
  TechException(this.message);
  final String message;
  @override
  String toString() => message;
}

abstract class TechSession {
  /// Código de vinculación que lee del módulo; debe coincidir con el de su pantalla.
  String get code;
  Stream<TechState> get state;
  Future<void> sendWifi(String ssid, String password);

  /// Id e identificador de hardware del módulo.
  Future<TechInfo> readInfo();

  /// Entrega al módulo el pase de vinculación (un solo uso) que dio el servidor. Solo lo acepta en modo técnico.
  Future<void> sendPase(String token);

  /// Le pide borrar sus credenciales y reiniciarse como módulo de fábrica.
  Future<void> sendUnlink();

  /// Pide al módulo que escanee y devuelve las redes de 2.4 GHz, de la más fuerte a la más débil.
  Future<List<WifiNetwork>> scanWifi();

  /// Ajustes del monedero que tiene ahora el módulo.
  Future<CoinSettings> readCoin();

  /// Los manda al módulo, que los valida, los aplica y los guarda. Devuelve lo que quedó guardado.
  Future<CoinSettings> sendCoin(CoinSettings s);
  Future<void> close();
}

abstract class TechLink {
  /// Busca módulos en modo técnico. La lista se emite completa cada vez que cambia.
  Stream<List<TechModule>> scan();
  Future<void> stopScan();
  Future<TechSession> connect(TechModule m);
}

/// Implementación real con Bluetooth LE (flutter_reactive_ble, BSD-3).
class BleTechLink implements TechLink {
  BleTechLink([FlutterReactiveBle? ble]) : _ble = ble ?? FlutterReactiveBle();
  final FlutterReactiveBle _ble;

  static final service = Uuid.parse('7a1e0001-5c3d-4b8a-9f00-c0d1c0d1aa01');
  static final _wifi = Uuid.parse('7a1e0003-5c3d-4b8a-9f00-c0d1c0d1aa01');
  static final _estado = Uuid.parse('7a1e0005-5c3d-4b8a-9f00-c0d1c0d1aa01');
  static final _vinculo = Uuid.parse('7a1e0006-5c3d-4b8a-9f00-c0d1c0d1aa01');
  static final _cmd = Uuid.parse('7a1e0004-5c3d-4b8a-9f00-c0d1c0d1aa01');
  static final _redes = Uuid.parse('7a1e0007-5c3d-4b8a-9f00-c0d1c0d1aa01');
  static final _monedero = Uuid.parse('7a1e0008-5c3d-4b8a-9f00-c0d1c0d1aa01');
  static final _pase = Uuid.parse('7a1e0009-5c3d-4b8a-9f00-c0d1c0d1aa01');
  static final _info = Uuid.parse('7a1e0002-5c3d-4b8a-9f00-c0d1c0d1aa01');

  Future<void> _ready() async {
    if (Platform.isAndroid) {
      final r = await [Permission.bluetoothScan, Permission.bluetoothConnect].request();
      if (r.values.any((s) => !s.isGranted)) throw TechException('Permite el acceso a Bluetooth en los ajustes de la app');
    }
    // En iOS el permiso se pide al primer uso; hasta entonces el estado puede ser "unknown".
    final st = await _ble.statusStream.firstWhere((s) => s != BleStatus.unknown).timeout(const Duration(seconds: 6), onTimeout: () => BleStatus.unknown);
    switch (st) {
      case BleStatus.unauthorized:
        throw TechException('Permite el acceso a Bluetooth en Ajustes > ChidoPago');
      case BleStatus.poweredOff:
        throw TechException('Enciende el Bluetooth para buscar módulos');
      case BleStatus.unsupported:
        throw TechException('Este dispositivo no tiene Bluetooth');
      case BleStatus.locationServicesDisabled:
        throw TechException('Activa la ubicación del teléfono para buscar por Bluetooth');
      default:
    }
  }

  @override
  Stream<List<TechModule>> scan() async* {
    await _ready();
    final found = <String, TechModule>{};
    await for (final d in _ble.scanForDevices(withServices: [service], scanMode: ScanMode.lowLatency)) {
      found[d.id] = TechModule(id: d.id, name: d.name.isEmpty ? 'Módulo ChidoPago' : d.name, rssi: d.rssi);
      yield (found.values.toList()..sort((a, b) => b.rssi.compareTo(a.rssi)));
    }
  }

  // El escaneo termina al cancelar la suscripción a scan().
  @override
  Future<void> stopScan() async {}

  @override
  Future<TechSession> connect(TechModule m) async {
    final connected = Completer<void>();
    late StreamSubscription<ConnectionStateUpdate> sub;
    sub = _ble.connectToDevice(id: m.id, connectionTimeout: const Duration(seconds: 12)).listen((u) {
      if (u.connectionState == DeviceConnectionState.connected && !connected.isCompleted) connected.complete();
      if (u.connectionState == DeviceConnectionState.disconnected && !connected.isCompleted) {
        connected.completeError(TechException('No se pudo conectar. Verifica que el módulo siga en modo técnico y acércate.'));
      }
    }, onError: (Object _) {
      if (!connected.isCompleted) connected.completeError(TechException('No se pudo conectar. Verifica que el módulo siga en modo técnico y acércate.'));
    });
    try {
      await connected.future;
      // Android arranca con un MTU de 23 bytes y el JSON del Wi-Fi no cabe en una escritura; iOS lo negocia solo.
      if (Platform.isAndroid) {
        try {
          await _ble.requestMtu(deviceId: m.id, mtu: 185);
        } catch (_) {}
      }
      QualifiedCharacteristic q(Uuid c) => QualifiedCharacteristic(deviceId: m.id, serviceId: service, characteristicId: c);
      final code = utf8.decode(await _ble.readCharacteristic(q(_vinculo)));
      return _BleSession(_ble, sub, code, q(_wifi), q(_estado), q(_cmd), q(_redes), q(_monedero), q(_pase), q(_info));
    } catch (e) {
      await sub.cancel();
      if (e is TechException) rethrow;
      throw TechException('Este dispositivo no es un módulo ChidoPago o se desconectó.');
    }
  }
}

class _BleSession implements TechSession {
  _BleSession(this._ble, this._conn, this.code, this._wifi, this._estado, this._cmd, this._redes, this._monedero, this._pase, this._info);
  final FlutterReactiveBle _ble;
  final StreamSubscription<ConnectionStateUpdate> _conn;
  final QualifiedCharacteristic _wifi, _estado, _cmd, _redes, _monedero, _pase, _info;
  @override
  final String code;

  @override
  Stream<TechState> get state => _ble.subscribeToCharacteristic(_estado).map((v) {
        try {
          return TechState.fromJson(jsonDecode(utf8.decode(v)) as Map<String, dynamic>);
        } catch (_) {
          return const TechState(wifi: 'conectando');
        }
      });

  @override
  Future<void> sendWifi(String ssid, String password) async {
    final value = utf8.encode(jsonEncode({'ssid': ssid, 'pass': password}));
    // En cuanto el módulo empieza a conectarse al Wi-Fi comparte la antena con el Bluetooth: los datos llegan,
    // pero la confirmación de la escritura se puede perder y aquí se ve como error. Reenviar a ciegas reinicia
    // el intento de conexión cada vez, así que antes de reenviar se pregunta al módulo si ya está en eso.
    for (var i = 0; i < 4; i++) {
      try {
        await _ble.writeCharacteristicWithResponse(_wifi, value: value);
        return;
      } catch (_) {
        await Future<void>.delayed(Duration(milliseconds: 1500 + i * 500));
        if (await _alreadyTrying(ssid)) return;
      }
    }
    throw TechException('El módulo no confirmó el Wi-Fi. Si en su pantalla dice "Conectado", ya quedó; si no, vuelve a enviarlo.');
  }

  /// ¿El módulo ya está conectado o conectándose a [ssid]? (el estado se refresca cada segundo en el módulo)
  Future<bool> _alreadyTrying(String ssid) async {
    try {
      final st = TechState.fromJson(_parse(await _ble.readCharacteristic(_estado)));
      return st.ssid == ssid && (st.wifi == 'conectado' || st.wifi == 'conectando');
    } catch (_) {
      return false;
    }
  }

  @override
  Future<TechInfo> readInfo() async {
    try {
      final j = _parse(await _ble.readCharacteristic(_info));
      return TechInfo(id: (j['id'] as String?) ?? '', uid: (j['uid'] as String?) ?? '');
    } catch (_) {
      throw TechException('No se pudo leer la información del módulo.');
    }
  }

  @override
  Future<void> sendPase(String token) async {
    try {
      await _ble.writeCharacteristicWithResponse(_pase, value: utf8.encode(token));
    } catch (_) {
      throw TechException('El módulo no aceptó el pase. ¿Sigue en modo técnico?');
    }
  }

  @override
  Future<void> sendUnlink() async {
    try {
      await _ble.writeCharacteristicWithResponse(_cmd, value: utf8.encode('desvincular'));
    } catch (_) {
      throw TechException('El servidor ya lo desvinculó, pero el módulo no respondió. Entra de nuevo a modo técnico.');
    }
  }

  Map<String, dynamic> _parse(List<int> v) => jsonDecode(utf8.decode(v)) as Map<String, dynamic>;

  @override
  Future<List<WifiNetwork>> scanWifi() async {
    try {
      final before = (_parse(await _ble.readCharacteristic(_redes))['seq'] as num?) ?? 0;
      await _ble.writeCharacteristicWithResponse(_cmd, value: utf8.encode('redes'));
      // El escaneo del módulo tarda unos segundos; "seq" cambia cuando termina.
      for (var i = 0; i < 10; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 1500));
        final j = _parse(await _ble.readCharacteristic(_redes));
        if (j['seq'] != before) {
          return [for (final r in j['redes'] as List) WifiNetwork.fromJson(r as Map<String, dynamic>)];
        }
      }
    } catch (_) {
      throw TechException('No se pudieron leer las redes del módulo. Intenta de nuevo.');
    }
    throw TechException('El módulo no respondió a la búsqueda de redes.');
  }

  @override
  Future<CoinSettings> readCoin() async {
    try {
      return CoinSettings.fromJson(_parse(await _ble.readCharacteristic(_monedero)));
    } catch (_) {
      throw TechException('No se pudieron leer los ajustes del monedero.');
    }
  }

  @override
  Future<CoinSettings> sendCoin(CoinSettings s) async {
    try {
      await _ble.writeCharacteristicWithResponse(_monedero, value: utf8.encode(jsonEncode(s.toJson())));
    } catch (_) {
      throw TechException('El módulo no aceptó los ajustes. ¿Sigue en modo técnico?');
    }
    // El módulo descarta en silencio lo inválido: se vuelve a leer para confirmar que quedó guardado.
    // Aplica los cambios desde su ciclo principal, así que se da un momento antes de leer.
    for (var i = 0; i < 4; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 400));
      final now = await readCoin();
      if (now == s) return now;
    }
    throw TechException('El módulo no confirmó los ajustes. Revisa los valores e intenta de nuevo.');
  }

  @override
  Future<void> close() => _conn.cancel();
}
