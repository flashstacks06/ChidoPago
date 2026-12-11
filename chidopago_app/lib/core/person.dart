import 'package:flutter/material.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import 'theme.dart';

/// "Ana López" -> "AL". Sin nombre usable, "?".
String initials(String name) {
  final w = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (w.isEmpty) return '?';
  final first = w.first.characters.first;
  return (w.length > 1 ? '$first${w.last.characters.first}' : first).toUpperCase();
}

/// Avatar con iniciales: azul para el dueño, naranja para el técnico.
class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.name, required this.isTech, this.size = 48});
  final String name;
  final bool isTech;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isTech ? const [Color(0xFFD97706), Color(0xFFA04A00)] : const [Color(0xFF29A3E8), Color(0xFF0277BD)],
            ),
          ),
          child: Text(initials(name), textScaler: TextScaler.noScaling, style: TextStyle(fontSize: size * .36, fontWeight: FontWeight.w800, color: Colors.white)),
        ),
      );
}

class RoleChip extends StatelessWidget {
  const RoleChip({super.key, required this.isTech});
  final bool isTech;

  @override
  Widget build(BuildContext context) {
    final color = isTech ? C.warn : C.link;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(isTech ? Icons.build_outlined : Icons.storefront_outlined, size: 12, color: color),
        const SizedBox(width: 4),
        Text(isTech ? 'Técnico' : 'Dueño', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
      ]),
    );
  }
}

/// Encabezado con la persona que inició sesión. Tocarlo permite poner o cambiar su nombre.
class PersonHeader extends StatelessWidget {
  const PersonHeader({super.key, required this.profile, this.compact = false});
  final Profile profile;

  /// En Inicio: saludo con el primer nombre, sin etiqueta de rol.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = profile;
    final subtitle = p.isTech ? 'ID ${p.businessNumber}' : '${p.businessName} · ${p.businessNumber}';
    if (compact) {
      final first = p.name.trim().split(RegExp(r'\s+')).first;
      return InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => editName(context, p.name),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Avatar(name: p.displayName, isTech: p.isTech, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.name.isEmpty ? 'Agrega tu nombre' : 'Hola, $first', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
                const SizedBox(height: 1),
                Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: C.text2)),
              ]),
            ),
          ]),
        ),
      );
    }
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => editName(context, p.name),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Avatar(name: p.displayName, isTech: p.isTech, size: 52),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.name.isEmpty ? 'Agrega tu nombre' : 'Hola, ${p.name}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Row(children: [
                RoleChip(isTech: p.isTech),
                const SizedBox(width: 8),
                Expanded(child: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: C.text2))),
              ]),
            ]),
          ),
          Icon(Icons.edit_outlined, size: 18, color: C.text2),
        ]),
      ),
    );
  }
}

Future<void> editName(BuildContext context, String current) async {
  final app = context.app;
  final messenger = ScaffoldMessenger.of(context);
  final name = await showDialog<String>(context: context, builder: (_) => _NameDialog(current: current));
  if (name == null || name.isEmpty || name == current) return;
  try {
    await app.updateName(name);
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('$e')));
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.current});
  final String current;
  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _c = TextEditingController(text: widget.current);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Tu nombre'),
        content: TextField(controller: _c, autofocus: true, maxLength: 40, textCapitalization: TextCapitalization.words, onSubmitted: (v) => Navigator.pop(context, v.trim())),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(context, _c.text.trim()), child: const Text('Guardar')),
        ],
      );
}
