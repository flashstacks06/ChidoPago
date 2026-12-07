import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../tech/display_editor.dart';

class ModuleScreen extends StatelessWidget {
  const ModuleScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: AsyncView<ModuleInfo>(
            load: () => context.repo.module(id),
            builder: (context, m) => ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(12, 16, 20, 24),
              children: [
                _Header(m: m),
                Padding(
                  padding: const EdgeInsets.only(left: 8, top: 14),
                  child: Column(children: [
                    _TodayCard(m: m),
                    const SizedBox(height: 14),
                    _QrCard(m: m),
                    const SizedBox(height: 14),
                    Box(
                      padding: EdgeInsets.zero,
                      child: Column(children: [
                        _Row('Monto por pago', '\$${m.minPesos} a \$${m.maxPesos}, sin centavos', border: true),
                        const _Row('Crédito por pulso', '\$1'),
                      ]),
                    ),
                    const SizedBox(height: 14),
                    _LocationCard(m: m),
                    const SizedBox(height: 14),
                    DisplayEditor(initial: m.display, name: m.name, save: (s) => context.repo.setMyDisplay(m.id, s)),
                  ]),
                ),
              ],
            ),
          ),
        ),
      );
}

class _Header extends StatelessWidget {
  const _Header({required this.m});
  final ModuleInfo m;
  @override
  Widget build(BuildContext context) => Row(children: [
        IconButton(onPressed: () => context.pop(), icon: const Icon(Icons.chevron_left, size: 28), tooltip: 'Volver'),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(m.title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            if (m.location.isNotEmpty) Text(m.name, style: TextStyle(fontSize: 12, color: C.text2)),
            Row(children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(color: m.online ? C.ok : C.gray, shape: BoxShape.circle)),
              const SizedBox(width: 6),
              Text(!m.active ? 'Sin vincular · solo monedas · ${m.id}' : m.online ? 'En línea · ${m.id}' : 'Sin internet · solo monedas · ${m.id}',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: m.online ? C.ok : C.warn)),
            ]),
          ]),
        ),
      ]);
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({required this.m});
  final ModuleInfo m;
  @override
  Widget build(BuildContext context) => Box(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text('Hoy', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.text2)),
            Text('${m.todayPayments} pagos', style: TextStyle(fontSize: 13, color: C.text2)),
          ]),
          const SizedBox(height: 12),
          Text(money(m.todayTotal), style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800, height: 1, fontFeatures: tabular)),
          const SizedBox(height: 12),
          Semantics(
            label: _chartLabel(m.hourly),
            excludeSemantics: true,
            child: SizedBox(
            height: 72,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (final v in m.hourly)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: FractionallySizedBox(
                      heightFactor: v.clamp(0.04, 1.0),
                      child: Container(decoration: BoxDecoration(color: v >= .85 ? C.accent : C.chartBar, borderRadius: BorderRadius.circular(4))),
                    ),
                  ),
                ),
            ]),
          ),
          ),
          const SizedBox(height: 6),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text('7 am', style: TextStyle(fontSize: 11, color: C.text2)),
            Text('11 am', style: TextStyle(fontSize: 11, color: C.text2)),
            Text('2 pm', style: TextStyle(fontSize: 11, color: C.text2)),
          ]),
        ]),
      );

  /// Descripción de la gráfica para lector de pantalla: la hora más fuerte de 7 am a 2 pm.
  static String _chartLabel(List<double> hourly) {
    if (hourly.isEmpty || hourly.every((v) => v <= 0)) return 'Pagos por hora: sin pagos hoy';
    final peak = hourly.indexOf(hourly.reduce((a, b) => a > b ? a : b));
    final h = 7 + peak;
    final label = h < 12 ? '$h am' : (h == 12 ? '12 pm' : '${h - 12} pm');
    return 'Pagos por hora de 7 am a 2 pm, el pico es a las $label';
  }
}

class _QrCard extends StatelessWidget {
  const _QrCard({required this.m});
  final ModuleInfo m;

  void _show(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (_) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(m.concept ?? m.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('Escanéalo con la app de tu banco (CoDi)', style: TextStyle(color: C.text2, fontSize: 13)),
            const SizedBox(height: 16),
            QrImageView(data: m.qrString!, size: 240, backgroundColor: Colors.white),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) => Box(
        child: Column(children: [
          Row(children: [
            Container(
              width: 44, height: 44,
              decoration: BoxDecoration(color: C.accentSoft, borderRadius: BorderRadius.circular(10)),
              child: Icon(Icons.qr_code_2, color: C.link),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('QR fijo de CoDi', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                Text(m.qrString == null ? 'Inactivo' : 'Activo · concepto "${m.concept ?? m.name}"', style: TextStyle(fontSize: 12, color: C.text2)),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: OutlinedButton(
              onPressed: m.qrString == null ? null : () => _show(context),
              style: OutlinedButton.styleFrom(side: BorderSide(color: C.border2), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              child: Text('Ver QR', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: C.text)),
            ),
          ),
        ]),
      );
}

class _LocationCard extends StatefulWidget {
  const _LocationCard({required this.m});
  final ModuleInfo m;
  @override
  State<_LocationCard> createState() => _LocationCardState();
}

class _LocationCardState extends State<_LocationCard> {
  late final _c = TextEditingController(text: widget.m.location);
  late String _saved = widget.m.location;
  bool _busy = false;
  String? _msg;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final app = context.app;
    final v = _c.text.trim();
    setState(() { _busy = true; _msg = null; });
    try {
      await app.repo.setLocation(widget.m.id, v);
      if (mounted) setState(() { _busy = false; _saved = v; _msg = 'Guardado'; });
      app.refresh(); // para que la lista y los pagos muestren el nombre nuevo
    } catch (e) {
      if (mounted) setState(() { _busy = false; _msg = '$e'; });
    }
  }

  @override
  Widget build(BuildContext context) => Box(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Ubicación', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('Para reconocer cada máquina en tu lista y en tus pagos. Tu cliente no la ve.', style: TextStyle(fontSize: 12, color: C.text2, height: 1.35)),
          const SizedBox(height: 12),
          TextField(
            controller: _c,
            maxLength: 30,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() => _msg = null),
            decoration: const InputDecoration(labelText: 'Nombre de la ubicación', hintText: 'Sucursal Centro', border: OutlineInputBorder()),
          ),
          if (_msg != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_msg!, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _msg == 'Guardado' ? C.ok : C.warn))),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: OutlinedButton(onPressed: _busy || _c.text.trim() == _saved ? null : _save, child: const Text('Guardar ubicación')),
          ),
        ]),
      );
}

class _Row extends StatelessWidget {
  const _Row(this.k, this.v, {this.border = false});
  final String k, v;
  final bool border;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(border: border ? Border(bottom: BorderSide(color: C.border)) : null),
        child: Row(children: [
          Text(k, style: TextStyle(fontSize: 14, color: C.text2)),
          const SizedBox(width: 12),
          Expanded(child: Text(v, textAlign: TextAlign.right, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700))),
        ]),
      );
}
