import 'package:flutter/material.dart';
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
        builder: (context, mods) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
          children: [
            const Text('Módulos', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            if (mods.isEmpty) const _NoModules() else for (final m in mods) ModuleTile(m: m),
          ],
        ),
      );
}

class _NoModules extends StatelessWidget {
  const _NoModules();
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.symmetric(vertical: 32),
        child: Text(
          'Aún no tienes módulos. Cuando un técnico instale uno con tu número de negocio, aparecerá aquí.',
          textAlign: TextAlign.center,
          style: TextStyle(color: C.text2),
        ),
      );
}
