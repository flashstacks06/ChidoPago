import '../../core/person.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';

class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});
  @override
  Widget build(BuildContext context) => AsyncView<Today>(
        load: context.repo.today,
        builder: (context, t) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            const PageTitle('Cuenta'),
            if (context.app.profile != null) ...[Box(child: PersonHeader(profile: context.app.profile!)), const SizedBox(height: 12)],
            _BusinessCard(today: t),
            const SizedBox(height: 12),
            BankCard(status: t.bankStatus, onTap: () => context.push('/cuenta-banco')),
            const SizedBox(height: 28),
            Material(
              color: C.surface,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: C.border)),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: context.app.logout,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  child: Row(children: [
                    Icon(Icons.logout_rounded, size: 20, color: C.warn),
                    const SizedBox(width: 12),
                    Text('Salir', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: C.warn)),
                  ]),
                ),
              ),
            ),
          ],
        ),
      );
}

/// El número de negocio como credencial: es lo que el dueño le dicta al técnico.
class _BusinessCard extends StatelessWidget {
  const _BusinessCard({required this.today});
  final Today today;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: C.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            color: C.accentSoft,
            child: Row(children: [
              Icon(Icons.storefront_rounded, size: 20, color: C.link),
              const SizedBox(width: 10),
              Expanded(child: Text(today.business, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800))),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 10, 16),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('NÚMERO DE NEGOCIO', style: Txt.eyebrow),
                  const SizedBox(height: 4),
                  SelectableText(today.businessNumber, style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: 0.5, color: C.link, fontFeatures: tabular)),
                ]),
              ),
              IconButton.filledTonal(
                tooltip: 'Copiar número de negocio',
                style: IconButton.styleFrom(backgroundColor: C.accentSoft, foregroundColor: C.link, fixedSize: const Size(48, 48)),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: today.businessNumber));
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Número de negocio copiado')));
                },
                icon: const Icon(Icons.copy_rounded, size: 20),
              ),
            ]),
          ),
          Container(height: 1, color: C.divider),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: const EdgeInsets.only(top: 1), child: Icon(Icons.info_outline_rounded, size: 16, color: C.text2)),
              const SizedBox(width: 8),
              Expanded(child: Text('Díselo al técnico al instalar: tu módulo aparecerá solo en la app.', style: Txt.body2)),
            ]),
          ),
        ]),
      );
}
