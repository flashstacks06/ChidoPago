import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';

/// Citas del técnico, por día: las nuevas se aceptan antes de que se acaben los 20 minutos.
class TechAppointmentsScreen extends StatefulWidget {
  const TechAppointmentsScreen({super.key, required this.island});

  /// La isla de abajo la pone quien abre la pantalla, para que sea la misma que en Cerca.
  final Widget Function(int selected) island;
  @override
  State<TechAppointmentsScreen> createState() => _TechAppointmentsScreenState();
}

class _TechAppointmentsScreenState extends State<TechAppointmentsScreen> {
  List<Appointment>? _items;
  String? _error;
  Timer? _tick;
  String? _busyId;

  @override
  void initState() {
    super.initState();
    _load();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && (_items?.any((a) => a.status == 'ASIGNADA') ?? false)) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final l = await context.repo.techAppointments();
      if (mounted) setState(() { _items = l; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _accept(Appointment a) async {
    final repo = context.repo;
    setState(() => _busyId = a.id);
    try {
      await repo.acceptAppointment(a.id);
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.app.profile;
    final items = _items;
    return Scaffold(
      extendBody: true,
      backgroundColor: C.techBg,
      bottomNavigationBar: widget.island(1),
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
            children: [
              Semantics(header: true, child: Text('Mis citas', style: Txt.title)),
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
                  ]),
                ),
              const SizedBox(height: 8),
              if (_error != null && items == null)
                Padding(padding: const EdgeInsets.only(top: 24), child: Text(_error!, style: TextStyle(color: C.warn)))
              else if (items == null)
                const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
              else if (items.isEmpty)
                Padding(padding: const EdgeInsets.only(top: 28), child: Text('No tienes citas abiertas. Cuando un dueño pida una visita, aparece aquí.', style: Txt.body2))
              else
                ..._groups(items),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _groups(List<Appointment> items) {
    final out = <Widget>[];
    String? last;
    final byDay = <String, List<Appointment>>{};
    for (final a in items) {
      byDay.putIfAbsent(dayLong(a.windowStart), () => []).add(a);
    }
    for (final e in byDay.entries) {
      last = e.key;
      out.add(Container(
        margin: const EdgeInsets.only(top: 20),
        padding: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: C.techLine))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Expanded(child: Text(last, style: Txt.section)),
          Text(e.value.length == 1 ? '1 cita' : '${e.value.length} citas', style: TextStyle(fontSize: 14, color: C.text2)),
        ]),
      ));
      for (final a in e.value) {
        out.add(_Card(a: a, busy: _busyId == a.id, onAccept: () => _accept(a)));
      }
    }
    return out;
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.a, required this.busy, required this.onAccept});
  final Appointment a;
  final bool busy;
  final VoidCallback onAccept;

  @override
  Widget build(BuildContext context) {
    final urgent = a.problem == 'pago_sin_agua';
    final waiting = a.status == 'ASIGNADA';
    final left = a.acceptBy?.difference(DateTime.now()) ?? Duration.zero;
    final secs = left.inSeconds.clamp(0, 20 * 60);
    final frac = secs / (20 * 60);
    final what = a.pendingPayments > 0
        ? '${a.problemText}. ${a.moduleId} tiene ${a.pendingPayments == 1 ? '1 pago' : '${a.pendingPayments} pagos'} por resolver.'
        : '${a.problemText}.';
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: C.techLine))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(windowLong(a.windowStart, a.windowEnd), style: Txt.money(34, ls: -0.5)))),
          if (a.accepted)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(border: Border.all(color: C.techBlue, width: 1.5), borderRadius: BorderRadius.circular(4)),
              child: Text('Aceptada', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.techBlue)),
            )
          else if (urgent)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(color: C.coin, borderRadius: BorderRadius.circular(4)),
              child: const Text('Urgente', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: C.ink)),
            )
        ]),
        const SizedBox(height: 8),
        Text('${a.businessName}, ${a.moduleName}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Text(what, style: const TextStyle(fontSize: 15)),
        if (a.details.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(a.details, style: TextStyle(fontSize: 14, color: C.text2))),
        if (waiting) ...[
          const SizedBox(height: 12),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Flexible(child: Text('Nueva, ${timeAgo(a.assignedAt ?? a.createdAt)}', style: TextStyle(fontSize: 13, color: C.text2))),
            const SizedBox(width: 8),
            Text(secs == 0 ? 'Tiempo agotado' : 'Acepta en ${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.coin, fontFeatures: tabular)),
          ]),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(value: frac, minHeight: 4, backgroundColor: C.techLine, color: C.coin),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 50,
            width: double.infinity,
            child: FilledButton(
              onPressed: busy ? null : onAccept,
              style: FilledButton.styleFrom(backgroundColor: C.coin, foregroundColor: C.ink),
              child: Text(busy ? 'Aceptando…' : 'Aceptar cita', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ]),
    );
  }
}
