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
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              children: [
                _Header(m: m),
                _Today(m: m),
                _QrCard(m: m),
                const SizedBox(height: 8),
                _Row('Monto por pago', '\$${m.minPesos} a \$${m.maxPesos}'),
                const _Row('Crédito por pulso', '\$1'),
                _Row('Ubicación', m.location.isEmpty ? 'Sin nombre' : m.location, onTap: () => _sheet(context, 'Ubicación', _LocationForm(m: m))),
                _Row('Pantalla del módulo', 'Logo y color',
                    last: true, onTap: () => _sheet(context, 'Pantalla del módulo', DisplayEditor(initial: m.display, name: m.name, save: (s) => context.repo.setMyDisplay(m.id, s)))),
                InkWell(
                  onTap: () => context.push('/modulo/${Uri.encodeComponent(m.id)}/reportar'),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(border: Border(top: BorderSide(color: C.border))),
                    child: Row(children: [
                      Expanded(child: Text('Reportar un problema', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: C.warn))),
                      Icon(Icons.chevron_right_rounded, size: 18, color: C.warn),
                    ]),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

Future<void> _sheet(BuildContext context, String title, Widget child) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.of(c).viewInsets.bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, style: Txt.section.copyWith(fontSize: 20)),
          const SizedBox(height: 14),
          child,
        ]),
      ),
    );

class _Header extends StatelessWidget {
  const _Header({required this.m});
  final ModuleInfo m;
  @override
  Widget build(BuildContext context) {
    final good = m.active && m.online;
    final status = !m.active ? 'Sin vincular' : (m.online ? 'En línea' : 'Sin internet');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      InkWell(
        onTap: () => Navigator.of(context).maybePop(),
        child: Semantics(
          button: true,
          label: 'Volver',
          excludeSemantics: true,
          child: SizedBox(
            height: 44,
            child: Row(children: [
              Icon(Icons.chevron_left_rounded, size: 34, color: C.text),
              const SizedBox(width: 6),
              Expanded(child: Text(m.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.3))),
            ]),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(left: 34, top: 2),
        child: Row(children: [
          Led(on: good, color: good ? null : C.warn),
          const SizedBox(width: 12),
          Text(status, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: good ? C.ok : C.warn)),
          const SizedBox(width: 8),
          Flexible(child: Text(m.id, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: C.text2, fontFeatures: tabular))),
        ]),
      ),
    ]);
  }
}

class _Today extends StatelessWidget {
  const _Today({required this.m});
  final ModuleInfo m;

  static String _hour(int h) => h < 12 ? '$h am' : (h == 12 ? '12 pm' : '${h - 12} pm');

  @override
  Widget build(BuildContext context) {
    final hourly = m.hourly;
    final any = hourly.any((v) => v > 0);
    final peak = any ? hourly.indexOf(hourly.reduce((a, b) => a > b ? a : b)) : -1;
    final blue = C.dark ? C.link : C.accent;
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(money(m.todayTotal), style: Txt.money(76, ls: -1.5)))),
          const SizedBox(width: 12),
          Text(m.todayPayments == 1 ? 'hoy, en 1 cobro' : 'hoy, en ${m.todayPayments} cobros', style: TextStyle(fontSize: 15, color: C.text2)),
        ]),
        if (hourly.isNotEmpty) ...[
          const SizedBox(height: 20),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text('Cobros por hora', style: TextStyle(fontSize: 13, color: C.text2)),
            const SizedBox(width: 8),
            if (any)
              Flexible(child: Text.rich(TextSpan(children: [
                TextSpan(text: _hour(7 + peak), style: TextStyle(fontWeight: FontWeight.w700, color: blue)),
                const TextSpan(text: ' es la hora más fuerte'),
              ]), textAlign: TextAlign.right, style: TextStyle(fontSize: 13, color: C.text2))),
          ]),
          const SizedBox(height: 8),
          Semantics(
            label: any ? 'Cobros por hora de 7 am a 2 pm. La hora más fuerte es las ${_hour(7 + peak)}.' : 'Cobros por hora: sin cobros hoy',
            excludeSemantics: true,
            child: Column(children: [
              Container(
                height: 104,
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: C.text, width: 2))),
                child: Stack(children: [
                  Positioned(left: 0, right: 0, top: 52, child: _DashLine()),
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    for (var i = 0; i < hourly.length; i++)
                      Expanded(
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          height: 8 + hourly[i].clamp(0.0, 1.0) * 92,
                          decoration: BoxDecoration(color: i == peak ? blue : C.chartBar, borderRadius: const BorderRadius.vertical(top: Radius.circular(3))),
                        ),
                      ),
                  ]),
                ]),
              ),
              const SizedBox(height: 6),
              Row(children: [
                for (var i = 0; i < hourly.length; i++)
                  Expanded(
                    child: Text('${(7 + i) > 12 ? 7 + i - 12 : 7 + i}',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: i == peak ? C.text : C.text2, fontWeight: i == peak ? FontWeight.w700 : FontWeight.w500, fontFeatures: tabular)),
                  ),
              ]),
            ]),
          ),
        ],
      ]),
    );
  }
}

class _DashLine extends StatelessWidget {
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (c, b) => CustomPaint(size: Size(b.maxWidth, 1), painter: _DashP(C.border2)));
}

class _DashP extends CustomPainter {
  _DashP(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 7) {
      canvas.drawLine(Offset(x, 0), Offset(x + 4, 0), p);
    }
  }

  @override
  bool shouldRepaint(_DashP old) => old.color != color;
}

class _Row extends StatelessWidget {
  const _Row(this.k, this.v, {this.onTap, this.last = false});
  final String k, v;
  final VoidCallback? onTap;
  final bool last;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: C.border))),
          child: Row(children: [
            Text(k, style: TextStyle(fontSize: 15, color: C.text2)),
            const SizedBox(width: 12),
            Expanded(child: Text(v, textAlign: TextAlign.right, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, fontFeatures: tabular))),
            if (onTap != null) ...[const SizedBox(width: 6), Icon(Icons.chevron_right_rounded, size: 18, color: C.text2)],
          ]),
        ),
      );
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
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: C.border)),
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
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Material(
        color: C.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: C.border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: active ? () => _show(context) : null,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Container(
                width: 96,
                height: 96,
                color: Colors.white,
                child: active
                    ? QrImageView(data: m.qrString!, padding: EdgeInsets.zero, eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Color(0xFF10212E)), dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Color(0xFF10212E)))
                    : Icon(Icons.qr_code_2_rounded, color: C.gray, size: 56),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('QR fijo de CoDi', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 3),
                  Text(active ? 'Es el mismo que muestra la pantalla de la máquina.' : 'Inactivo', style: TextStyle(fontSize: 13, color: C.text2, height: 1.3)),
                  if (active) ...[
                    const SizedBox(height: 4),
                    Text('Ver en grande', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: C.link)),
                  ],
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _LocationForm extends StatefulWidget {
  const _LocationForm({required this.m});
  final ModuleInfo m;
  @override
  State<_LocationForm> createState() => _LocationFormState();
}

class _LocationFormState extends State<_LocationForm> {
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
      app.refresh();
    } catch (e) {
      if (mounted) setState(() { _busy = false; _msg = '$e'; });
    }
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Para reconocer cada máquina en tu lista y en tus pagos. Tu cliente no la ve.', style: Txt.body2),
        const SizedBox(height: 12),
        TextField(
          controller: _c,
          maxLength: 30,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => setState(() => _msg = null),
          decoration: const InputDecoration(labelText: 'Nombre de la ubicación', hintText: 'Sucursal Centro'),
        ),
        if (_msg != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_msg!, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _msg == 'Guardado' ? C.ok : C.warn))),
        FilledButton(onPressed: _busy || _c.text.trim() == _saved ? null : _save, child: const Text('Guardar ubicación')),
      ]);
}
