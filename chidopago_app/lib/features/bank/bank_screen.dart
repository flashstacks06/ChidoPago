import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../auth/auth_scaffold.dart';

/// Cuenta donde cobra el negocio: formulario para registrarla en pey y avance del registro.
class BankScreen extends StatelessWidget {
  const BankScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 20, 0),
              child: Row(children: [
                IconButton(onPressed: () => context.canPop() ? context.pop() : context.go('/cuenta'), icon: const Icon(Icons.chevron_left, size: 28), tooltip: 'Volver'),
                const Expanded(child: Text('Cuenta de banco', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800))),
              ]),
            ),
            Expanded(
              child: AsyncView<BankAccount>(
                load: context.repo.bank,
                builder: (context, bank) => ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                  children: [bank.needsForm ? _BankForm(failed: bank.status == BankStatus.error, reason: bank.error) : _Progress(bank: bank)],
                ),
              ),
            ),
          ]),
        ),
      );
}

/// Dígito verificador de la CLABE: detecta un número mal escrito antes de mandarlo.
bool validClabe(String c) {
  if (!RegExp(r'^\d{18}$').hasMatch(c)) return false;
  var sum = 0;
  for (var i = 0; i < 17; i++) {
    sum += (int.parse(c[i]) * const [3, 7, 1][i % 3]) % 10;
  }
  return (10 - sum % 10) % 10 == int.parse(c[17]);
}

class _BankForm extends StatefulWidget {
  const _BankForm({required this.failed, this.reason});
  final bool failed;
  final String? reason;
  @override
  State<_BankForm> createState() => _BankFormState();
}

class _BankFormState extends State<_BankForm> with SubmitState {
  final _holder = TextEditingController();
  final _clabe = TextEditingController();
  final _rfc = TextEditingController();
  bool _isBusiness = false;

  @override
  void dispose() {
    _holder.dispose();
    _clabe.dispose();
    _rfc.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final holder = _holder.text.trim();
    final clabe = _clabe.text.replaceAll(RegExp(r'\s'), '');
    final rfc = _rfc.text.trim().toUpperCase();
    final problem = !validClabe(clabe)
        ? 'Revisa la CLABE: son 18 dígitos y alguno no coincide'
        : holder.isEmpty
            ? 'Escribe el nombre del titular como aparece en el banco'
            : rfc.isNotEmpty && rfc.length != (_isBusiness ? 12 : 13)
                ? 'El RFC de ${_isBusiness ? 'una empresa tiene 12' : 'una persona tiene 13'} caracteres'
                : null;
    if (problem != null) {
      setState(() => error = problem);
      return;
    }
    // Una vez registrada no se puede cambiar desde la app: se confirma antes.
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Los datos son correctos?'),
        content: Text('CLABE $clabe\nTitular: $holder\n\nAhí llegarán los pagos de tus clientes. Después no podrás cambiarla desde la app.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Revisar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Registrar')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final app = context.app;
    await submit(() async {
      await app.repo.registerBank(holder: holder, clabe: clabe, isBusiness: _isBusiness, taxId: rfc.isEmpty ? null : rfc);
      app.refresh();
    });
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('¿Dónde recibes tu dinero?', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text('Los pagos de tus clientes llegan directo a tu cuenta. ChidoPago nunca toca tu dinero.', style: TextStyle(fontSize: 14, color: C.text2, height: 1.4)),
        const SizedBox(height: 16),
        if (widget.failed) ...[
          Box(
            color: C.warnBg,
            borderColor: C.warnBorder,
            child: Text('El registro anterior no se pudo completar${widget.reason == null ? '' : ': ${widget.reason}'}. Revisa los datos y envíalos de nuevo.',
                style: TextStyle(fontSize: 13, color: C.warn, fontWeight: FontWeight.w600, height: 1.35)),
          ),
          const SizedBox(height: 16),
        ],
        LabeledField(label: 'CLABE interbancaria (18 dígitos)', controller: _clabe, keyboard: TextInputType.number, action: TextInputAction.next),
        LabeledField(label: 'Titular de la cuenta (nombre legal)', controller: _holder, action: TextInputAction.next),
        SegmentedButton<bool>(
          segments: const [ButtonSegment(value: false, label: Text('Persona')), ButtonSegment(value: true, label: Text('Empresa'))],
          selected: {_isBusiness},
          onSelectionChanged: (s) => setState(() => _isBusiness = s.first),
        ),
        const SizedBox(height: 16),
        LabeledField(label: 'RFC (opcional)', controller: _rfc, onSubmit: _submit),
        Text('Tu banco debe tener CoDi. El registro tarda hasta 5 días hábiles.', style: TextStyle(fontSize: 13, color: C.text2, height: 1.35)),
        const SizedBox(height: 16),
        errorText(),
        PrimaryButton(label: 'Registrar mi cuenta', busy: busy, onPressed: _submit),
      ]);
}

class _Progress extends StatelessWidget {
  const _Progress({required this.bank});
  final BankAccount bank;

  Widget _step(String title, String detail, {required bool done, bool current = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(done ? Icons.check_circle : (current ? Icons.hourglass_top : Icons.radio_button_unchecked), size: 22, color: done ? C.ok : (current ? C.link : C.gray)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              Text(detail, style: TextStyle(fontSize: 13, color: C.text2, height: 1.35)),
            ]),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final active = bank.status == BankStatus.active;
    final processing = bank.status == BankStatus.processing;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(active ? '¡Ya puedes cobrar con CoDi!' : 'Tu cuenta se está registrando', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      Text(
        [if (bank.holder != null) bank.holder!, if (bank.last4 != null) 'CLABE terminación ****${bank.last4}'].join(' · '),
        style: TextStyle(fontSize: 14, color: C.text2),
      ),
      const SizedBox(height: 18),
      Box(
        child: Column(children: [
          _step('Datos enviados', 'pey recibió tu cuenta.', done: true),
          _step('Registro en Banxico', active ? 'Completado.' : (processing ? 'En proceso. Tarda hasta 5 días hábiles.' : 'En espera de envío. Tarda hasta 5 días hábiles.'), done: active, current: !active),
          _step('Cuenta activa', active ? 'El técnico ya puede vincular tus módulos.' : 'Cuando se active podrás vincular módulos.', done: active),
        ]),
      ),
      const SizedBox(height: 12),
      if (!active) Text('Jala hacia abajo para actualizar.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: C.text2)),
    ]);
  }
}
