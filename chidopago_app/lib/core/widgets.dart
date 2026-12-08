import 'dart:async';
import 'package:flutter/material.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import 'theme.dart';

/// Tarjeta con borde, como en los diseños (blanca en claro, superficie azulada en oscuro).
class Box extends StatelessWidget {
  const Box({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.color, this.borderColor});
  final Widget child;
  final EdgeInsets padding;
  final Color? color, borderColor;
  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(color: color ?? C.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: borderColor ?? C.border)),
        child: child,
      );
}

extension PayStatusUi on PayStatus {
  String get label => switch (this) {
        PayStatus.pagada => 'Pagado',
        PayStatus.acreditada => 'Acreditado',
        PayStatus.entregada => 'Entregado',
        PayStatus.porResolver => 'Por resolver',
        PayStatus.reembolsada => 'Reembolsado',
        PayStatus.entregadaManual => 'Entregado',
      };
  Color get fg => this == PayStatus.porResolver ? C.warn : C.ok;
  Color get bg => this == PayStatus.porResolver ? C.warnBg : C.okBg;
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});
  final PayStatus status;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: status.bg, borderRadius: BorderRadius.circular(10)),
        child: Text(status.label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: status.fg)),
      );
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, required this.onRetry});
  final Object error;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.cloud_off, size: 40, color: C.gray),
            const SizedBox(height: 12),
            Text('$error', textAlign: TextAlign.center, style: TextStyle(color: C.text2)),
            const SizedBox(height: 16),
            OutlinedButton(onPressed: onRetry, child: const Text('Reintentar')),
          ]),
        ),
      );
}

/// Carga datos, muestra spinner/error con reintento, permite jalar para
/// refrescar y se recarga solo (sin parpadeo) cuando el backend avisa de cambios.
class AsyncView<T> extends StatefulWidget {
  const AsyncView({super.key, required this.load, required this.builder});
  final Future<T> Function() load;
  /// Debe devolver un widget desplazable (ListView) para que funcione el refresh.
  final Widget Function(BuildContext context, T data) builder;
  @override
  State<AsyncView<T>> createState() => _AsyncViewState<T>();
}

class _AsyncViewState<T> extends State<AsyncView<T>> {
  T? _data;
  Object? _error;
  bool _loading = true;
  StreamSubscription<void>? _sub;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_sub == null) {
      _sub = context.app.changes.listen((_) => _load());
      _load();
    }
  }

  Future<void> _load({bool showSpinner = false}) async {
    if (showSpinner) setState(() => _loading = true);
    try {
      final d = await widget.load();
      if (mounted) setState(() { _data = d; _error = null; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e; _loading = false; });
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data != null) return RefreshIndicator(onRefresh: _load, child: widget.builder(context, data));
    if (_loading) return const Center(child: CircularProgressIndicator());
    return ErrorView(error: _error!, onRetry: () => _load(showSpinner: true));
  }
}

/// Acceso a la cuenta de banco con su estado; se usa en Inicio y en Cuenta.
class BankCard extends StatelessWidget {
  const BankCard({super.key, required this.status, required this.onTap});
  final BankStatus status;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final (title, detail) = switch (status) {
      BankStatus.none => ('Registra tu cuenta de banco', 'Es necesaria para vincular módulos.'),
      BankStatus.pending || BankStatus.processing => ('Tu cuenta se está registrando', 'Hasta 5 días hábiles. Toca para ver el avance.'),
      BankStatus.error => ('No se pudo registrar tu cuenta', 'Revisa los datos y envíalos de nuevo.'),
      BankStatus.active => ('Cuenta de banco activa', 'Los pagos llegan directo a tu cuenta.'),
    };
    final ok = status == BankStatus.active;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Box(
        color: ok ? null : C.warnBg,
        borderColor: ok ? null : C.warnBorder,
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          Icon(ok ? Icons.account_balance : Icons.account_balance_outlined, color: ok ? C.ok : C.warn),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
              Text(detail, style: TextStyle(fontSize: 12, color: C.text2)),
            ]),
          ),
          Icon(Icons.chevron_right, color: C.text2),
        ]),
      ),
    );
  }
}
