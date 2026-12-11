import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/person.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/tech_link.dart';
import '../../core/island.dart';
import '../../state/app_state.dart';

/// Isla del técnico: Cerca, Citas, Red y Cuenta.
Widget techIsland({required int selected, required ValueChanged<int> onTap}) => Island(
      techMode: true,
      selected: selected,
      onTap: onTap,
      items: const [
        IslandItem(Icons.bluetooth_searching_rounded, 'Cerca'),
        IslandItem(Icons.event_note_outlined, 'Citas'),
        IslandItem(Icons.cell_tower_rounded, 'Red'),
        IslandItem(Icons.person_outline, 'Cuenta'),
      ],
    );

/// Quién eres y Salir.
void techAccountSheet(BuildContext context) {
  final app = context.app;
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (c) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (app.profile != null) PersonHeader(profile: app.profile!),
        const SizedBox(height: 18),
        OutlinedButton.icon(
          onPressed: () {
            Navigator.of(c).pop();
            app.logout();
          },
          style: OutlinedButton.styleFrom(foregroundColor: C.warn),
          icon: const Icon(Icons.logout_rounded, size: 20),
          label: const Text('Salir'),
        ),
      ]),
    ),
  );
}

/// Inicio del técnico: módulos cerca por Bluetooth (instalar) y módulos de la red (a distancia, con internet).
class TechScanScreen extends StatefulWidget {
  const TechScanScreen({super.key, required this.link});
  final TechLink link;
  @override
  State<TechScanScreen> createState() => _TechScanScreenState();
}

class _TechScanScreenState extends State<TechScanScreen> {
  StreamSubscription<List<TechModule>>? _sub;
  List<TechModule> _found = [];
  String? _error;
  bool _scanning = true;
  final _query = TextEditingController();
  List<ManagedModule>? _network;
  String? _networkError;

  @override
  void initState() {
    super.initState();
    _start();
    _loadNetwork();
  }

  Future<void> _loadNetwork() async {
    setState(() => _networkError = null);
    try {
      final l = await context.repo.techModules();
      if (mounted) setState(() => _network = l);
    } catch (e) {
      if (mounted) setState(() => _networkError = '$e');
    }
  }

  // Después del alta se recarga la lista y se abre el módulo nuevo para configurarlo.
  Future<void> _newModule() async {
    final m = await context.push<ManagedModule>('/tecnico/nuevo');
    if (m == null || !mounted) return;
    await _loadNetwork();
    if (mounted) context.push('/tecnico/modulo-remoto', extra: m);
  }

  // Busca por número de módulo (cp-0001), nombre o número de negocio del dueño (CP-48213).
  List<ManagedModule> get _matches {
    final q = _query.text.trim().toLowerCase();
    final all = _network ?? const <ManagedModule>[];
    if (q.isEmpty) return all;
    return [for (final m in all) if (m.id.toLowerCase().contains(q) || m.name.toLowerCase().contains(q) || (m.businessNumber ?? '').toLowerCase().contains(q)) m];
  }

  void _start() {
    _sub?.cancel();
    setState(() { _error = null; _scanning = true; });
    _sub = widget.link.scan().listen(
      (l) { if (mounted) setState(() => _found = l); },
      onError: (Object e) { if (mounted) setState(() { _error = '$e'; _scanning = false; }); },
      onDone: () { if (mounted) setState(() => _scanning = false); },
    );
  }

  @override
  void dispose() {
    _query.dispose();
    _sub?.cancel();
    super.dispose();
  }

  final _redKey = GlobalKey();
  final _scroll = ScrollController();
  int _tab = 0;

  void _goTab(int i) {
    if (i == 1) {
      context.go('/tecnico/citas');
      return;
    }
    if (i == 3) {
      techAccountSheet(context);
      return;
    }
    setState(() => _tab = i);
    if (i == 0) {
      _scroll.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    } else if (_redKey.currentContext != null) {
      Scrollable.ensureVisible(_redKey.currentContext!, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.app.profile;
    return Scaffold(
      extendBody: true,
      backgroundColor: C.techBg,
      bottomNavigationBar: techIsland(selected: _tab == 0 ? 0 : 2, onTap: _goTab),
      body: SafeArea(
        bottom: false,
        child: ListView(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
          children: [
            Semantics(header: true, child: Text('Módulos cerca', style: Txt.title)),
            if (profile != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: C.coin, borderRadius: BorderRadius.circular(4)),
                    child: const Text('Técnico', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.ink)),
                  ),
                  const SizedBox(width: 10),
                  Flexible(child: Text(profile.displayName, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: C.text2))),
                  const SizedBox(width: 10),
                  Text(profile.businessNumber, style: TextStyle(fontSize: 14, color: C.text2, fontFeatures: tabular)),
                ]),
              ),
            _Radar(scanning: _scanning, error: _error, count: _found.length, onRetry: _start),
            const SizedBox(height: 22),
            _SectionHead('Encontrados', _found.isEmpty ? null : (_found.length == 1 ? '1 módulo' : '${_found.length} módulos')),
            if (_found.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Text(_scanning ? 'Aún no se ve ningún módulo.' : 'No se encontró ningún módulo.', style: TextStyle(color: C.text2)),
              )
            else
              for (final m in _found) _ModuleTile(m: m),
            SizedBox(key: _redKey, height: 22),
            Text('Módulos de la red', style: Txt.section),
            const SizedBox(height: 4),
            Text('A distancia, con internet: cobro de prueba y ajustes del monedero.', style: Txt.body2),
            const SizedBox(height: 12),
            SizedBox(
              height: 54,
              child: FilledButton.icon(
                onPressed: _newModule,
                style: FilledButton.styleFrom(backgroundColor: C.coin, foregroundColor: C.ink, textStyle: const TextStyle(fontFamily: 'Archivo', fontSize: 17, fontWeight: FontWeight.w700)),
                icon: const Icon(Icons.add, size: 20),
                label: const Text('Dar de alta un módulo nuevo'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _query,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Número de módulo o de negocio'),
            ),
            const SizedBox(height: 6),
            if (_networkError != null) ...[
              Text(_networkError!, style: TextStyle(color: C.warn, fontSize: 13)),
              TextButton(onPressed: _loadNetwork, child: const Text('Reintentar')),
            ] else if (_network == null)
              const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
            else if (_matches.isEmpty)
              Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text(_query.text.isEmpty ? 'Todavía no hay módulos dados de alta.' : 'No hay módulos con ese número.', style: TextStyle(color: C.text2)))
            else
              for (final m in _matches) _NetworkTile(m: m, onBack: _loadNetwork),
          ],
        ),
      ),
    );
  }
}

class _SectionHead extends StatelessWidget {
  const _SectionHead(this.title, this.trailing);
  final String title;
  final String? trailing;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: C.techLine))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Expanded(child: Text(title, style: Txt.section)),
          if (trailing != null) Text(trailing!, style: TextStyle(fontSize: 14, color: C.text2)),
        ]),
      );
}

/// Radar de búsqueda: anillos, los módulos vistos como puntos y el botón de Bluetooth al centro.
class _Radar extends StatelessWidget {
  const _Radar({required this.scanning, required this.error, required this.count, required this.onRetry});
  final bool scanning;
  final String? error;
  final int count;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final failed = error != null;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(children: [
        SizedBox(width: 200, height: 200, child: CustomPaint(painter: _RadarPainter(failed: failed, dots: count))),
        const SizedBox(height: 2),
        Text(failed ? 'No se pudo buscar' : (scanning ? 'Buscando por Bluetooth' : 'Búsqueda terminada'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 290),
          child: Text(failed ? error! : 'En el módulo, mantén presionado el botón interno 5 segundos para entrar a modo técnico.',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 14, height: 1.4, color: C.text2)),
        ),
        if (failed || !scanning) ...[
          const SizedBox(height: 10),
          OutlinedButton(onPressed: onRetry, child: const Text('Buscar de nuevo')),
        ],
      ]),
    );
  }
}

class _RadarPainter extends CustomPainter {
  const _RadarPainter({required this.failed, required this.dots});
  final bool failed;
  final int dots;
  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 200;
    Offset o(double x, double y) => Offset(x * k, y * k);
    final ring = Paint()..style = PaintingStyle.stroke..strokeWidth = 2 * k;
    canvas.drawCircle(o(100, 100), 92 * k, ring..color = C.techLine);
    canvas.drawCircle(o(100, 100), 64 * k, ring..color = C.techLine);
    canvas.drawCircle(o(100, 100), 38 * k, ring..color = const Color(0xFF35566A));
    if (!failed) {
      final sweep = Paint()..style = PaintingStyle.stroke..strokeWidth = 3 * k..strokeCap = StrokeCap.round..color = C.techBlue;
      canvas.drawArc(Rect.fromCircle(center: o(100, 100), radius: 92 * k), -1.5708, 1.5708, false, sweep);
      final fill = Paint()..color = C.techBlue;
      if (dots >= 1) {
        canvas.drawCircle(o(52, 60), 7 * k, fill);
        canvas.drawCircle(o(52, 60), 13 * k, Paint()..style = PaintingStyle.stroke..strokeWidth = 2 * k..color = C.techBlue.withValues(alpha: .4));
      }
      if (dots >= 2) canvas.drawCircle(o(152, 128), 6 * k, Paint()..color = C.techBlue.withValues(alpha: .7));
    }
    canvas.drawCircle(o(100, 100), 24 * k, Paint()..color = C.coin);
    final bt = Path()
      ..moveTo(94 * k, 93 * k)
      ..lineTo(106 * k, 102 * k)
      ..lineTo(100 * k, 107 * k)
      ..lineTo(100 * k, 90 * k)
      ..lineTo(106 * k, 95 * k)
      ..lineTo(94 * k, 104 * k);
    canvas.drawPath(bt, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.4 * k..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round..color = C.ink);
  }

  @override
  bool shouldRepaint(_RadarPainter old) => old.failed != failed || old.dots != dots;
}

class _ModuleTile extends StatelessWidget {
  const _ModuleTile({required this.m});
  final TechModule m;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => context.push('/tecnico/modulo', extra: m),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 13),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: C.techLine))),
          child: Row(children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: C.techSurface, borderRadius: BorderRadius.circular(10)),
              child: Icon(Icons.memory, color: C.techBlue, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(m.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                Text('En modo técnico, ${m.signal}', style: TextStyle(fontSize: 13, color: C.text2)),
              ]),
            ),
            Text('Configurar', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: C.coin)),
          ]),
        ),
      );
}

class _NetworkTile extends StatelessWidget {
  const _NetworkTile({required this.m, required this.onBack});
  final ManagedModule m;

  /// Al volver del módulo se recarga la lista: si no, al reabrirlo se vería lo anterior a lo que se guardó.
  final Future<void> Function() onBack;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () async {
          await context.push('/tecnico/modulo-remoto', extra: m);
          await onBack();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: C.techLine))),
          child: Row(children: [
            Led(on: m.online),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(m.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                if (m.businessNumber != null || !m.online)
                  Text('${m.businessNumber != null ? '${m.businessNumber} · ' : ''}${m.online ? 'en línea' : 'sin conexión'}',
                      style: TextStyle(fontSize: 12, color: m.online ? C.text2 : C.warn)),
              ]),
            ),
            Text(m.id, style: TextStyle(fontSize: 13, color: C.text2, fontFeatures: tabular)),
          ]),
        ),
      );
}
