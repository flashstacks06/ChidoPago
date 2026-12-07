import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';

/// Un paso de la línea de tiempo: [ok] se pinta en verde, si no en ámbar.
class TimelineStep {
  const TimelineStep(this.title, this.detail, {this.ok = true});
  final String title, detail;
  final bool ok;
}

const centsReason = 'centavos por devolver';

/// Lo que pasó con el pago, explicado en el orden en que ocurrió.
List<TimelineStep> timeline(PaymentDetail d) {
  final p = d.payment;
  final steps = [TimelineStep('Pago recibido por CoDi', '${clock(p.datePaid)} · confirmado por pey')];

  switch (p.reason) {
    case centsReason:
      steps
        ..add(TimelineStep('Crédito enviado al módulo', 'Por ${money(p.creditPesos)}, los pesos enteros del pago'))
        ..add(TimelineStep('Quedan ${money(refundAmount(p))} por devolver', 'El módulo solo da crédito en pesos enteros', ok: false));
    case 'módulo desvinculado':
      steps.add(const TimelineStep('No se envió crédito', 'El módulo ya no estaba vinculado cuando llegó el pago', ok: false));
    case 'aviso de pago llegó tarde':
      steps.add(const TimelineStep('No se envió crédito', 'El aviso del pago llegó demasiado tarde para dar el agua', ok: false));
    case 'no se pudo enviar al módulo':
      steps.add(const TimelineStep('No se envió crédito', 'No hubo conexión con el módulo', ok: false));
    case 'el módulo no lo entregó':
      steps.add(const TimelineStep('El módulo no dio el crédito', 'La orden le llegó demasiado tarde', ok: false));
    case 'entrega sin confirmar':
      steps
        ..add(const TimelineStep('Crédito enviado al módulo', 'El módulo no confirmó que lo entregó'))
        ..add(const TimelineStep('Revisa antes de devolver', 'Pregunta al cliente si recibió su agua', ok: false));
    case 'monto fuera de rango':
      steps.add(TimelineStep('No se envió crédito', '${money(p.amount)} está fuera del rango del módulo (${money(d.minPesos)} a ${money(d.maxPesos)})', ok: false));
    default:
      if (p.status == PayStatus.porResolver) {
        steps.add(const TimelineStep('Falta resolver este pago', 'No se pudo dar el crédito al módulo', ok: false));
      }
  }

  switch (p.status) {
    case PayStatus.entregadaManual:
      steps.add(const TimelineStep('Marcado como entregado', 'Le diste su agua al cliente'));
    case PayStatus.reembolsada:
      steps.add(const TimelineStep('Reembolso registrado', 'Hecho por SPEI desde tu banco'));
    default:
  }
  return steps;
}

/// Lo que hay que devolver: solo los centavos si el resto ya se acreditó; todo si no se acreditó nada.
double refundAmount(Payment p) => p.reason == centsReason ? p.amount - p.creditPesos : p.amount;

class PaymentScreen extends StatelessWidget {
  const PaymentScreen({super.key, required this.folio});
  final int folio;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: AsyncView<PaymentDetail>(
            load: () => context.repo.payment(folio),
            builder: (context, d) => ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(12, 16, 20, 24),
              children: [
                Row(children: [
                  IconButton(onPressed: () => context.pop(), icon: const Icon(Icons.chevron_left, size: 28), tooltip: 'Volver'),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(d.payment.status == PayStatus.porResolver ? 'Pago por resolver' : 'Pago #${d.payment.folio}',
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                    ),
                  ),
                ]),
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Column(children: [
                    const SizedBox(height: 14),
                    _Hero(d: d),
                    const SizedBox(height: 14),
                    _Timeline(steps: timeline(d)),
                    const SizedBox(height: 14),
                    _Facts(d: d),
                    if (d.payment.status == PayStatus.porResolver) ...[
                      const SizedBox(height: 24),
                      _Actions(d: d),
                    ],
                  ]),
                ),
              ],
            ),
          ),
        ),
      );
}

class _Hero extends StatelessWidget {
  const _Hero({required this.d});
  final PaymentDetail d;
  @override
  Widget build(BuildContext context) {
    final p = d.payment;
    return Box(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: SizedBox(
        width: double.infinity,
        child: Column(children: [
          StatusChip(p.status),
          const SizedBox(height: 8),
          Text(money(p.amount), style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w800, height: 1.1, fontFeatures: tabular)),
          const SizedBox(height: 6),
          Text('Folio #${p.folio} · ${p.module} · ${clock(p.datePaid)}', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: C.text2)),
        ]),
      ),
    );
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline({required this.steps});
  final List<TimelineStep> steps;
  @override
  Widget build(BuildContext context) => Box(
        child: Column(children: [
          for (var i = 0; i < steps.length; i++) ...[
            if (i > 0) const SizedBox(height: 14),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 24, height: 24,
                decoration: BoxDecoration(color: steps[i].ok ? C.ok : C.warn, shape: BoxShape.circle),
                child: Icon(steps[i].ok ? Icons.check : Icons.priority_high, size: 15, color: C.dark ? C.bg : Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(steps[i].title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(steps[i].detail, style: TextStyle(fontSize: 12, color: C.text2, height: 1.3)),
                ]),
              ),
            ]),
          ],
        ]),
      );
}

class _Facts extends StatelessWidget {
  const _Facts({required this.d});
  final PaymentDetail d;

  /// "01M9…GW5": suficiente para reconocerla sin llenar la pantalla.
  String get _short => d.transactionId.length <= 10
      ? d.transactionId
      : '${d.transactionId.substring(0, 4)}…${d.transactionId.substring(d.transactionId.length - 3)}';

  @override
  Widget build(BuildContext context) => Box(
        padding: EdgeInsets.zero,
        child: Column(children: [
          InkWell(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            onTap: () async {
              await Clipboard.setData(ClipboardData(text: d.transactionId));
              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Transacción copiada')));
            },
            child: Semantics(label: 'Copiar transacción CoDi', child: _row('Transacción CoDi', _short, mono: true, border: true, copy: true)),
          ),
          _row('Módulo', d.payment.module),
        ]),
      );

  Widget _row(String k, String v, {bool mono = false, bool border = false, bool copy = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(border: border ? Border(bottom: BorderSide(color: C.border)) : null),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Flexible(child: Text(k, style: TextStyle(fontSize: 13, color: C.text2))),
          const SizedBox(width: 12),
          Text(v, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, fontFamily: mono ? 'monospace' : null)),
          if (copy) ...[const SizedBox(width: 8), Icon(Icons.copy_rounded, size: 16, color: C.text2)],
        ]),
      );
}

class _Actions extends StatefulWidget {
  const _Actions({required this.d});
  final PaymentDetail d;
  @override
  State<_Actions> createState() => _ActionsState();
}

class _ActionsState extends State<_Actions> {
  bool _busy = false;

  Future<void> _resolve(Resolution how) async {
    final p = widget.d.payment;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _Confirm(how: how, payment: p, receivedAt: widget.d.receivedAt),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final repo = context.repo;
    final app = context.app;
    try {
      await repo.resolvePayment(p.folio, how);
      app.refresh(); // recarga detalle, lista e Inicio
      messenger.showSnackBar(SnackBar(content: Text(how == Resolution.entregado ? 'Marcado como entregado' : 'Reembolso registrado')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final onlyRefund = widget.d.payment.reason == centsReason;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!onlyRefund) ...[
        SizedBox(
          height: 52,
          child: FilledButton(
            onPressed: _busy ? null : () => _resolve(Resolution.entregado),
            style: FilledButton.styleFrom(backgroundColor: C.accent, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
            child: const Text('Ya le di su agua · marcar entregado', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          ),
        ),
        const SizedBox(height: 10),
      ],
      SizedBox(
        height: 52,
        child: OutlinedButton(
          onPressed: _busy ? null : () => _resolve(Resolution.reembolsado),
          style: OutlinedButton.styleFrom(side: BorderSide(color: C.border2), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
          child: Text('Registrar reembolso por SPEI', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: C.warn)),
        ),
      ),
    ]);
  }
}

class _Confirm extends StatelessWidget {
  const _Confirm({required this.how, required this.payment, required this.receivedAt});
  final Resolution how;
  final Payment payment;
  final DateTime receivedAt;

  @override
  Widget build(BuildContext context) {
    final refund = how == Resolution.reembolsado;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.of(context).padding.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(refund ? 'Registrar reembolso de ${money(refundAmount(payment))}' : 'Marcar como entregado',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        Text(
          refund
              ? 'ChidoPago no devuelve dinero: la transferencia la haces tú por SPEI desde tu banco. '
                  'Para ubicar a quien pagó, busca en tu banco un depósito CoDi de ${money(payment.amount)} recibido a las ${clock(payment.datePaid)}.\n\n'
                  'Registra esto solo cuando ya hayas hecho la transferencia.'
              : 'Confirma que ya le diste su agua al cliente por otro medio. El pago quedará como entregado manual y no se puede deshacer.',
          style: TextStyle(fontSize: 14, color: C.text2, height: 1.4),
        ),
        const SizedBox(height: 20),
        SizedBox(
          height: 52,
          child: FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(backgroundColor: refund ? C.warn : C.accent, foregroundColor: refund && C.dark ? C.bg : Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
            child: Text(refund ? 'Ya hice el reembolso' : 'Sí, ya la entregué', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          ),
        ),
        const SizedBox(height: 8),
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text('Cancelar', style: TextStyle(color: C.text2, fontWeight: FontWeight.w600))),
      ]),
    );
  }
}
