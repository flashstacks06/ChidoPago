import 'package:flutter/material.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import 'module_tile.dart';

class ModulesScreen extends StatelessWidget {
  const ModulesScreen({super.key});
  @override
  Widget build(BuildContext context) => AsyncView<List<ModuleInfo>>(
        load: context.repo.modules,
        builder: (context, mods) {
          final best = mods.fold<double>(0, (a, m) => m.todayTotal > a ? m.todayTotal : a);
          final total = mods.fold<double>(0, (a, m) => a + m.todayTotal);
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              PageTitle('Módulos', subtitle: mods.isEmpty ? null : '${mods.length} ${mods.length == 1 ? 'máquina' : 'máquinas'} · ${money(total)} hoy'),
              if (mods.isEmpty) const _NoModules() else for (final m in mods) ModuleTile(m: m, best: best),
            ],
          );
        },
      );
}

class _NoModules extends StatelessWidget {
  const _NoModules();
  @override
  Widget build(BuildContext context) => Box(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Column(children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(color: C.accentSoft, shape: BoxShape.circle),
            child: Icon(Icons.qr_code_2_rounded, color: C.link, size: 28),
          ),
          const SizedBox(height: 14),
          Text('Aún no tienes módulos', style: Txt.section),
          const SizedBox(height: 6),
          Text(
            'Cuando un técnico instale uno con tu número de negocio, aparecerá aquí.',
            textAlign: TextAlign.center,
            style: Txt.body2,
          ),
        ]),
      );
}
