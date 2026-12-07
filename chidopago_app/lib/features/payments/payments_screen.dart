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
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
        children: [
          const Text('Pagos', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
          const SizedBox(height: 14),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              _chip('Todos', _module == null && !_onlyPending, () => _select()),
              _chip('Por resolver · $_toResolve', _onlyPending, () => _select(pending: true)),
              for (final m in _mods) _chip(m.name, _module == m.id && !_onlyPending, () => _select(module: m.id)),
            ]),
          ),
          const SizedBox(height: 14),
          if (_items.isEmpty)
            Padding(padding: EdgeInsets.all(32), child: Center(child: Text('Sin pagos', style: TextStyle(color: C.text2))))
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
      out
        ..add(Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 8),
          child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.text2, letterSpacing: 0.5)),
        ))
        ..add(Box(
          padding: EdgeInsets.zero,
          child: Column(children: [for (var k = 0; k < group.length; k++) _PaymentRow(p: group[k], last: k == group.length - 1)]),
        ));
      i = j;
    }
    return out;
  }

  Widget _chip(String label, bool on, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: on ? C.text : C.surface, borderRadius: BorderRadius.circular(18), border: on ? null : Border.all(color: C.border2)),
            child: Text(label, style: TextStyle(fontSize: 13, fontWeight: on ? FontWeight.w700 : FontWeight.w600, color: on ? C.bg : C.text)),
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
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: C.divider))),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Folio #${p.folio}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text('${clock(p.datePaid)} · ${p.module}', style: TextStyle(fontSize: 12, color: C.text2)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(money(p.amount), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            StatusChip(p.status),
          ]),
        ]),
        ),
      );
}
