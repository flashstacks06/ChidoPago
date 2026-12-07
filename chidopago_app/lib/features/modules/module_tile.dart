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

class ModuleTile extends StatelessWidget {
  const ModuleTile({super.key, required this.m});
  final ModuleInfo m;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: InkWell(
          onTap: () => context.push('/modulo/${Uri.encodeComponent(m.id)}'),
          borderRadius: BorderRadius.circular(14),
          child: Box(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Container(width: 10, height: 10, decoration: BoxDecoration(color: m.online ? C.ok : C.gray, shape: BoxShape.circle)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(m.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(moduleStatusText(m), style: TextStyle(fontSize: 12, color: m.online ? C.text2 : C.warn)),
                ]),
              ),
              Text(money(m.todayTotal), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ]),
          ),
        ),
      );
}
