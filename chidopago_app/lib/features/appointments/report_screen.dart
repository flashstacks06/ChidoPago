import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';

/// Los próximos horarios que se ofrecen: ventanas de dos horas, a partir de dentro de una hora.
List<(DateTime, DateTime)> nextSlots({DateTime? now, int count = 3}) {
  final n = now ?? DateTime.now();
  final earliest = n.add(const Duration(hours: 1));
  const windows = [(10, 12), (12, 14), (16, 18)];
  final out = <(DateTime, DateTime)>[];
  for (var d = 0; out.length < count && d < 7; d++) {
    final day = DateTime(n.year, n.month, n.day + d);
    for (final (a, b) in windows) {
      final s = DateTime(day.year, day.month, day.day, a);
      if (s.isAfter(earliest) && out.length < count) out.add((s, DateTime(day.year, day.month, day.day, b)));
    }
  }
  return out;
}

/// Pedir una visita técnica: qué pasa y cuándo puede ir el técnico.
class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key, required this.moduleId, this.replaces});
  final String moduleId;

  /// Si viene, la cita anterior se cancela al pedir esta (cambiar horario).
  final String? replaces;
  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  String _problem = 'pago_sin_agua';
  int _slot = 0;
  final _details = TextEditingController();
  late final _slots = nextSlots();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final app = context.app;
    final router = GoRouter.of(context);
    final (s, e) = _slots[_slot];
    setState(() { _busy = true; _error = null; });
    try {
      final a = await app.repo.createAppointment(moduleId: widget.moduleId, problem: _problem, details: _details.text.trim(), start: s, end: e, replaces: widget.replaces);
      app.refresh();
      router.go('/cita/${a.id}');
    } catch (err) {
      if (mounted) setState(() { _busy = false; _error = '$err'; });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: AsyncView<ModuleInfo>(
            load: () => context.repo.module(widget.moduleId),
            builder: (context, m) => ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [
                const DetailHeader(title: 'Reportar un problema'),
                Padding(padding: const EdgeInsets.only(left: 34), child: Text(m.title, style: Txt.body2.copyWith(fontSize: 14))),
                const SizedBox(height: 20),
                Text('¿Qué está pasando?', style: Txt.section),
                const SizedBox(height: 4),
                for (final e in appointmentProblems.entries)
                  _Radio(text: e.value, on: _problem == e.key, onTap: () => setState(() => _problem = e.key)),
                const SizedBox(height: 18),
                Text('Cuéntanos más (opcional)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: C.text2)),
                const SizedBox(height: 6),
                TextField(controller: _details, maxLines: 3, minLines: 3, maxLength: 300, decoration: const InputDecoration(counterText: '')),
                const SizedBox(height: 20),
                Text('¿Cuándo puede ir el técnico?', style: Txt.section),
                const SizedBox(height: 10),
                Row(children: [
                  for (var i = 0; i < _slots.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(child: _SlotChip(start: _slots[i].$1, end: _slots[i].$2, on: i == _slot, onTap: () => setState(() => _slot = i))),
                  ],
                ]),
                const SizedBox(height: 10),
                Text('Se asigna al técnico libre y te avisamos la cita.', style: TextStyle(fontSize: 13, height: 1.4, color: C.text2)),
                if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: TextStyle(color: C.warn, fontWeight: FontWeight.w600))),
                const SizedBox(height: 24),
                SizedBox(
                  height: 54,
                  child: FilledButton(onPressed: _busy ? null : _send, child: Text(_busy ? 'Enviando…' : 'Pedir visita técnica', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
                ),
              ],
            ),
          ),
        ),
      );
}

class _Radio extends StatelessWidget {
  const _Radio({required this.text, required this.on, required this.onTap});
  final String text;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        inMutuallyExclusiveGroup: true,
        checked: on,
        child: InkWell(
          onTap: onTap,
          child: Container(
            height: 50,
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: C.border))),
            child: Row(children: [
              Container(width: 22, height: 22, decoration: BoxDecoration(shape: BoxShape.circle, color: C.surface, border: Border.all(color: on ? C.link : C.gray, width: on ? 6 : 2))),
              const SizedBox(width: 12),
              Expanded(child: Text(text, style: TextStyle(fontSize: 16, fontWeight: on ? FontWeight.w700 : FontWeight.w500))),
            ]),
          ),
        ),
      );
}

class _SlotChip extends StatelessWidget {
  const _SlotChip({required this.start, required this.end, required this.on, required this.onTap});
  final DateTime start, end;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final fg = on ? Colors.white : C.text;
    return Semantics(
      button: true,
      selected: on,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          height: 60,
          decoration: BoxDecoration(color: on ? C.accent : C.surface, borderRadius: BorderRadius.circular(10), border: on ? null : Border.all(color: C.border2)),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(dayShort(start), style: TextStyle(fontSize: 13, color: fg)),
            Text(windowShort(start, end), style: Txt.money(17, color: fg, ls: 0)),
          ]),
        ),
      ),
    );
  }
}
