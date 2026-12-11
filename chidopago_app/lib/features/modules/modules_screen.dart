import 'package:flutter/material.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../home/home_screen.dart' show islandClearance;
import 'module_tile.dart';

class ModulesScreen extends StatelessWidget {
  const ModulesScreen({super.key});
  @override
  Widget build(BuildContext context) => SafeArea(
        bottom: false,
        child: AsyncView<List<ModuleInfo>>(
          load: context.repo.modules,
          builder: (context, mods) {
            final total = mods.fold<double>(0, (a, m) => a + m.todayTotal);
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, islandClearance),
              children: [
                PageTitle('Módulos', subtitle: mods.isEmpty ? null : '${mods.length} ${mods.length == 1 ? 'máquina' : 'máquinas'}, ${money(total)} hoy'),
                if (mods.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text('Aún no tienes módulos. Cuando un técnico instale uno con tu número de negocio, aparecerá aquí.', style: Txt.body2),
                  )
                else
                  for (final m in mods) ModuleRow(m: m),
              ],
            );
          },
        ),
      );
}
