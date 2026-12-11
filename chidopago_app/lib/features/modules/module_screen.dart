import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../tech/display_editor.dart';
import 'module_tile.dart';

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
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                _Header(m: m),
                _TodayCard(m: m),
                const SizedBox(height: 12),
                _QrCard(m: m),
                const SizedBox(height: 12),
                Box(
                  padding: EdgeInsets.zero,
                  child: Column(children: [
                    FactRow('Monto por pago', '\$${m.minPesos} a \$${m.maxPesos}', icon: Icons.payments_outlined, divider: true),
                    const FactRow('Crédito por pulso', '\$1', icon: Icons.toll_outlined, divider: true),
                    FactRow('Módulo', m.id, icon: Icons.memory_rounded),
                  ]),
                ),
                const SizedBox(height: 28),
                Padding(padding: const EdgeInsets.only(left: 4, bottom: 10), child: Text('AJUSTES', style: Txt.eyebrow)),
                _LocationCard(m: m),
                const SizedBox(height: 12),
                DisplayEditor(initial: m.display, name: m.name, save: (s) => context.repo.setMyDisplay(m.id, s)),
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
  Widget build(BuildContext context) {
    final (icon, fg, bg) = moduleStatusLook(m);
    return DetailHeader(
      title: m.title,
      subtitle: m.location.isNotEmpty ? m.name : null,
      status: Pill(
        icon: icon,
        fg: fg,
        bg: bg,
        text: !m.active ? 'Sin vincular · solo monedas' : m.online ? 'En línea' : 'Sin internet · solo monedas',
      ),
    );
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({required this.m});
  final ModuleInfo m;

  static String _hour(int h) => h < 12 ? '$h am' : (h == 12 ? '12 pm' : '${h - 12} pm');

  @override
  Widget build(BuildContext context) {
    final hourly = m.hourly;
    final any = hourly.any((v) => v > 0);
    final peak = any ? hourly.indexOf(hourly.reduce((a, b) => a > b ? a : b)) : -1;
    return Box(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('HOY', style: Txt.eyebrow),
        const SizedBox(height: 8),
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Text(money(m.todayTotal), style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w800, height: 1, letterSpacing: -1, fontFeatures: tabular)),
          const SizedBox(width: 10),
          Text(m.todayPayments == 1 ? '1 pago' : '${m.todayPayments} pagos', style: TextStyle(fontSize: 14, color: C.text2, fontWeight: FontWeight.w600)),
        ]),
        if (hourly.isNotEmpty) ...[
          const SizedBox(height: 18),
          Row(children: [
            Expanded(child: Text('Pagos por hora', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.text2))),
            if (any)
              Row(children: [
                Container(width: 8, height: 8, decoration: BoxDecoration(color: C.dark ? C.link : C.accent, borderRadius: BorderRadius.circular(2))),
                const SizedBox(width: 6),
                Text('Más pagos: ${_hour(7 + peak)}', style: TextStyle(fontSize: 12, color: C.text2)),
              ]),
          ]),
          const SizedBox(height: 12),
          Semantics(
            label: _chartLabel(hourly),
            excludeSemantics: true,
            child: Column(children: [
              SizedBox(
                height: 88,
                child: Stack(children: [
                  // Líneas guía discretas a la mitad y en la base.
                  Positioned.fill(
                    child: Column(children: [
                      const Spacer(),
                      Container(height: 1, color: C.divider),
                      const Spacer(),
                      Container(height: 1, color: C.border),
                    ]),
                  ),
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    for (var i = 0; i < hourly.length; i++)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: FractionallySizedBox(
                            heightFactor: hourly[i] <= 0 ? 0.03 : hourly[i].clamp(0.06, 1.0),
                            child: Container(
                              decoration: BoxDecoration(
                                color: i == peak ? (C.dark ? C.link : C.accent) : C.chartBar,
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(5), bottom: Radius.circular(1.5)),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ]),
                ]),
              ),
              const SizedBox(height: 6),
              Row(children: [
                for (var i = 0; i < hourly.length; i++)
                  Expanded(
                    child: Text(
                      '${(7 + i) > 12 ? 7 + i - 12 : 7 + i}',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11, color: i == peak ? C.text : C.gray, fontWeight: i == peak ? FontWeight.w700 : FontWeight.w500, fontFeatures: tabular),
                    ),
                  ),
              ]),
            ]),
          ),
        ],
      ]),
    );
  }

  /// Descripción de la gráfica para lector de pantalla: la hora más fuerte de 7 am a 2 pm.
  static String _chartLabel(List<double> hourly) {
    if (hourly.isEmpty || hourly.every((v) => v <= 0)) return 'Pagos por hora: sin pagos hoy';
    final peak = hourly.indexOf(hourly.reduce((a, b) => a > b ? a : b));
    return 'Pagos por hora de 7 am a 2 pm, el pico es a las ${_hour(7 + peak)}';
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
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: C.border)),
              child: QrImageView(data: m.qrString!, size: 240, padding: EdgeInsets.zero, backgroundColor: Colors.white),
            ),
            const SizedBox(height: 14),
            Text('Es el mismo QR que muestra la pantalla del módulo.', textAlign: TextAlign.center, style: Txt.body2),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final active = m.qrString != null;
    return Material(
      color: C.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: C.border)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: active ? () => _show(context) : null,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            // Vista previa real del QR: se reconoce al instante.
            Container(
              width: 64,
              height: 64,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.border)),
              child: active
                  ? QrImageView(data: m.qrString!, padding: EdgeInsets.zero, eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Color(0xFF10212E)), dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Color(0xFF10212E)))
                  : Icon(Icons.qr_code_2_rounded, color: C.gray, size: 36),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('QR fijo de CoDi', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(active ? 'Concepto: ${m.concept ?? m.name}' : 'Inactivo', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: C.text2, height: 1.3)),
                if (active) ...[
                  const SizedBox(height: 6),
                  Text('Ver QR', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: C.link)),
                ],
              ]),
            ),
            if (active) Icon(Icons.chevron_right_rounded, color: C.text2),
          ]),
        ),
      ),
    );
  }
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
          Text('Ubicación', style: Txt.section),
          const SizedBox(height: 4),
          Text('Para reconocer cada máquina en tu lista y en tus pagos. Tu cliente no la ve.', style: TextStyle(fontSize: 12, color: C.text2, height: 1.35)),
          const SizedBox(height: 12),
          TextField(
            controller: _c,
            maxLength: 30,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() => _msg = null),
            decoration: const InputDecoration(labelText: 'Nombre de la ubicación', hintText: 'Sucursal Centro'),
          ),
          if (_msg != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_msg!, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _msg == 'Guardado' ? C.ok : C.warn))),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(onPressed: _busy || _c.text.trim() == _saved ? null : _save, child: const Text('Guardar ubicación')),
          ),
        ]),
      );
}
