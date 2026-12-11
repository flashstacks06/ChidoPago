import 'dart:ui';
import 'package:flutter/material.dart';
import 'theme.dart';

class IslandItem {
  const IslandItem(this.icon, this.label);
  final IconData icon;
  final String label;
}

/// Navegación en isla: flotante y translúcida (desenfoca lo que pasa por debajo).
/// Solo el destino activo muestra su nombre; los demás son íconos.
class Island extends StatelessWidget {
  const Island({super.key, required this.items, required this.selected, required this.onTap, this.techMode = false});
  final List<IslandItem> items;
  final int selected;
  final ValueChanged<int> onTap;

  /// En modo técnico la isla es siempre oscura.
  final bool techMode;

  @override
  Widget build(BuildContext context) {
    final dark = techMode || C.dark;
    final reduce = MediaQuery.of(context).disableAnimations;
    final idle = dark ? C.techText2 : C.text2;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 10),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(33),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
            child: Container(
              height: 66,
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: dark ? const Color(0xFF102130).withValues(alpha: .66) : Colors.white.withValues(alpha: .66),
                borderRadius: BorderRadius.circular(33),
                border: Border.all(color: dark ? Colors.white.withValues(alpha: .14) : Colors.white.withValues(alpha: .75)),
              ),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                for (var i = 0; i < items.length; i++)
                  Semantics(
                    button: true,
                    selected: i == selected,
                    label: items[i].label,
                    excludeSemantics: true,
                    child: GestureDetector(
                      key: ValueKey('nav-${items[i].label}'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onTap(i),
                      child: AnimatedContainer(
                        duration: reduce ? Duration.zero : const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        height: 52,
                        constraints: const BoxConstraints(minWidth: 52),
                        padding: EdgeInsets.symmetric(horizontal: i == selected ? 20 : 0),
                        decoration: BoxDecoration(color: i == selected ? C.accent : Colors.transparent, borderRadius: BorderRadius.circular(26)),
                        child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(items[i].icon, size: 26, color: i == selected ? Colors.white : idle),
                          if (i == selected) ...[
                            const SizedBox(width: 8),
                            Text(items[i].label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
                          ],
                        ]),
                      ),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
