import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../core/format.dart';
import '../../core/garrafon.dart';
import '../../core/person.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../modules/module_tile.dart';

/// Espacio al final de las listas para que la última fila no quede tapada por la isla de navegación.
const islandClearance = 120.0;

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light, // el panel azul va bajo la barra de estado
        child: AsyncView<(Today, List<ModuleInfo>, List<Appointment>)>(
          load: () => (context.repo.today(), context.repo.modules(), context.repo.appointments()).wait,
          builder: (context, data) {
            final (today, mods, appts) = data;
            final open = appts.where((a) => a.open).firstOrNull;
            final online = mods.where((m) => m.online).length;
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              children: [
                _Panel(today: today),
                if (today.toResolve > 0) _ToResolve(count: today.toResolve),
                if (open != null) _AppointmentRow(a: open),
                if (today.bankStatus != BankStatus.active)
                  Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 0), child: BankCard(status: today.bankStatus, onTap: () => context.push('/cuenta-banco'))),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, islandClearance),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                      Expanded(child: Text('Módulos', style: Txt.section.copyWith(fontSize: 22))),
                      if (mods.isNotEmpty) Text('$online de ${mods.length} en línea', style: TextStyle(fontSize: 14, color: C.text2)),
                    ]),
                    const SizedBox(height: 6),
                    if (mods.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        child: Text('Aún no tienes módulos. Dale tu número de negocio al técnico que instale el primero (lo ves en Cuenta).', style: Txt.body2),
                      )
                    else
                      for (final m in mods) ModuleRow(m: m),
                  ]),
                ),
              ],
            );
          },
        ),
      );
}

const _soft = Color(0xFFF2F9FD);

/// Panel azul: saludo, el garrafón con lo cobrado hoy y las tres cifras del día.
class _Panel extends StatelessWidget {
  const _Panel({required this.today});
  final Today today;

  String _compare() {
    if (today.best30 > 0 && today.total >= today.best30) return 'Es tu mejor día de los últimos 30';
    if (today.yesterday <= 0) return 'Ayer no hubo cobros';
    final pct = ((today.total / today.yesterday - 1) * 100).round();
    final ayer = 'Ayer fueron ${money(today.yesterday)}';
    if (pct == 0) return '$ayer, vas igual';
    return pct > 0 ? '$ayer, vas $pct% arriba' : '$ayer, vas ${-pct}% abajo';
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.app.profile;
    final reduce = MediaQuery.of(context).disableAnimations;
    final hasJug = today.best30 > 0;
    final level = hasJug ? today.total / today.best30 : 0.0;
    final ayer = hasJug && today.yesterday > 0 ? today.yesterday / today.best30 : null;
    final first = (profile?.name ?? '').trim().split(RegExp(r'\s+')).first;

    Widget stat(String v, String l, {bool first = false}) => Expanded(
          child: Container(
            padding: EdgeInsets.only(left: first ? 0 : 16),
            decoration: first ? null : BoxDecoration(border: Border(left: BorderSide(color: Colors.white.withValues(alpha: .28)))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(v, style: Txt.money(26, color: Colors.white, ls: 0)),
              Text(l, style: const TextStyle(fontSize: 13, color: _soft)),
            ]),
          ),
        );

    return Container(
      color: C.panel,
      padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 18, 20, 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: profile == null ? null : () => editName(context, profile.name),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(profile == null || profile.name.isEmpty ? 'Agrega tu nombre' : 'Hola, $first',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Colors.white, letterSpacing: -0.2)),
                const SizedBox(height: 2),
                Text('${today.business}   ${today.businessNumber}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: _soft, fontFeatures: tabular)),
              ]),
            ),
            if (profile != null)
              ExcludeSemantics(
                child: Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: .18)),
                  child: Text(initials(profile.displayName), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white)),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 18),
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          if (hasJug) ...[
            Garrafon(
              level: level,
              yesterday: ayer,
              semanticLabel: 'Garrafón al ${(level.clamp(0, 1) * 100).round()}% de tu mejor día de los últimos 30',
            ),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Cobrado hoy', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: _soft)),
              // Al llegar un pago en vivo el total sube contando.
              TweenAnimationBuilder<double>(
                tween: Tween(end: today.total),
                duration: reduce ? Duration.zero : const Duration(milliseconds: 700),
                curve: Curves.easeOutCubic,
                builder: (context, v, _) => Semantics(
                  label: 'Cobrado hoy ${money(today.total)}',
                  excludeSemantics: true,
                  child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(money(v), style: Txt.money(60, color: Colors.white, ls: -1))),
                ),
              ),
              const SizedBox(height: 4),
              Text(_compare(), style: const TextStyle(fontSize: 14, color: _soft, height: 1.3)),
            ]),
          ),
        ]),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.only(top: 14),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: Colors.white.withValues(alpha: .28)))),
          child: Row(children: [
            stat('${today.count}', 'cobros', first: true),
            stat(money(today.average), 'promedio'),
            stat('\$0', 'comisión'),
          ]),
        ),
      ]),
    );
  }
}

/// Franja amarilla: lo que pide atención.
class _ToResolve extends StatelessWidget {
  const _ToResolve({required this.count});
  final int count;
  @override
  Widget build(BuildContext context) => Material(
        color: C.coin,
        child: InkWell(
          onTap: () => context.go('/pagos', extra: 'por_resolver'),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Row(children: [
              const Icon(Icons.priority_high_rounded, color: C.ink, size: 24),
              const SizedBox(width: 10),
              Expanded(child: Text(count == 1 ? '1 pago por resolver' : '$count pagos por resolver', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: C.ink))),
              const Text('Revisar', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: C.ink)),
              const Icon(Icons.chevron_right_rounded, color: C.ink, size: 20),
            ]),
          ),
        ),
      );
}

/// La visita técnica abierta: día, horario y quién va.
class _AppointmentRow extends StatelessWidget {
  const _AppointmentRow({required this.a});
  final Appointment a;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => context.push('/cita/${a.id}'),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: C.border))),
          child: Row(children: [
            Icon(Icons.event_outlined, size: 22, color: C.link),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Visita técnica ${dayName(a.windowStart).toLowerCase()}, ${windowLong(a.windowStart, a.windowEnd)}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                Text(a.techName == null ? 'Buscando técnico para ${a.moduleName}' : '${a.techName} va a ${a.moduleName}', style: TextStyle(fontSize: 13, color: C.text2)),
              ]),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: C.text2),
          ]),
        ),
      );
}
