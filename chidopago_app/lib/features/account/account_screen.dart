import '../../core/person.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../home/home_screen.dart' show islandClearance;

class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});
  @override
  Widget build(BuildContext context) => SafeArea(
        bottom: false,
        child: AsyncView<Today>(
          load: context.repo.today,
          builder: (context, t) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, islandClearance),
            children: [
              const PageTitle('Cuenta'),
              if (context.app.profile != null) ...[Box(child: PersonHeader(profile: context.app.profile!)), const SizedBox(height: 12)],
              _BusinessCard(today: t),
              const SizedBox(height: 12),
              BankCard(status: t.bankStatus, onTap: () => context.push('/cuenta-banco')),
              const SizedBox(height: 28),
              OutlinedButton.icon(
                onPressed: context.app.logout,
                style: OutlinedButton.styleFrom(foregroundColor: C.warn, side: BorderSide(color: C.border2)),
                icon: const Icon(Icons.logout_rounded, size: 20),
                label: const Text('Salir'),
              ),
            ],
          ),
        ),
      );
}

/// El número de negocio como credencial: es lo que el dueño le dicta al técnico.
class _BusinessCard extends StatelessWidget {
  const _BusinessCard({required this.today});
  final Today today;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: C.ink, borderRadius: BorderRadius.circular(10)),
        padding: const EdgeInsets.fromLTRB(18, 16, 10, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(today.business, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFFB9CAD6))),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(child: SelectableText(today.businessNumber, style: Txt.money(40, color: Colors.white, ls: 1))),
            IconButton(
              tooltip: 'Copiar número de negocio',
              color: C.coin,
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: today.businessNumber));
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Número de negocio copiado')));
              },
              icon: const Icon(Icons.copy_rounded, size: 22),
            ),
          ]),
          const SizedBox(height: 4),
          const Padding(
            padding: EdgeInsets.only(right: 8),
            child: Text('Díselo al técnico al instalar: tu módulo aparecerá solo en la app.', style: TextStyle(fontSize: 13, color: Color(0xFFB9CAD6), height: 1.35)),
          ),
        ]),
      );
}
