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
        decoration: BoxDecoration(
          color: color ?? C.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: borderColor ?? C.border),
        ),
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
  Color get fg => switch (this) {
        PayStatus.porResolver => C.warn,
        PayStatus.reembolsada => C.text2,
        PayStatus.pagada || PayStatus.acreditada => C.link,
        _ => C.ok,
      };
  Color get bg => switch (this) {
        PayStatus.porResolver => C.warnBg,
        PayStatus.reembolsada => C.divider,
        PayStatus.pagada || PayStatus.acreditada => C.accentSoft,
        _ => C.okBg,
      };
  IconData get icon => switch (this) {
        PayStatus.porResolver => Icons.priority_high_rounded,
        PayStatus.reembolsada => Icons.undo_rounded,
        PayStatus.pagada || PayStatus.acreditada => Icons.bolt_rounded,
        PayStatus.entregadaManual => Icons.back_hand_outlined,
        PayStatus.entregada => Icons.water_drop_rounded,
      };

  /// El caso normal (entregado) no necesita etiqueta en las listas.
  bool get isRoutine => this == PayStatus.entregada;
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});
  final PayStatus status;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(color: status.bg, borderRadius: BorderRadius.circular(20)),
        child: Text(status.label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: status.fg)),
      );
}

/// Ícono redondo con el estado del pago (el color nunca va solo: lleva ícono y etiqueta).
class StatusIcon extends StatelessWidget {
  const StatusIcon(this.status, {super.key, this.size = 40});
  final PayStatus status;
  final double size;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(color: status.bg, shape: BoxShape.circle),
          child: Icon(status.icon, size: size * .48, color: status.fg),
        ),
      );
}

/// Título grande de las pestañas, con algo opcional a la derecha.
class PageTitle extends StatelessWidget {
  const PageTitle(this.text, {super.key, this.trailing, this.subtitle});
  final String text;
  final String? subtitle;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 18),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Semantics(header: true, child: Text(text, style: Txt.title)),
              if (subtitle != null) ...[const SizedBox(height: 4), Text(subtitle!, style: Txt.body2)],
            ]),
          ),
          ?trailing,
        ]),
      );
}

/// Barra superior de las pantallas de detalle: botón de volver redondo y título.
class DetailHeader extends StatelessWidget {
  const DetailHeader({super.key, required this.title, this.subtitle, this.status});
  final String title;
  final String? subtitle;
  final Widget? status;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Material(
            color: C.surface,
            shape: CircleBorder(side: BorderSide(color: C.border)),
            child: IconButton(onPressed: () => Navigator.of(context).maybePop(), icon: Icon(Icons.arrow_back_rounded, size: 22, color: C.text), tooltip: 'Volver'),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Semantics(header: true, child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.4, height: 1.15))),
              if (subtitle != null) ...[const SizedBox(height: 2), Text(subtitle!, style: TextStyle(fontSize: 13, color: C.text2))],
              if (status != null) ...[const SizedBox(height: 6), status!],
            ]),
          ),
        ]),
      );
}

/// Píldora de estado con punto: "En línea", "Sin internet"…
class Pill extends StatelessWidget {
  const Pill({super.key, required this.text, required this.fg, required this.bg, this.icon});
  final String text;
  final Color fg, bg;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) Icon(icon, size: 13, color: fg) else Container(width: 7, height: 7, decoration: BoxDecoration(color: fg, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg))),
        ]),
      );
}

/// Fila clave–valor dentro de una tarjeta.
class FactRow extends StatelessWidget {
  const FactRow(this.k, this.v, {super.key, this.icon, this.divider = false, this.trailing, this.valueStyle});
  final String k, v;
  final IconData? icon;
  final bool divider;
  final Widget? trailing;
  final TextStyle? valueStyle;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(border: divider ? Border(bottom: BorderSide(color: C.divider)) : null),
        child: Row(children: [
          if (icon != null) ...[Icon(icon, size: 19, color: C.text2), const SizedBox(width: 12)],
          Text(k, style: TextStyle(fontSize: 14, color: C.text2)),
          const SizedBox(width: 12),
          Expanded(child: Text(v, textAlign: TextAlign.right, style: valueStyle ?? const TextStyle(fontSize: 14, fontWeight: FontWeight.w700))),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ]),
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
    return Material(
      color: ok ? C.surface : C.warnBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: ok ? C.border : C.warnBorder)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: ok ? C.okBg : C.warn.withValues(alpha: .14), borderRadius: BorderRadius.circular(13)),
              child: Icon(ok ? Icons.account_balance_rounded : Icons.account_balance_outlined, size: 21, color: ok ? C.ok : C.warn),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                const SizedBox(height: 1),
                Text(detail, style: TextStyle(fontSize: 12.5, color: C.text2)),
              ]),
            ),
            Icon(Icons.chevron_right_rounded, color: C.text2),
          ]),
        ),
      ),
    );
  }
}
