import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/theme.dart';

/// Navegación en "isla": una píldora flotante con cuatro destinos. Solo el destino
/// activo muestra su nombre; los demás son íconos, para que la isla se mantenga compacta.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  static const _items = [
    (Icons.home_outlined, Icons.home_rounded, 'Inicio'),
    (Icons.receipt_long_outlined, Icons.receipt_long, 'Pagos'),
    (Icons.smartphone_outlined, Icons.smartphone, 'Módulos'),
    (Icons.person_outline, Icons.person, 'Cuenta'),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(bottom: false, child: shell),
        // La isla va en el espacio inferior del Scaffold: el contenido nunca queda tapado.
        bottomNavigationBar: SafeArea(
          top: false,
          minimum: const EdgeInsets.only(bottom: 8),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 4),
            child: Center(
              heightFactor: 1,
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: C.surface,
                  borderRadius: BorderRadius.circular(32),
                  border: Border.all(color: C.border),
                  boxShadow: [
                    BoxShadow(color: const Color(0xFF10212E).withValues(alpha: C.dark ? .35 : .06), blurRadius: 30, spreadRadius: -6, offset: const Offset(0, 12)),
                  ],
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  for (var i = 0; i < _items.length; i++)
                    _IslandItem(
                      key: ValueKey('nav-${_items[i].$3}'),
                      icon: i == shell.currentIndex ? _items[i].$2 : _items[i].$1,
                      label: _items[i].$3,
                      selected: i == shell.currentIndex,
                      onTap: () => shell.goBranch(i, initialLocation: i == shell.currentIndex),
                    ),
                ]),
              ),
            ),
          ),
        ),
      );
}

class _IslandItem extends StatelessWidget {
  const _IslandItem({super.key, required this.icon, required this.label, required this.selected, required this.onTap});
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.of(context).disableAnimations;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: reduce ? Duration.zero : const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          constraints: const BoxConstraints(minWidth: 52, minHeight: 52),
          padding: EdgeInsets.symmetric(horizontal: selected ? 18 : 14),
          decoration: BoxDecoration(
            color: selected ? (C.dark ? C.accentSoft : C.accent) : Colors.transparent,
            borderRadius: BorderRadius.circular(26),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 24, color: selected ? (C.dark ? C.link : Colors.white) : C.text2),
            if (selected) ...[
              const SizedBox(width: 8),
              Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: C.dark ? C.link : Colors.white)),
            ],
          ]),
        ),
      ),
    );
  }
}
