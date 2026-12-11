import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/format.dart';
import '../../core/person.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';

/// La cita del dueño: cuándo, quién va y cómo va.
class AppointmentScreen extends StatelessWidget {
  const AppointmentScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: AsyncView<Appointment>(
            load: () => context.repo.appointment(id),
            builder: (context, a) => _Body(a: a),
          ),
        ),
      );
}

class _Body extends StatefulWidget {
  const _Body({required this.a});
  final Appointment a;
  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  late Appointment a = widget.a;
  bool _busy = false;
  String? _error;

  Future<void> _resolve() async {
    final app = context.app;
    setState(() { _busy = true; _error = null; });
    try {
      final r = await app.repo.resolveAppointment(a.id);
      app.refresh();
      if (mounted) setState(() { a = r; _busy = false; });
    } catch (e) {
      if (mounted) setState(() { _busy = false; _error = '$e'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final steps = _steps();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      children: [
        const DetailHeader(title: 'Visita técnica'),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          decoration: BoxDecoration(color: C.panel, borderRadius: BorderRadius.circular(10)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Tu cita', style: TextStyle(fontSize: 15, color: Color(0xFFF2F9FD))),
            FittedBox(fit: BoxFit.scaleDown, child: Text(dayName(a.windowStart), style: Txt.money(56, color: Colors.white, ls: -1))),
            Text('Entre ${windowLong(a.windowStart, a.windowEnd)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: Colors.white)),
            const SizedBox(height: 8),
            Text(a.moduleName, style: const TextStyle(fontSize: 14, color: Color(0xFFF2F9FD))),
          ]),
        ),
        if (a.techName != null)
          Container(
            margin: const EdgeInsets.only(top: 16),
            padding: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: C.border))),
            child: Row(children: [
              Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: const BoxDecoration(shape: BoxShape.circle, color: C.ink),
                child: Text(initials(a.techName!), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Colors.white)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(a.techName!, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  Text('Técnico asignado', style: TextStyle(fontSize: 14, color: C.text2)),
                ]),
              ),
            ]),
          ),
        const SizedBox(height: 18),
        Text('Cómo va', style: Txt.section),
        const SizedBox(height: 6),
        for (final s in steps) s,
        if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(_error!, style: TextStyle(color: C.warn, fontWeight: FontWeight.w600))),
        if (a.open) ...[
          const SizedBox(height: 12),
          SizedBox(height: 54, child: FilledButton(onPressed: _busy ? null : _resolve, child: const Text('Ya se arregló', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)))),
          const SizedBox(height: 10),
          SizedBox(
            height: 54,
            child: OutlinedButton(
              onPressed: _busy ? null : () => context.push('/modulo/${Uri.encodeComponent(a.moduleId)}/reportar?replaces=${a.id}'),
              style: OutlinedButton.styleFrom(side: BorderSide(color: C.text, width: 2), foregroundColor: C.text),
              child: const Text('Cambiar horario', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ],
    );
  }

  List<Widget> _steps() {
    final resolved = a.status == 'RESUELTA';
    final cancelled = a.status == 'CANCELADA';
    final data = <(String, String, int)>[
      ('Cita pedida', _when(a.createdAt), 2),
      ('Técnico asignado', a.techName != null && a.assignedAt != null ? _when(a.assignedAt!) : 'Buscando técnico libre', a.techName != null ? 2 : 1),
      ('En camino', a.accepted || resolved ? (a.acceptedAt != null ? _when(a.acceptedAt!) : 'Listo') : '${a.techName?.split(' ').first ?? 'El técnico'} avisa cuando salga', a.accepted ? 1 : (resolved ? 2 : 0)),
      (cancelled ? 'Cancelada' : 'Resuelta', cancelled ? 'Cambiaste el horario' : 'La confirmas tú aquí', resolved ? 2 : 0),
    ];
    // 2 = hecho, 1 = ahora, 0 = falta.
    return [
      for (var i = 0; i < data.length; i++)
        _Step(title: data[i].$1, when: data[i].$2, state: data[i].$3, last: i == data.length - 1, lineDone: i + 1 < data.length && data[i + 1].$3 >= 1 && data[i].$3 == 2),
    ];
  }

  static String _when(DateTime t) => '${dayName(t)}, ${clock(t)}';
}

class _Step extends StatelessWidget {
  const _Step({required this.title, required this.when, required this.state, required this.last, required this.lineDone});
  final String title, when;
  final int state;
  final bool last, lineDone;
  @override
  Widget build(BuildContext context) {
    final done = state == 2, now = state == 1;
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 22,
          child: Column(children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(shape: BoxShape.circle, color: done ? C.ok : C.surface, border: Border.all(color: done ? C.ok : (now ? C.link : C.gray), width: now ? 6 : 2)),
            ),
            Expanded(child: Container(width: 2, color: last ? Colors.transparent : (lineDone ? C.ok : C.border2))),
          ]),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(fontSize: 16, fontWeight: now ? FontWeight.w700 : (done ? FontWeight.w600 : FontWeight.w500), color: now ? C.link : (done ? C.text : C.text2))),
              Text(when, style: TextStyle(fontSize: 13, color: C.text2)),
            ]),
          ),
        ),
      ]),
    );
  }
}
