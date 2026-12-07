import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../state/app_state.dart';
import '../auth/auth_scaffold.dart';

/// Alta de un módulo nuevo. El módulo ya viene flasheado con su número (y su usuario MQTT); aquí se
/// registra en el servidor: se crea el QR fijo del cliente en pey y se le manda su configuración.
class TechNewModuleScreen extends StatefulWidget {
  const TechNewModuleScreen({super.key});
  @override
  State<TechNewModuleScreen> createState() => _TechNewModuleScreenState();
}

class _TechNewModuleScreenState extends State<TechNewModuleScreen> with SubmitState {
  final _id = TextEditingController();
  final _name = TextEditingController();
  final _business = TextEditingController();
  final _min = TextEditingController();
  final _max = TextEditingController();

  @override
  void dispose() {
    for (final c in [_id, _name, _business, _min, _max]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Revisa lo escrito. Devuelve el error, o null si todo está bien.
  String? _check() {
    if (!RegExp(r'^[a-z0-9-]{3,32}$').hasMatch(_id.text.trim())) {
      return 'El número del módulo usa minúsculas, números y guiones (3 a 32), como cp-0002';
    }
    final name = _name.text.trim();
    if (name.isEmpty) return 'Escribe el nombre que verá el cliente en su pantalla y en CoDi';
    if (name.length > 40) return 'El nombre puede tener hasta 40 caracteres';
    final b = _business.text.trim();
    if (b.isNotEmpty && !RegExp(r'^CP-\d{5}$').hasMatch(b.toUpperCase())) return 'El número de negocio se ve como CP-48213';
    final mn = _min.text.trim(), mx = _max.text.trim();
    if ((mn.isNotEmpty && int.tryParse(mn) == null) || (mx.isNotEmpty && int.tryParse(mx) == null)) return 'El mínimo y el máximo son pesos enteros';
    if ((int.tryParse(mn) ?? 1) < 1 || (int.tryParse(mx) ?? 200) < 1) return 'El mínimo y el máximo deben ser al menos \$1';
    if ((int.tryParse(mn) ?? 1) > (int.tryParse(mx) ?? 200)) return 'El mínimo no puede ser mayor que el máximo';
    return null;
  }

  Future<void> _submit() async {
    final problem = _check();
    if (problem != null) {
      setState(() => error = problem);
      return;
    }
    // El QR de pey no se puede borrar: se pide confirmar antes de crearlo.
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Crear el módulo?'),
        content: Text('Se creará un QR fijo en pey con el nombre "${_name.text.trim()}". Ese QR no se puede borrar después.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Revisar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Crear')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await submit(() async {
      final m = await context.repo.createModule(
        id: _id.text.trim(),
        name: _name.text.trim(),
        businessNumber: _business.text.trim().isEmpty ? null : _business.text.trim().toUpperCase(),
        minPesos: int.tryParse(_min.text.trim()),
        maxPesos: int.tryParse(_max.text.trim()),
      );
      if (mounted) context.pop(m);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 20, 24),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              Row(children: [
                IconButton(onPressed: () => context.pop(), icon: const Icon(Icons.chevron_left, size: 28), tooltip: 'Volver'),
                const Expanded(child: Text('Módulo nuevo', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800))),
              ]),
              Padding(
                padding: const EdgeInsets.only(left: 8, top: 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Box(
                    color: C.accentSoft,
                    borderColor: C.accentSoft,
                    child: Text('El módulo ya debe estar flasheado con su número y su usuario MQTT. Aquí se registra: se crea el QR fijo del cliente y se le manda su configuración.',
                        style: TextStyle(fontSize: 12, color: C.text, height: 1.4)),
                  ),
                  const SizedBox(height: 16),
                  LabeledField(label: 'Número del módulo', controller: _id, action: TextInputAction.next),
                  LabeledField(label: 'Nombre del negocio (pantalla y concepto de CoDi)', controller: _name, action: TextInputAction.next),
                  LabeledField(label: 'Número de negocio del cliente (opcional)', controller: _business, action: TextInputAction.next),
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: LabeledField(label: 'Mínimo \$ (opcional)', controller: _min, keyboard: TextInputType.number, action: TextInputAction.next)),
                    const SizedBox(width: 12),
                    Expanded(child: LabeledField(label: 'Máximo \$ (opcional)', controller: _max, keyboard: TextInputType.number, onSubmit: _submit)),
                  ]),
                  Text('Sin número de negocio el módulo queda sin dueño y aparece en la app del cliente cuando se vincule. Mínimo y máximo: \$1 y \$200 si los dejas vacíos.',
                      style: TextStyle(fontSize: 12, color: C.text2, height: 1.35)),
                  const SizedBox(height: 16),
                  errorText(),
                  PrimaryButton(label: 'Dar de alta', busy: busy, onPressed: _submit),
                ]),
              ),
            ],
          ),
        ),
      );
}
