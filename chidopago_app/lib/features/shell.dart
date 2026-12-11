import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/island.dart';

/// Pestañas del dueño con la isla flotante. El contenido pasa por debajo de la isla.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  static const _items = [
    IslandItem(Icons.home_outlined, 'Inicio'),
    IslandItem(Icons.receipt_long_outlined, 'Pagos'),
    IslandItem(Icons.smartphone_outlined, 'Módulos'),
    IslandItem(Icons.person_outline, 'Cuenta'),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
        extendBody: true,
        body: shell,
        bottomNavigationBar: Island(items: _items, selected: shell.currentIndex, onTap: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex)),
      );
}
