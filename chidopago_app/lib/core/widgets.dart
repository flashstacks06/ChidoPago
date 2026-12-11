import 'dart:async';
import 'package:flutter/material.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import 'theme.dart';

/// Recuadro con borde fino (radio 10, el mismo de botones y campos).
class Box extends StatelessWidget {
  const Box({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.color, this.borderColor});
  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  final Color? borderColor;
  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(color: color ?? C.surface, borderRadius: BorderRadius.circular(10), border: Border.all(color: borderColor ?? C.border)),
        child: child,
      );
}

/// Luz de estado de un módulo: verde con halo si está en línea, aro gris si no.
class Led extends StatelessWidget {
  const Led({super.key, required this.on, this.color});
  final bool on;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final c = color ?? (on ? C.ok : C.gray);
    return ExcludeSemantics(
      child: Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: on ? c : Colors.transparent,
          border: on ? null : Border.all(color: c, width: 2),
          boxShadow: on ? [BoxShadow(color: c.withValues(alpha: .22), spreadRadius: 4)] : null,
        ),
      ),
    );
  }
}

/// Sello a mano alzada, como el que se pone en un ticket: "POR RESOLVER".
class Stamp extends StatelessWidget {
  const Stamp(this.text, {super.key, required this.color, this.size = 11, this.angle = -.07});
  final String text;
  final Color color;
  final double size;
  final double angle;
  @override
  Widget build(BuildContext context) => Transform.rotate(
        angle: angle,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: size * .55, vertical: size * .1),
          decoration: BoxDecoration(border: Border.all(color: color, width: size > 14 ? 3 : 2), borderRadius: BorderRadius.circular(size > 14 ? 5 : 3)),
          child: Text(text.toUpperCase(),
              style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, color: color, letterSpacing: size * .06, fontVariations: const [FontVariation('wdth', 75), FontVariation('wght', 800)])),
        ),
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

  /// El caso normal (entregado) no necesita etiqueta en las listas.
  bool get isRoutine => this == PayStatus.entregada;
}

/// Título grande de las pestañas, con algo opcional a la derecha.
class PageTitle extends StatelessWidget {
  const PageTitle(this.text, {super.key, this.trailing, this.subtitle});
  final String text;
  final String? subtitle;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Semantics(header: true, child: Text(text, style: Txt.title)),
              if (subtitle != null) ...[const SizedBox(height: 6), Text(subtitle!, style: Txt.body2)],
            ]),
          ),
          ?trailing,
        ]),
      );
}

/// Barra superior de las pantallas de detalle: flecha de volver y título.
class DetailHeader extends StatelessWidget {
  const DetailHeader({super.key, required this.title, this.status, this.color});
  final String title;

  /// Línea de estado bajo el título (por ejemplo, la luz y "En línea").
  final Widget? status;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final fg = color ?? C.text;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
          onTap: () => Navigator.of(context).maybePop(),
          borderRadius: BorderRadius.circular(22),
          child: Semantics(
            button: true,
            label: 'Volver',
            excludeSemantics: true,
            child: SizedBox(
              height: 48,
              child: Row(children: [
                Icon(Icons.chevron_left_rounded, size: 34, color: fg),
                const SizedBox(width: 4),
                Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.2, color: fg))),
              ]),
            ),
          ),
        ),
        if (status != null) Padding(padding: const EdgeInsets.only(left: 38), child: status),
      ]),
    );
  }
}

/// Fila clave–valor con línea fina debajo.
class FactRow extends StatelessWidget {
  const FactRow(this.k, this.v, {super.key, this.divider = true, this.trailing, this.onTap, this.valueStyle, this.keyColor});
  final String k, v;
  final bool divider;
  final Widget? trailing;
  final VoidCallback? onTap;
  final TextStyle? valueStyle;
  final Color? keyColor;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 15),
          decoration: BoxDecoration(border: divider ? Border(bottom: BorderSide(color: C.border)) : null),
          child: Row(children: [
            Text(k, style: TextStyle(fontSize: 15, color: keyColor ?? C.text2)),
            const SizedBox(width: 12),
            Expanded(child: Text(v, textAlign: TextAlign.right, style: valueStyle ?? const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, fontFeatures: tabular))),
            if (trailing != null) ...[const SizedBox(width: 6), trailing!],
          ]),
        ),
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
      color: ok ? C.surface : C.coin,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: ok ? C.border : C.coin)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Icon(ok ? Icons.account_balance_rounded : Icons.account_balance_outlined, size: 24, color: ok ? C.ok : C.ink),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: ok ? C.text : C.ink)),
                const SizedBox(height: 1),
                Text(detail, style: TextStyle(fontSize: 13, color: ok ? C.text2 : C.ink)),
              ]),
            ),
            Icon(Icons.chevron_right_rounded, color: ok ? C.text2 : C.ink),
          ]),
        ),
      ),
    );
  }
}
