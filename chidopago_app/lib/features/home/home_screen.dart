import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/format.dart';
import '../../core/person.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../modules/module_tile.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) => AsyncView<(Today, List<ModuleInfo>)>(
        load: () => (context.repo.today(), context.repo.modules()).wait,
        builder: (context, data) {
          final (today, mods) = data;
          final online = mods.where((m) => m.online).length;
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
            children: [
              if (context.app.profile != null) ...[PersonHeader(profile: context.app.profile!), const SizedBox(height: 18)]
              else Text(today.business, style: TextStyle(fontSize: 13, color: C.text2)),
              const Text('Hoy', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
              const SizedBox(height: 16),
              _Summary(today: today),
              if (today.bankStatus != BankStatus.active) ...[
                const SizedBox(height: 16),
                BankCard(status: today.bankStatus, onTap: () => context.push('/cuenta-banco')),
              ],
              if (today.toResolve > 0) ...[
                const SizedBox(height: 16),
                _ToResolve(count: today.toResolve),
              ],
              const SizedBox(height: 16),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                const Text('Módulos', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                if (mods.isNotEmpty) Text('$online de ${mods.length} en línea', style: TextStyle(fontSize: 13, color: C.text2)),
              ]),
              const SizedBox(height: 10),
              if (mods.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text('Aún no tienes módulos. Dale tu número de negocio al técnico que instale el primero (lo ves en Cuenta).', style: TextStyle(color: C.text2)),
                )
              else
                for (final m in mods) ModuleTile(m: m),
            ],
          );
        },
      );
}

class _Summary extends StatelessWidget {
  const _Summary({required this.today});
  final Today today;

  Widget _stat(String v, String l) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(v, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white)),
          Text(l, style: const TextStyle(fontSize: 12, color: Color(0xFFD6ECFA))),
        ]),
      );

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: C.accent, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Cobrado con CoDi', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFFD6ECFA))),
          const SizedBox(height: 14),
          // Al llegar un pago en vivo el total sube contando; es el único movimiento de la pantalla.
          TweenAnimationBuilder<double>(
            tween: Tween(end: today.total),
            duration: MediaQuery.of(context).disableAnimations ? Duration.zero : const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) => Semantics(
              label: 'Cobrado hoy ${money(today.total)}',
              excludeSemantics: true,
              child: Text(money(v), style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w800, color: Colors.white, height: 1, fontFeatures: tabular)),
            ),
          ),
          const SizedBox(height: 14),
          Row(children: [
            _stat('${today.count}', 'pagos'),
            _stat(money(today.average), 'promedio'),
            _stat('\$0', 'comisión'),
          ]),
        ]),
      );
}

class _ToResolve extends StatelessWidget {
  const _ToResolve({required this.count});
  final int count;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => context.go('/pagos', extra: 'por_resolver'),
        borderRadius: BorderRadius.circular(14),
        child: Box(
          color: C.warnBg,
          borderColor: C.warnBorder,
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Icon(Icons.error_outline, color: C.warn),
            const SizedBox(width: 12),
            Expanded(child: Text(count == 1 ? '1 pago por resolver' : '$count pagos por resolver', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700))),
            Icon(Icons.chevron_right, color: C.text2),
          ]),
        ),
      );
}
