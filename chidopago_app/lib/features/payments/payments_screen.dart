import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../home/home_screen.dart' show islandClearance;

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
    final Widget body;
    if (_loading && _items.isEmpty) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_error != null && _items.isEmpty) {
      body = ErrorView(error: _error!, onRetry: () => _reload(spinner: true));
    } else {
      body = RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: islandClearance),
          children: [
            const Padding(padding: EdgeInsets.fromLTRB(20, 16, 20, 0), child: PageTitle('Pagos')),
            _tabs(),
            if (_items.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 36, 20, 0),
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
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: OutlinedButton(onPressed: _loadingMore ? null : _more, child: Text(_loadingMore ? 'Cargando…' : 'Cargar más')),
              ),
          ],
        ),
      );
    }
    return SafeArea(bottom: false, child: body);
  }

  /// Filtros como pestañas con subrayado: el activo va en negrita y con línea azul.
  Widget _tabs() => Container(
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: C.border))),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(children: [
            _tab('Todos', _module == null && !_onlyPending, () => _select()),
            _tab('Por resolver', _onlyPending, () => _select(pending: true), badge: _toResolve),
            for (final m in _mods) _tab(m.title, _module == m.id && !_onlyPending, () => _select(module: m.id)),
          ]),
        ),
      );

  Widget _tab(String label, bool on, VoidCallback onTap, {int badge = 0}) => Padding(
        padding: const EdgeInsets.only(right: 22),
        child: Semantics(
          button: true,
          selected: on,
          child: GestureDetector(
            onTap: onTap,
            behavior: HitTestBehavior.opaque,
            child: Container(
              padding: const EdgeInsets.only(top: 10, bottom: 11),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: on ? C.link : Colors.transparent, width: 3))),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(label, style: TextStyle(fontSize: 15, fontWeight: on ? FontWeight.w700 : FontWeight.w600, color: on ? C.text : C.text2)),
                if (badge > 0) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                    decoration: BoxDecoration(color: C.coin, borderRadius: BorderRadius.circular(9)),
                    child: Text('$badge', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: C.ink)),
                  ),
                ],
              ]),
            ),
          ),
        ),
      );

  /// Pagos agrupados por día: franja con el total del día y filas con línea fina.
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
      final sum = group.fold<double>(0, (a, p) => p.status == PayStatus.reembolsada ? a : a + p.amount);
      out.add(Container(
        color: C.groupBg,
        padding: const EdgeInsets.fromLTRB(20, 9, 20, 9),
        child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Expanded(child: Text(_title(label), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
          Text(group.length == 1 ? '1 cobro' : '${group.length} cobros', style: TextStyle(fontSize: 13, color: C.text2)),
          const SizedBox(width: 8),
          Text(money(sum), style: Txt.money(20)),
        ]),
      ));
      for (final p in group) {
        out.add(_PaymentRow(p: p));
      }
      i = j;
    }
    return out;
  }

  /// "HOY" -> "Hoy", "5 DIC" -> "5 dic".
  static String _title(String label) => label.isEmpty ? label : label[0] + label.substring(1).toLowerCase();
}

class _PaymentRow extends StatelessWidget {
  const _PaymentRow({required this.p});
  final Payment p;
  @override
  Widget build(BuildContext context) {
    final pending = p.status == PayStatus.porResolver;
    final refunded = p.status == PayStatus.reembolsada;
    return InkWell(
      onTap: () => context.push('/pago/${p.folio}'),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
        decoration: BoxDecoration(color: pending ? C.warnBg : null, border: Border(bottom: BorderSide(color: C.border))),
        child: Row(children: [
          SizedBox(width: 66, child: Text(clock(p.datePaid), style: Txt.money(17, color: C.text2, ls: 0))),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.module, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              Text('Folio #${p.folio}', style: TextStyle(fontSize: 13, color: C.text2, fontFeatures: tabular)),
            ]),
          ),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(money(p.amount),
                style: Txt.money(24, color: refunded ? C.text2 : C.text).copyWith(decoration: refunded ? TextDecoration.lineThrough : null, decorationColor: C.text2)),
            if (pending)
              Padding(padding: const EdgeInsets.only(top: 3), child: Stamp(p.status.label, color: C.warn))
            else if (!p.status.isRoutine)
              Padding(padding: const EdgeInsets.only(top: 2), child: Text(p.status.label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.status.fg))),
          ]),
        ]),
      ),
    );
  }
}
