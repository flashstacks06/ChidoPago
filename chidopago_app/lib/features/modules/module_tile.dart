import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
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

/// Ícono, color y fondo del estado de un módulo.
(IconData, Color, Color) moduleStatusLook(ModuleInfo m) {
  if (!m.active) return (Icons.link_off_rounded, C.text2, C.divider);
  if (m.online) return (Icons.water_drop_rounded, C.ok, C.okBg);
  return (Icons.wifi_off_rounded, C.warn, C.warnBg);
}

class ModuleTile extends StatelessWidget {
  const ModuleTile({super.key, required this.m, this.best = 0});
  final ModuleInfo m;

  /// Lo cobrado por el módulo que más cobró hoy: la barra de abajo se mide contra él.
  final double best;

  @override
  Widget build(BuildContext context) {
    final (icon, fg, bg) = moduleStatusLook(m);
    final share = best <= 0 ? 0.0 : (m.todayTotal / best).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: C.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: C.border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/modulo/${Uri.encodeComponent(m.id)}'),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
            child: Column(children: [
              Row(children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(13)),
                  child: Icon(icon, color: fg, size: 21),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(m.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, letterSpacing: -0.2)),
                    const SizedBox(height: 2),
                    Text(moduleStatusText(m), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: m.online ? C.text2 : C.warn, fontWeight: m.online ? FontWeight.w400 : FontWeight.w600)),
                  ]),
                ),
                const SizedBox(width: 10),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(money(m.todayTotal), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, fontFeatures: tabular, letterSpacing: -0.3)),
                  Text(m.todayPayments == 1 ? '1 pago' : '${m.todayPayments} pagos', style: TextStyle(fontSize: 12, color: C.text2)),
                ]),
              ]),
              if (best > 0) ...[
                const SizedBox(height: 12),
                // Cuánto cobró hoy comparado con el módulo que más cobró.
                ExcludeSemantics(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: SizedBox(
                      height: 5,
                      child: Stack(children: [
                        Container(color: C.divider),
                        FractionallySizedBox(widthFactor: share, child: Container(decoration: BoxDecoration(color: C.dark ? C.link : C.accent, borderRadius: BorderRadius.circular(3)))),
                      ]),
                    ),
                  ),
                ),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}
