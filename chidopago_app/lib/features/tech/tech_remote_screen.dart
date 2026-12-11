import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import 'coin_editor.dart';
import 'display_editor.dart';

/// Un módulo, a distancia: cobro de prueba y ajustes del monedero por internet (como si el técnico estuviera ahí).
class TechRemoteScreen extends StatefulWidget {
  const TechRemoteScreen({super.key, required this.module});
  final ManagedModule module;
  @override
  State<TechRemoteScreen> createState() => _TechRemoteScreenState();
}

class _TechRemoteScreenState extends State<TechRemoteScreen> {
  late int _pesos = _options.contains(5) ? 5 : _options.first;
  bool _busy = false;
  String? _error, _done;

  ManagedModule get m => widget.module;
  List<int> get _options {
    final o = [1, 5, 10, 20].where((p) => p >= m.minPesos && p <= m.maxPesos).toList();
    return o.isEmpty ? [m.minPesos] : o;
  }

  Future<void> _send() async {
    setState(() { _busy = true; _error = null; _done = null; });
    try {
      final r = await context.repo.testCharge(m.id, _pesos);
      if (mounted) setState(() { _busy = false; _done = 'Cobro de prueba de \$$_pesos enviado · folio ${r.folio}'; });
    } catch (e) {
      if (mounted) setState(() { _busy = false; _error = '$e'; });
    }
  }

  Future<CoinSettings> _saveCoin(CoinSettings s) async {
    final r = await context.repo.setCoin(m.id, s);
    if (!r.configPublished) throw 'Se guardó, pero el servidor no pudo avisar al módulo. Vuelve a guardar.';
    return r.coin;
  }

  Future<DisplaySettings> _saveDisplay(DisplaySettings s) async {
    final r = await context.repo.setDisplay(m.id, s);
    if (!r.configPublished) throw 'Se guardó, pero el servidor no pudo avisar al módulo. Vuelve a enviar.';
    return r.display;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 20, 24),
            children: [
              Row(children: [
                IconButton(onPressed: () => context.pop(), icon: const Icon(Icons.chevron_left, size: 28), tooltip: 'Volver'),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(m.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                    Text('${m.id} · ${m.online ? 'En línea' : 'Sin conexión'}',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: m.online ? C.ok : C.warn)),
                  ]),
                ),
              ]),
              Padding(
                padding: const EdgeInsets.only(left: 8, top: 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Box(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Cobro de prueba', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      Text('El módulo da los pulsos como con un pago real. No pasa por pey ni cuenta en las cifras del dueño.',
                          style: TextStyle(fontSize: 12, color: C.text2, height: 1.35)),
                      const SizedBox(height: 14),
                      Wrap(spacing: 8, children: [
                        for (final p in _options)
                          ChoiceChip(label: Text('\$$p'), selected: _pesos == p, onSelected: _busy ? null : (_) => setState(() { _pesos = p; _done = null; })),
                      ]),
                      const SizedBox(height: 14),
                      if (!m.online)
                        Padding(padding: const EdgeInsets.only(bottom: 12), child: Text('El módulo no está en línea ahora. Si acaba de encenderse, vuelve a abrir esta pantalla.', style: TextStyle(color: C.warn, fontSize: 13))),
                      if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_error!, style: TextStyle(color: C.warn, fontSize: 13, fontWeight: FontWeight.w600))),
                      if (_done != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_done!, style: TextStyle(color: C.ok, fontSize: 13, fontWeight: FontWeight.w700))),
                      SizedBox(
                        height: 54,
                        child: FilledButton(
                          onPressed: _busy ? null : _send,
                          style: FilledButton.styleFrom(backgroundColor: C.coin, foregroundColor: C.ink, disabledBackgroundColor: C.coin.withValues(alpha: .35), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                          child: _busy
                              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: C.ink))
                              : Text('Enviar cobro de \$$_pesos', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: C.ink)),
                        ),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 14),
                  CoinEditor(
                    load: () async => m.coin,
                    save: _saveCoin,
                    hint: 'Se envía por internet. El módulo lo aplica en unos segundos, o al reconectarse si está sin internet.',
                    saveLabel: 'Enviar al módulo',
                    savedText: 'Enviado al módulo',
                  ),
                  const SizedBox(height: 14),
                  DisplayEditor(initial: m.display, name: m.name, save: _saveDisplay),
                ]),
              ),
            ],
          ),
        ),
      );
}
