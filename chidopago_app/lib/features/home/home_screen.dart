import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/format.dart';
import '../../core/person.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../modules/module_tile.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) => AsyncView<(Today, List<ModuleInfo>)>(
        load: () => (context.repo.today(), context.repo.modules()).wait,
        builder: (context, data) {
          final (today, mods) = data;
          final online = mods.where((m) => m.online).length;
          final best = mods.fold<double>(0, (a, m) => m.todayTotal > a ? m.todayTotal : a);
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              if (context.app.profile != null) PersonHeader(profile: context.app.profile!, compact: true)
              else Text(today.business, style: Txt.body2),
              const SizedBox(height: 20),
              _Summary(today: today),
              if (today.bankStatus != BankStatus.active) ...[
                const SizedBox(height: 12),
                BankCard(status: today.bankStatus, onTap: () => context.push('/cuenta-banco')),
              ],
              if (today.toResolve > 0) ...[
                const SizedBox(height: 12),
                _ToResolve(count: today.toResolve),
              ],
              const SizedBox(height: 28),
              Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                Expanded(child: Text('Módulos', style: Txt.section)),
                if (mods.isNotEmpty)
                  Pill(
                    text: '$online de ${mods.length} en línea',
                    fg: online == mods.length ? C.ok : C.warn,
                    bg: online == mods.length ? C.okBg : C.warnBg,
                  ),
              ]),
              const SizedBox(height: 12),
              if (mods.isEmpty)
                const _Empty()
              else
                for (final m in mods) ModuleTile(m: m, best: best),
            ],
          );
        },
      );
}

class _Empty extends StatelessWidget {
  const _Empty();
  @override
  Widget build(BuildContext context) => Box(
        padding: const EdgeInsets.all(20),
        child: Row(children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: C.accentSoft, borderRadius: BorderRadius.circular(12)),
            child: Icon(Icons.add_link_rounded, color: C.link),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text('Aún no tienes módulos. Dale tu número de negocio al técnico que instale el primero (lo ves en Cuenta).', style: Txt.body2),
          ),
        ]),
      );
}

/// Tarjeta azul con lo cobrado hoy. El borde inferior es una ola: el nivel del agua.
class _Summary extends StatelessWidget {
  const _Summary({required this.today});
  final Today today;

  static const _soft = Color(0xFFCFE8F8);

  Widget _stat(String v, String l) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(v, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Colors.white, fontFeatures: tabular, letterSpacing: -0.3)),
          const SizedBox(height: 1),
          Text(l, style: const TextStyle(fontSize: 12, color: _soft, fontWeight: FontWeight.w500)),
        ]),
      );

  Widget get _sep => Container(width: 1, height: 30, margin: const EdgeInsets.only(right: 14), color: Colors.white.withValues(alpha: .18));

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF0A8AD4), Color(0xFF0277BD), Color(0xFF015E98)]),
          ),
          child: Stack(children: [
            Positioned.fill(child: CustomPaint(painter: _WavePainter())),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Expanded(child: Text('Cobrado con CoDi', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _soft))),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: .16), borderRadius: BorderRadius.circular(20)),
                    child: const Text('Hoy', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
                  ),
                ]),
                const SizedBox(height: 10),
                // Al llegar un pago en vivo el total sube contando; es el único movimiento de la pantalla.
                TweenAnimationBuilder<double>(
                  tween: Tween(end: today.total),
                  duration: MediaQuery.of(context).disableAnimations ? Duration.zero : const Duration(milliseconds: 700),
                  curve: Curves.easeOutCubic,
                  builder: (context, v, _) => Semantics(
                    label: 'Cobrado hoy ${money(today.total)}',
                    excludeSemantics: true,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(money(v), style: const TextStyle(fontSize: 48, fontWeight: FontWeight.w800, color: Colors.white, height: 1.05, letterSpacing: -1.5, fontFeatures: tabular)),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                Row(children: [
                  _stat('${today.count}', 'pagos'),
                  _sep,
                  _stat(money(today.average), 'promedio'),
                  _sep,
                  _stat('\$0', 'comisión'),
                ]),
              ]),
            ),
          ]),
        ),
      );
}

class _WavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final back = Path()
      ..moveTo(0, s.height * .70)
      ..cubicTo(s.width * .30, s.height * .58, s.width * .55, s.height * .86, s.width, s.height * .64)
      ..lineTo(s.width, s.height)
      ..lineTo(0, s.height)
      ..close();
    canvas.drawPath(back, Paint()..color = Colors.white.withValues(alpha: .05));
    final front = Path()
      ..moveTo(0, s.height * .84)
      ..cubicTo(s.width * .35, s.height * .96, s.width * .62, s.height * .70, s.width, s.height * .82)
      ..lineTo(s.width, s.height)
      ..lineTo(0, s.height)
      ..close();
    canvas.drawPath(front, Paint()..color = Colors.white.withValues(alpha: .06));
  }

  @override
  bool shouldRepaint(_WavePainter old) => false;
}

class _ToResolve extends StatelessWidget {
  const _ToResolve({required this.count});
  final int count;
  @override
  Widget build(BuildContext context) => Material(
        color: C.warnBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: C.warnBorder)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.go('/pagos', extra: 'por_resolver'),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: C.warn, shape: BoxShape.circle),
                child: Icon(Icons.priority_high_rounded, color: C.dark ? C.bg : Colors.white, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(count == 1 ? '1 pago por resolver' : '$count pagos por resolver', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 1),
                  Text('Entrega el agua o registra el reembolso', style: TextStyle(fontSize: 12.5, color: C.text2)),
                ]),
              ),
              Icon(Icons.chevron_right_rounded, color: C.warn),
            ]),
          ),
        ),
      );
}
