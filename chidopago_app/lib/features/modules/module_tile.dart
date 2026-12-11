import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';

String moduleStatusText(ModuleInfo m, {DateTime? now}) {
  if (!m.active) return 'Sin vincular · solo monedas';
  if (m.online) {
    final last = m.lastPaymentAt;
    return last == null ? 'En línea · sin pagos aún' : 'En línea · último pago ${timeAgo(last, now: now)}';
  }
  final since = m.statusAt;
  return since == null ? 'Sin conexión · solo monedas' : 'Sin internet desde ${clock(since)} · solo monedas';
}

/// Fila de la lista de módulos: luz de estado, nombre, estado y lo cobrado hoy.
class ModuleRow extends StatelessWidget {
  const ModuleRow({super.key, required this.m});
  final ModuleInfo m;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => context.push('/modulo/${Uri.encodeComponent(m.id)}'),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: C.border))),
          child: Row(children: [
            Led(on: m.active && m.online),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(m.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                const SizedBox(height: 1),
                Text(moduleStatusText(m), style: TextStyle(fontSize: 13, color: m.active && m.online ? C.text2 : C.warn)),
              ]),
            ),
            const SizedBox(width: 10),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(money(m.todayTotal), style: Txt.money(26)),
              Text(m.todayPayments == 1 ? '1 cobro' : '${m.todayPayments} cobros', style: TextStyle(fontSize: 12.5, color: C.text2)),
            ]),
          ]),
        ),
      );
}
