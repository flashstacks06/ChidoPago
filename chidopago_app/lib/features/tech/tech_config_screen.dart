import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/tech_link.dart';
import '../../state/app_state.dart';
import '../auth/auth_scaffold.dart';
import 'coin_editor.dart';

/// El código se muestra igual que en la pantalla del módulo: mayúsculas y en dos grupos ("4F2A 91C3").
String formatCode(String c) {
  final u = c.toUpperCase();
  return u.length == 8 ? '${u.substring(0, 4)} ${u.substring(4)}' : u;
}

/// Texto para cada estado de Wi-Fi que reporta el módulo.
({String text, bool ok, bool failed}) wifiMessage(TechState s, {bool unlinked = false}) => switch (s.wifi) {
      // Un módulo sin vincular no tiene clave del servidor: con el Wi-Fi basta, falta vincularlo.
      'conectado' when unlinked => (text: 'Conectado a ${s.ssid ?? 'la red'}. Ahora vincúlalo a un negocio, abajo.', ok: true, failed: false),
      'conectado' when s.mqtt => (text: 'Conectado a ${s.ssid ?? 'la red'} y al servidor. El módulo ya está en línea.', ok: true, failed: false),
      'conectado' => (text: 'Conectado a ${s.ssid ?? 'la red'}. Conectando al servidor…', ok: false, failed: false),
      'clave_incorrecta' => (text: 'La contraseña no es correcta. Revísala y vuelve a enviarla.', ok: false, failed: true),
      'red_no_encontrada' => (text: 'No se encontró la red. Debe ser de 2.4 GHz y estar cerca del módulo.', ok: false, failed: true),
      _ => (text: 'Conectando a la red…', ok: false, failed: false),
    };

/// Modo técnico, paso 2: conectar, comprobar el código y mandar el Wi-Fi.
class TechConfigScreen extends StatefulWidget {
  const TechConfigScreen({super.key, required this.link, required this.module});
  final TechLink link;
  final TechModule module;
  @override
  State<TechConfigScreen> createState() => _TechConfigScreenState();
}

class _TechConfigScreenState extends State<TechConfigScreen> with SubmitState {
  TechSession? _session;
  String? _connectError;
  bool _verified = false, _sent = false;
  TechState? _state;
  TechInfo? _info; // null hasta leerlo; con id vacío el módulo está de fábrica
  bool _linkSent = false, _unlinked = false;
  String? _unlinkError;
  String? _pendingSsid; // la última red enviada, hasta que el módulo confirme que se conectó
  final _business = TextEditingController();
  StreamSubscription<TechState>? _sub;
  final _ssid = TextEditingController();
  final _pass = TextEditingController();
  List<WifiNetwork>? _networks;
  String? _networksError;
  WifiNetwork? _picked;
  bool _manual = false, _scanning = false;

  @override
  void initState() {
    super.initState();
    _connect();
  }

  Future<void> _connect() async {
    setState(() { _connectError = null; _session = null; });
    try {
      final s = await widget.link.connect(widget.module);
      if (!mounted) { await s.close(); return; }
      setState(() => _session = s);
      s.readInfo().then((i) { if (mounted) setState(() => _info = i); }, onError: (_) {});
      _scan();
      _sub = s.state.listen((st) {
        if (!mounted) return;
        setState(() {
          _state = st;
          // El Bluetooth puede reportar error aunque el módulo sí haya recibido la red: manda lo que dice el módulo.
          if (_pendingSsid != null && st.wifi == 'conectado' && st.ssid == _pendingSsid) {
            _sent = true;
            error = null;
            _pendingSsid = null;
          }
        });
      }, onError: (_) {});
    } catch (e) {
      if (mounted) setState(() => _connectError = '$e');
    }
  }

  // Por Bluetooth se guarda directo en el módulo. Si quien instala es un técnico con sesión, el servidor
  // también se entera (mismo valor, sube la versión): así no queda con un ajuste viejo.
  Future<CoinSettings> _saveCoin(CoinSettings s) async {
    final saved = await _session!.sendCoin(s);
    _syncCoinToServer(saved);
    return saved;
  }

  Future<void> _syncCoinToServer(CoinSettings saved) async {
    final app = context.app;
    final name = widget.module.name;
    if (!app.isTech || !name.startsWith('ChidoPago-')) return;
    final messenger = ScaffoldMessenger.of(context);
    String msg;
    try {
      await app.repo.setCoin(name.substring('ChidoPago-'.length), saved);
      msg = 'El servidor también quedó actualizado.';
    } catch (_) {
      msg = 'Guardado en el módulo, pero no se pudo avisar al servidor. Repite el cambio con internet.';
    }
    messenger.showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _scan() async {
    setState(() { _scanning = true; _networksError = null; });
    try {
      final l = await _session!.scanWifi();
      if (mounted) setState(() { _networks = l; _scanning = false; if (_picked != null && !l.any((n) => n.ssid == _picked!.ssid)) _picked = null; });
    } catch (e) {
      if (mounted) setState(() { _networksError = '$e'; _scanning = false; });
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _session?.close();
    _ssid.dispose();
    _pass.dispose();
    _business.dispose();
    super.dispose();
  }

  Future<void> _link() async {
    final n = _business.text.trim().toUpperCase();
    if (!RegExp(r'^CP-\d{5}$').hasMatch(n)) {
      setState(() => error = 'El número de negocio se ve así: CP-48213');
      return;
    }
    await submit(() async {
      final token = await context.repo.claimModule(deviceUid: _info!.uid, businessNumber: n);
      await _session!.sendPase(token);
      if (mounted) setState(() { busy = false; _linkSent = true; });
    });
  }

  Future<void> _unlink() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Desvincular este módulo?'),
        content: const Text('Dejará de cobrar con CoDi y quedará solo con monedas. El historial se conserva. Para usarlo otra vez hay que vincularlo en persona.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Desvincular')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _unlinkError = null);
    try {
      await context.repo.unlinkModule(_info!.id);
      await _session!.sendUnlink();
      if (mounted) setState(() => _unlinked = true);
    } catch (e) {
      if (mounted) setState(() => _unlinkError = '$e');
    }
  }

  Future<void> _send() async {
    final ssid = _manual ? _ssid.text.trim() : (_picked?.ssid ?? '');
    if (ssid.isEmpty) {
      setState(() => error = _manual ? 'Escribe el nombre de la red' : 'Elige una red de la lista');
      return;
    }
    _pendingSsid = ssid;
    await submit(() async {
      await _session!.sendWifi(ssid, _pass.text);
      if (mounted) setState(() { busy = false; _sent = true; _state = const TechState(wifi: 'conectando'); });
    });
  }

  @override
  Widget build(BuildContext context) {
    final linked = _session != null;
    return Scaffold(
      backgroundColor: C.techBg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            InkWell(
              onTap: () => context.pop(),
              child: Semantics(
                button: true,
                label: 'Volver',
                excludeSemantics: true,
                child: SizedBox(
                  height: 44,
                  child: Row(children: [
                    Icon(Icons.chevron_left_rounded, size: 34, color: C.text),
                    const SizedBox(width: 6),
                    Expanded(child: Text(widget.module.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.2))),
                  ]),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 34, top: 2),
              child: Row(children: [
                Led(on: linked, color: linked ? C.techBlue : C.gray),
                const SizedBox(width: 12),
                Flexible(child: Text(linked ? 'Conectado por Bluetooth' : (_connectError != null ? 'Sin conexión' : 'Conectando…'), style: TextStyle(fontSize: 14, color: C.text2))),
              ]),
            ),
            const SizedBox(height: 18),
            _body(),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_connectError != null) {
      return Column(children: [
        _Note(icon: Icons.error_outline, color: C.warn, bg: C.warnBg, title: 'No se pudo conectar', detail: _connectError!),
        const SizedBox(height: 14),
        SizedBox(width: double.infinity, height: 48, child: OutlinedButton(onPressed: _connect, child: const Text('Reintentar'))),
      ]);
    }
    if (_session == null) return const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()));

    if (!_verified) return _verify();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: const Color(0xFF133524), border: Border.all(color: const Color(0xFF1F5A3A)), borderRadius: BorderRadius.circular(10)),
        child: Row(children: [
          Icon(Icons.check_circle_rounded, color: C.ok, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Código verificado', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              Text.rich(TextSpan(children: [
                const TextSpan(text: 'Coincide con la pantalla: '),
                TextSpan(text: formatCode(_session!.code), style: TextStyle(fontWeight: FontWeight.w700, color: C.text, letterSpacing: 1, fontFeatures: tabular)),
              ]), style: TextStyle(fontSize: 13, color: C.text2)),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 22),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Wi-Fi del negocio', style: Txt.section),
          const SizedBox(height: 4),
          Text('Estas son las redes que ve el módulo, solo 2.4 GHz. Elige una y escribe su contraseña.', style: Txt.body2),
          const SizedBox(height: 8),
          _networkPicker(),
          if (_manual || (_picked?.secured ?? true)) LabeledField(label: 'Contraseña de la red', controller: _pass, obscure: true, onSubmit: _send),
          errorText(),
          const SizedBox(height: 14),
          _TechButton(label: _sent ? 'Enviar de nuevo' : 'Enviar al módulo', busy: busy, onPressed: _send),
        ],
      ),
      if (_sent && _state != null) ...[const SizedBox(height: 14), _Status(state: _state!, unlinked: _info?.unlinked ?? false)],
      if (_info?.unlinked ?? false) ...[
        const SizedBox(height: 14),
        const SizedBox(height: 12),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Vincular a un negocio', style: Txt.section),
            const SizedBox(height: 4),
            Text('Escribe el número de negocio del dueño. El módulo recibe su propia clave del servidor.', style: Txt.body2),
            const SizedBox(height: 14),
            LabeledField(label: 'Número de negocio (CP-12345)', controller: _business, onSubmit: _link),
            if (_linkSent)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(_state?.link.isNotEmpty ?? false ? _state!.link : 'Pase enviado. El módulo se vincula y se reinicia solo; después aparece en "Módulos de la red".',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.ok)),
              ),
            errorText(),
            _TechButton(label: _linkSent ? 'Vincular de nuevo' : 'Vincular', busy: busy, onPressed: _link),
        ]),
      ],
      const SizedBox(height: 14),
      CoinEditor(load: _session!.readCoin, save: _saveCoin),
      if (context.app.isTech && (_info?.id.isNotEmpty ?? false)) ...[
        const SizedBox(height: 20),
        if (_unlinked)
          Text('Desvinculado. El módulo se reinicia como nuevo.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.ok))
        else
          TextButton(onPressed: _unlink, child: Text('Desvincular módulo', style: TextStyle(fontWeight: FontWeight.w600, color: C.warn))),
        if (_unlinkError != null) Text(_unlinkError!, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: C.warn)),
      ],
    ]);
  }

  Widget _networkPicker() {
    if (_manual) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        LabeledField(label: 'Nombre de la red', controller: _ssid, action: TextInputAction.next),
        TextButton(onPressed: () => setState(() => _manual = false), child: const Text('Elegir de la lista')),
      ]);
    }
    final nets = _networks;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text('Redes cerca del módulo', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.text2))),
          if (_scanning)
            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
          else
            IconButton(onPressed: _scan, icon: const Icon(Icons.refresh, size: 20), tooltip: 'Buscar redes de nuevo', visualDensity: VisualDensity.compact),
        ]),
        const SizedBox(height: 6),
        if (nets == null && _networksError == null)
          Padding(padding: const EdgeInsets.symmetric(vertical: 16), child: Text('El módulo está buscando redes…', style: TextStyle(color: C.text2)))
        else if (_networksError != null)
          Text(_networksError!, style: TextStyle(color: C.warn, fontSize: 13))
        else if (nets!.isEmpty)
          Text('El módulo no vio ninguna red de 2.4 GHz. Acércalo al router y busca de nuevo.', style: TextStyle(color: C.text2, fontSize: 13))
        else
          for (final n in nets) _NetworkTile(n: n, selected: _picked?.ssid == n.ssid, onTap: () => setState(() { _picked = n; error = null; })),
        TextButton(onPressed: () => setState(() => _manual = true), child: const Text('Mi red no aparece · escribirla')),
      ]),
    );
  }

  Widget _verify() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Box(
          child: Column(children: [
            Text('Código de vinculación', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.text2)),
            const SizedBox(height: 8),
            Semantics(label: 'Código ${formatCode(_session!.code).replaceAll(' ', '').split('').join(' ')}', excludeSemantics: true,
                child: Text(formatCode(_session!.code), style: Txt.money(44, color: C.coin, ls: 3))),
            const SizedBox(height: 10),
            Text('¿Es el mismo código que ves en la pantalla del módulo?', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: C.text2, height: 1.35)),
          ]),
        ),
        const SizedBox(height: 14),
        SizedBox(height: 52, child: FilledButton(
          onPressed: () => setState(() => _verified = true),
          style: FilledButton.styleFrom(backgroundColor: C.coin, foregroundColor: C.ink, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
          child: const Text('Sí, coincide', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        )),
        const SizedBox(height: 10),
        SizedBox(height: 48, child: OutlinedButton(
          onPressed: () => context.pop(),
          style: OutlinedButton.styleFrom(side: BorderSide(color: C.border2), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
          child: Text('No coincide · volver', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: C.warn)),
        )),
      ]);
}

class _NetworkTile extends StatelessWidget {
  const _NetworkTile({required this.n, required this.selected, required this.onTap});
  final WifiNetwork n;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        label: '${n.ssid}, ${n.secured ? 'con contraseña' : 'abierta'}',
        excludeSemantics: true,
        child: InkWell(
          onTap: onTap,
          child: Container(
            height: 54,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(color: selected ? C.techSurface : null, border: Border(bottom: BorderSide(color: C.techLine))),
            child: Row(children: [
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: selected ? C.coin : const Color(0xFF35566A), width: selected ? 6 : 2)),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(n.ssid, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: selected ? FontWeight.w700 : FontWeight.w500))),
              Icon([Icons.network_wifi_1_bar, Icons.network_wifi_1_bar, Icons.network_wifi_2_bar, Icons.network_wifi_3_bar, Icons.wifi][n.bars], size: 22, color: C.text2),
              if (n.secured) ...[const SizedBox(width: 10), Icon(Icons.lock_outline, size: 18, color: C.text2)],
            ]),
          ),
        ),
      );
}

/// Botón principal del taller: amarillo con texto oscuro.
class _TechButton extends StatelessWidget {
  const _TechButton({required this.label, required this.busy, required this.onPressed});
  final String label;
  final bool busy;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 54,
        child: FilledButton(
          onPressed: busy ? null : onPressed,
          style: FilledButton.styleFrom(backgroundColor: C.coin, foregroundColor: C.ink, disabledBackgroundColor: C.coin.withValues(alpha: .4), textStyle: const TextStyle(fontFamily: 'Archivo', fontSize: 17, fontWeight: FontWeight.w700)),
          child: busy ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: C.ink)) : Text(label),
        ),
      );
}

class _Status extends StatelessWidget {
  const _Status({required this.state, required this.unlinked});
  final TechState state;
  final bool unlinked;
  @override
  Widget build(BuildContext context) {
    final m = wifiMessage(state, unlinked: unlinked);
    final working = !m.ok && !m.failed;
    return Semantics(
      liveRegion: true,
      child: _Note(
        icon: m.ok ? Icons.check : (m.failed ? Icons.priority_high : Icons.sync),
        color: m.ok ? C.ok : (m.failed ? C.warn : C.link),
        bg: m.ok ? C.okBg : (m.failed ? C.warnBg : C.accentSoft),
        title: m.ok ? 'Listo' : (m.failed ? 'No se pudo conectar' : 'Conectando'),
        detail: m.text,
        spinner: working,
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.color, required this.bg, required this.title, required this.detail, this.spinner = false});
  final IconData icon;
  final Color color, bg;
  final String title, detail;
  final bool spinner;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          spinner
              ? SizedBox(width: 24, height: 24, child: Padding(padding: const EdgeInsets.all(3), child: CircularProgressIndicator(strokeWidth: 2.4, color: color)))
              : Container(width: 24, height: 24, decoration: BoxDecoration(color: color, shape: BoxShape.circle), child: Icon(icon, size: 15, color: C.dark ? C.bg : Colors.white)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: C.text)),
              const SizedBox(height: 2),
              Text(detail, style: TextStyle(fontSize: 12, color: C.text2, height: 1.3)),
            ]),
          ),
        ]),
      );
}
