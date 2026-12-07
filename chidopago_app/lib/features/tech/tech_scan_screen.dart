import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/person.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/tech_link.dart';
import '../../state/app_state.dart';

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

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              if (context.app.profile != null) ...[PersonHeader(profile: context.app.profile!), const SizedBox(height: 18)],
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Modo técnico', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.warn)),
                    Semantics(header: true, child: const Text('Módulos cerca', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800))),
                  ]),
                ),
                TextButton(onPressed: context.app.logout, child: Text('Salir', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: C.link))),
              ]),
              const SizedBox(height: 16),
              _SearchCard(scanning: _scanning, error: _error, onRetry: _start),
              const SizedBox(height: 20),
              Text('Encontrados', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.text2)),
              const SizedBox(height: 10),
              if (_found.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Text(_scanning ? 'Aún no se ve ningún módulo.' : 'No se encontró ningún módulo.', style: TextStyle(color: C.text2)),
                )
              else
                for (var i = 0; i < _found.length; i++) _ModuleTile(m: _found[i], highlight: i == 0),
              const SizedBox(height: 24),
              Text('Módulos de la red', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.text2)),
              const SizedBox(height: 4),
              Text('A distancia, con internet: cobro de prueba y ajustes del monedero.', style: TextStyle(fontSize: 12, color: C.text2, height: 1.35)),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.tonalIcon(
                  onPressed: _newModule,
                  icon: const Icon(Icons.add, size: 20),
                  label: const Text('Dar de alta un módulo nuevo', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _query,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Número de módulo o de negocio', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 10),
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

class _SearchCard extends StatelessWidget {
  const _SearchCard({required this.scanning, required this.error, required this.onRetry});
  final bool scanning;
  final String? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final failed = error != null;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
      decoration: BoxDecoration(color: const Color(0xFF10212E), borderRadius: BorderRadius.circular(16), border: C.dark ? Border.all(color: C.border2) : null),
      child: Column(children: [
        Container(
          width: 64, height: 64,
          decoration: const BoxDecoration(color: Color(0xFF1D3547), shape: BoxShape.circle),
          child: Icon(failed ? Icons.bluetooth_disabled : Icons.bluetooth_searching, size: 30, color: const Color(0xFF7CC4F2)),
        ),
        const SizedBox(height: 14),
        Text(failed ? 'No se pudo buscar' : (scanning ? 'Buscando por Bluetooth…' : 'Búsqueda terminada'),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
        const SizedBox(height: 6),
        Text(failed ? error! : 'En el módulo, mantén presionado el botón interno 5 segundos para entrar a modo técnico.',
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: Color(0xFFB9C6D0), height: 1.4)),
        if (failed || !scanning) ...[
          const SizedBox(height: 14),
          OutlinedButton(
            onPressed: onRetry,
            style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Color(0xFF3A5568))),
            child: const Text('Buscar de nuevo'),
          ),
        ],
      ]),
    );
  }
}

class _ModuleTile extends StatelessWidget {
  const _ModuleTile({required this.m, required this.highlight});
  final TechModule m;
  final bool highlight;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => context.push('/tecnico/modulo', extra: m),
          child: Box(
            padding: const EdgeInsets.all(14),
            borderColor: highlight ? C.link : null,
            child: Row(children: [
              Icon(Icons.memory, color: C.link),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(m.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text('En modo técnico · ${m.signal}', style: TextStyle(fontSize: 12, color: C.text2)),
                ]),
              ),
              Text('Configurar', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: C.link)),
            ]),
          ),
        ),
      );
}

class _NetworkTile extends StatelessWidget {
  const _NetworkTile({required this.m, required this.onBack});
  final ManagedModule m;

  /// Al volver del módulo se recarga la lista: si no, al reabrirlo se vería lo anterior a lo que se guardó.
  final Future<void> Function() onBack;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: InkWell(
          onTap: () async {
            await context.push('/tecnico/modulo-remoto', extra: m);
            await onBack();
          },
          borderRadius: BorderRadius.circular(14),
          child: Box(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Container(width: 10, height: 10, decoration: BoxDecoration(color: m.online ? C.ok : C.gray, shape: BoxShape.circle)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(m.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text('${m.id}${m.businessNumber != null ? ' · ${m.businessNumber}' : ''} · ${m.online ? 'en línea' : 'sin conexión'}',
                      style: TextStyle(fontSize: 12, color: m.online ? C.text2 : C.warn)),
                ]),
              ),
              Icon(Icons.chevron_right, color: C.text2),
            ]),
          ),
        ),
      );
}
