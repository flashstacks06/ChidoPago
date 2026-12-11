import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';

class PaymentsScreen extends StatefulWidget {
  const PaymentsScreen({super.key, this.initialFilter});
  /// 'por_resolver' para abrir con ese filtro (desde Inicio).
  final String? initialFilter;
  @override
  State<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends State<PaymentsScreen> {
  String? _module; // id de módulo
  bool _onlyPending = false;
  List<ModuleInfo> _mods = [];
  int _toResolve = 0;
  List<Payment> _items = [];
  int? _next;
  bool _loading = true, _loadingMore = false;
  Object? _error;
  StreamSubscription<void>? _sub;

  @override
  void initState() {
    super.initState();
    _onlyPending = widget.initialFilter == 'por_resolver';
  }

  @override
  void didUpdateWidget(PaymentsScreen old) {
    super.didUpdateWidget(old);
    if (widget.initialFilter != old.initialFilter) {
      _onlyPending = widget.initialFilter == 'por_resolver';
      _reload(spinner: true);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_sub == null) {
      _sub = context.app.changes.listen((_) => _reload());
      _reload();
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _reload({bool spinner = false}) async {
    if (spinner) setState(() => _loading = true);
    final repo = context.repo;
    try {
      final (mods, today, page) = await (
        repo.modules(),
        repo.today(),
        repo.payments(module: _module, status: _onlyPending ? PayStatus.porResolver : null),
      ).wait;
      if (!mounted) return;
      setState(() { _mods = mods; _toResolve = today.toResolve; _items = page.items; _next = page.nextBefore; _error = null; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e; _loading = false; });
    }
  }

  Future<void> _more() async {
    if (_next == null || _loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final page = await context.repo.payments(module: _module, status: _onlyPending ? PayStatus.porResolver : null, before: _next);
      if (mounted) setState(() { _items = [..._items, ...page.items]; _next = page.nextBefore; });
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _select({String? module, bool pending = false}) {
    _module = module;
    _onlyPending = pending;
    _reload(spinner: true);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _items.isEmpty) return const Center(child: CircularProgressIndicator());
    if (_error != null && _items.isEmpty) return ErrorView(error: _error!, onRetry: () => _reload(spinner: true));
    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          const PageTitle('Pagos'),
          // Los filtros llegan hasta el borde de la pantalla al desplazarse.
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(children: [
              _chip('Todos', _module == null && !_onlyPending, () => _select()),
              _chip('Por resolver · $_toResolve', _onlyPending, () => _select(pending: true), warn: _toResolve > 0),
              for (final m in _mods) _chip(m.title, _module == m.id && !_onlyPending, () => _select(module: m.id)),
            ]),
          ),
          const SizedBox(height: 18),
          if (_items.isEmpty)
            Box(
              padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 24),
              child: Column(children: [
                Icon(_onlyPending ? Icons.task_alt_rounded : Icons.receipt_long_outlined, size: 36, color: _onlyPending ? C.ok : C.gray),
                const SizedBox(height: 10),
                Text(_onlyPending ? 'Todo resuelto' : 'Sin pagos', style: Txt.section),
                const SizedBox(height: 4),
                Text(_onlyPending ? 'No hay pagos pendientes de revisar.' : 'Aquí verás cada pago CoDi en cuanto llegue.', textAlign: TextAlign.center, style: Txt.body2),
              ]),
            )
          else
            ..._groups(),
          if (_next != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: OutlinedButton(onPressed: _loadingMore ? null : _more, child: Text(_loadingMore ? 'Cargando…' : 'Cargar más')),
            ),
        ],
      ),
    );
  }

  /// Pagos agrupados por día: encabezado + tarjeta con filas.
  List<Widget> _groups() {
    final out = <Widget>[];
    var i = 0;
    while (i < _items.length) {
      final label = dayLabel(_items[i].datePaid);
      var j = i;
      while (j < _items.length && dayLabel(_items[j].datePaid) == label) {
        j++;
      }
      final group = _items.sublist(i, j);
      final sum = group.fold<double>(0, (a, p) => a + p.amount);
      out
        ..add(Padding(
          padding: EdgeInsets.only(top: out.isEmpty ? 0 : 14, bottom: 8, left: 4, right: 4),
          child: Row(children: [
            Expanded(child: Text(label, style: Txt.eyebrow)),
            Text('${group.length} ${group.length == 1 ? 'pago' : 'pagos'} · ${money(sum)}', style: Txt.eyebrow.copyWith(letterSpacing: 0.2, fontFeatures: tabular)),
          ]),
        ))
        ..add(Box(
          padding: EdgeInsets.zero,
          child: Column(children: [for (var k = 0; k < group.length; k++) _PaymentRow(p: group[k], last: k == group.length - 1)]),
        ));
      i = j;
    }
    return out;
  }

  Widget _chip(String label, bool on, VoidCallback onTap, {bool warn = false}) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Semantics(
          button: true,
          selected: on,
          child: GestureDetector(
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 15),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on ? C.text : C.surface,
                borderRadius: BorderRadius.circular(19),
                border: Border.all(color: on ? C.text : C.border2),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (warn && !on) ...[Container(width: 7, height: 7, decoration: BoxDecoration(color: C.warn, shape: BoxShape.circle)), const SizedBox(width: 7)],
                Text(label, style: TextStyle(fontSize: 13.5, fontWeight: on ? FontWeight.w700 : FontWeight.w600, color: on ? C.bg : C.text)),
              ]),
            ),
          ),
        ),
      );
}

class _PaymentRow extends StatelessWidget {
  const _PaymentRow({required this.p, required this.last});
  final Payment p;
  final bool last;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => context.push('/pago/${p.folio}'),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
          decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: C.divider))),
          child: Row(children: [
            StatusIcon(p.status),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.module, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: -0.1)),
                const SizedBox(height: 2),
                Text.rich(
                  TextSpan(children: [
                    TextSpan(text: clock(p.datePaid)),
                    TextSpan(text: '  ·  ', style: TextStyle(color: C.gray)),
                    TextSpan(text: 'Folio #${p.folio}'),
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: C.text2, fontFeatures: tabular),
                ),
              ]),
            ),
            const SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(money(p.amount), style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
                fontFeatures: tabular,
                color: p.status == PayStatus.reembolsada ? C.text2 : C.text,
                decoration: p.status == PayStatus.reembolsada ? TextDecoration.lineThrough : null,
                decorationColor: C.text2,
              )),
              if (!p.status.isRoutine) ...[
                const SizedBox(height: 2),
                Text(p.status.label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: p.status.fg)),
              ],
            ]),
          ]),
        ),
      );
}
