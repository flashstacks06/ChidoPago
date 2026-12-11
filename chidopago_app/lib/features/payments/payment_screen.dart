import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              children: [
                DetailHeader(title: d.payment.status == PayStatus.porResolver ? 'Pago por resolver' : 'Pago #${d.payment.folio}'),
                _Hero(d: d),
                const SizedBox(height: 12),
                _Timeline(steps: timeline(d)),
                const SizedBox(height: 12),
                _Facts(d: d),
                if (d.payment.status == PayStatus.porResolver) ...[
                  const SizedBox(height: 24),
                  _Actions(d: d),
                ],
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
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 22),
      child: SizedBox(
        width: double.infinity,
        child: Column(children: [
          StatusIcon(p.status, size: 52),
          const SizedBox(height: 12),
          Text(money(p.amount), style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w800, height: 1.05, letterSpacing: -1.2, fontFeatures: tabular)),
          const SizedBox(height: 8),
          StatusChip(p.status),
          const SizedBox(height: 10),
          Text('${p.module} · ${clock(p.datePaid)}', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: C.text2)),
        ]),
      ),
    );
  }
}

/// Lo que pasó, en orden, unido por una línea vertical.
class _Timeline extends StatelessWidget {
  const _Timeline({required this.steps});
  final List<TimelineStep> steps;
  @override
  Widget build(BuildContext context) => Box(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('QUÉ PASÓ', style: Txt.eyebrow),
          const SizedBox(height: 14),
          for (var i = 0; i < steps.length; i++)
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SizedBox(
                  width: 26,
                  child: Column(children: [
                    Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(color: steps[i].ok ? C.okBg : C.warnBg, shape: BoxShape.circle, border: Border.all(color: steps[i].ok ? C.ok : C.warn, width: 2)),
                      child: Icon(steps[i].ok ? Icons.check_rounded : Icons.priority_high_rounded, size: 14, color: steps[i].ok ? C.ok : C.warn),
                    ),
                    if (i < steps.length - 1) Expanded(child: Container(width: 2, margin: const EdgeInsets.symmetric(vertical: 3), color: C.border2)),
                  ]),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 3, bottom: 16),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(steps[i].title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(steps[i].detail, style: TextStyle(fontSize: 13, color: C.text2, height: 1.35)),
                    ]),
                  ),
                ),
              ]),
            ),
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
          FactRow('Folio', '#${d.payment.folio}', icon: Icons.tag_rounded, divider: true),
          FactRow('Módulo', d.payment.module, icon: Icons.water_drop_outlined, divider: true),
          InkWell(
            borderRadius: const BorderRadius.vertical(bottom: Radius.circular(18)),
            onTap: () async {
              await Clipboard.setData(ClipboardData(text: d.transactionId));
              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Transacción copiada')));
            },
            child: Semantics(
              label: 'Copiar transacción CoDi',
              child: FactRow('Transacción CoDi', _short,
                  icon: Icons.receipt_outlined,
                  valueStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, fontFeatures: tabular, letterSpacing: 0.4),
                  trailing: Icon(Icons.copy_rounded, size: 16, color: C.link)),
            ),
          ),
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
        FilledButton.icon(
          onPressed: _busy ? null : () => _resolve(Resolution.entregado),
          icon: const Icon(Icons.water_drop_rounded, size: 20),
          label: const Text('Ya le di su agua · marcar entregado'),
        ),
        const SizedBox(height: 10),
      ],
      OutlinedButton.icon(
        onPressed: _busy ? null : () => _resolve(Resolution.reembolsado),
        style: OutlinedButton.styleFrom(foregroundColor: C.warn),
        icon: const Icon(Icons.undo_rounded, size: 20),
        label: const Text('Registrar reembolso por SPEI'),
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
            style: FilledButton.styleFrom(backgroundColor: refund ? C.warn : C.accent, foregroundColor: refund && C.dark ? C.bg : Colors.white),
            child: Text(refund ? 'Ya hice el reembolso' : 'Sí, ya la entregué'),
          ),
        ),
        const SizedBox(height: 8),
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text('Cancelar', style: TextStyle(color: C.text2, fontWeight: FontWeight.w600))),
      ]),
    );
  }
}
