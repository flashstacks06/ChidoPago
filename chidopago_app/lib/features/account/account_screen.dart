import '../../core/person.dart';
import 'package:flutter/material.dart';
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
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
          children: [
            const Text('Cuenta', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            if (context.app.profile != null) ...[Box(child: PersonHeader(profile: context.app.profile!)), const SizedBox(height: 12)],
            Box(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t.business, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                const SizedBox(height: 14),
                Text('Número de negocio', style: TextStyle(fontSize: 12, color: C.text2)),
                const SizedBox(height: 2),
                SelectableText(t.businessNumber, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: C.link)),
                const SizedBox(height: 6),
                Text('Díselo al técnico al instalar: tu módulo aparecerá solo en la app.', style: TextStyle(fontSize: 12, color: C.text2)),
              ]),
            ),
            const SizedBox(height: 12),
            BankCard(status: t.bankStatus, onTap: () => context.push('/cuenta-banco')),
            const SizedBox(height: 16),
            OutlinedButton(onPressed: context.app.logout, child: const Text('Salir')),
          ],
        ),
      );
}
