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
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: C.accent,
          body: SafeArea(
            child: AsyncView<PaymentDetail>(
              load: () => context.repo.payment(folio),
              builder: (context, d) => LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight - 28),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      _Back(title: d.payment.status == PayStatus.porResolver ? 'Pago por resolver' : 'Pago #${d.payment.folio}'),
                      const SizedBox(height: 16),
                      _Ticket(d: d),
                      if (d.payment.status == PayStatus.porResolver) ...[
                        const SizedBox(height: 28),
                        _Actions(d: d),
                      ],
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

class _Back extends StatelessWidget {
  const _Back({required this.title});
  final String title;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => Navigator.of(context).maybePop(),
        child: Semantics(
          button: true,
          label: 'Volver',
          excludeSemantics: true,
          child: SizedBox(
            height: 44,
            child: Row(children: [
              const Icon(Icons.chevron_left_rounded, size: 34, color: Colors.white),
              const SizedBox(width: 6),
              Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.2, color: Colors.white))),
            ]),
          ),
        ),
      );
}

/// Borde dentado del ticket: triángulos de 16 x 8 como en el canvas.
class _Teeth extends CustomPainter {
  const _Teeth({required this.top});
  final bool top;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    final n = (size.width / 16).ceil();
    final off = (size.width - n * 16) / 2;
    for (var i = 0; i < n; i++) {
      final x = off + i * 16;
      if (top) {
        path
          ..moveTo(x, 8)
          ..lineTo(x + 8, 0)
          ..lineTo(x + 16, 8)
          ..close();
      } else {
        path
          ..moveTo(x, 0)
          ..lineTo(x + 8, 8)
          ..lineTo(x + 16, 0)
          ..close();
      }
    }
    canvas.drawPath(path, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_Teeth old) => false;
}

class _Dashed extends StatelessWidget {
  const _Dashed({this.dotted = false});
  final bool dotted;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) => CustomPaint(size: Size(c.maxWidth, 2), painter: _DashPainter(dotted)),
      );
}

class _DashPainter extends CustomPainter {
  const _DashPainter(this.dotted);
  final bool dotted;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = dotted ? const Color(0xFFA9B7C1) : const Color(0xFFC3CFD7)
      ..strokeWidth = 2
      ..strokeCap = dotted ? StrokeCap.round : StrokeCap.butt;
    final dash = dotted ? 0.1 : 6.0;
    final gap = dotted ? 4.0 : 4.0;
    for (double x = 0; x < size.width; x += dash + gap) {
      canvas.drawLine(Offset(x, 1), Offset(x + dash, 1), paint);
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => false;
}

class _Ticket extends StatelessWidget {
  const _Ticket({required this.d});
  final PaymentDetail d;

  String get _short => d.transactionId.length <= 10 ? d.transactionId : '${d.transactionId.substring(0, 4)}…${d.transactionId.substring(d.transactionId.length - 3)}';

  /// Lo que pasó, en una frase: los pasos que no salieron bien.
  String? get _note {
    final bad = timeline(d).where((t) => !t.ok).toList();
    if (bad.isEmpty) return null;
    final p = d.payment;
    if (p.reason == 'monto fuera de rango') {
      return '${money(p.amount)} está fuera del rango del módulo (${money(d.minPesos)} a ${money(d.maxPesos)}), por eso no se mandó crédito. Entrega el agua o devuelve el dinero.';
    }
    return bad.map((t) => '${t.title}. ${t.detail}.').join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final p = d.payment;
    final pending = p.status == PayStatus.porResolver;
    final stampColor = pending ? C.warn : p.status.fg;
    final business = context.app.profile?.businessName ?? '';
    final lines = <(String, String)>[
      ('Folio', '${p.folio}'),
      ('Hora del pago', clock(p.datePaid)),
      ('Pago CoDi', 'Recibido'),
      ('Crédito al módulo', money(p.creditPesos.toDouble())),
      if (pending || p.status == PayStatus.reembolsada) ('Por devolver', money(refundAmount(p))),
    ];
    const ink = Color(0xFF10212E);
    const ink2 = Color(0xFF4A5A67);
    final note = _note;
    return Column(children: [
        const SizedBox(height: 8, width: double.infinity, child: CustomPaint(painter: _Teeth(top: true))),
        Container(
          decoration: BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(color: const Color(0xFF001E37).withValues(alpha: .3), blurRadius: 18, offset: const Offset(0, 10))]),
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 6),
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: ink, fontSize: 15),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Column(children: [
                const Icon(Icons.water_drop, size: 26, color: Color(0xFF0277BD)),
                const SizedBox(height: 4),
                Text(p.module, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                if (business.isNotEmpty) Text(business, style: const TextStyle(fontSize: 13, color: ink2)),
                const SizedBox(height: 14),
              ]),
              const _Dashed(),
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 16, 0, 12),
                child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                  FittedBox(fit: BoxFit.scaleDown, child: Text(money(p.amount), style: Txt.money(84, color: p.status == PayStatus.reembolsada ? ink2 : ink, ls: -1.5))),
                  Positioned(right: -4, bottom: 2, child: Container(color: Colors.white, child: Stamp(p.status.label, color: stampColor, size: 17, angle: -.14))),
                ]),
              ),
              const SizedBox(height: 6),
              for (final (k, v) in lines)
                Padding(
                  padding: const EdgeInsets.only(bottom: 11),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Flexible(child: Text(k, style: const TextStyle(color: ink2))),
                    const Expanded(child: Padding(padding: EdgeInsets.fromLTRB(8, 0, 8, 4), child: _Dashed(dotted: true))),
                    Text(v, style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: tabular)),
                  ]),
                ),
              const SizedBox(height: 5),
              const _Dashed(),
              if (note != null) Padding(padding: const EdgeInsets.only(top: 14), child: Text(note, style: const TextStyle(fontSize: 15, height: 1.45))),
              const SizedBox(height: 14),
              const _Dashed(),
              InkWell(
                onTap: () async {
                  await Clipboard.setData(ClipboardData(text: d.transactionId));
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Transacción copiada')));
                },
                child: Semantics(
                  label: 'Copiar transacción CoDi',
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(children: [
                      const Expanded(child: Text('Transacción CoDi', style: TextStyle(fontSize: 13, color: ink2))),
                      Text(_short, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: .5, fontFeatures: tabular)),
                      const SizedBox(width: 8),
                      const SizedBox(width: 28, height: 36, child: Icon(Icons.copy_rounded, size: 20, color: Color(0xFF0277BD))),
                    ]),
                  ),
                ),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 8, width: double.infinity, child: CustomPaint(painter: _Teeth(top: false))),
      ]);
  }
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
          height: 54,
          child: FilledButton.icon(
            onPressed: _busy ? null : () => _resolve(Resolution.entregado),
            style: FilledButton.styleFrom(backgroundColor: C.coin, foregroundColor: C.ink, textStyle: const TextStyle(fontFamily: 'Archivo', fontSize: 17, fontWeight: FontWeight.w700)),
            icon: const Icon(Icons.water_drop, size: 20),
            label: const Text('Ya le di su agua'),
          ),
        ),
        const SizedBox(height: 10),
      ],
      SizedBox(
        height: 54,
        child: OutlinedButton(
          onPressed: _busy ? null : () => _resolve(Resolution.reembolsado),
          style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white, width: 2), textStyle: const TextStyle(fontFamily: 'Archivo', fontSize: 16, fontWeight: FontWeight.w600)),
          child: const Text('Registrar reembolso por SPEI'),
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
