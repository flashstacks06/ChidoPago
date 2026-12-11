import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/person.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import 'auth_scaffold.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with SubmitState {
  final _email = TextEditingController();
  final _pass = TextEditingController();

  // El router redirige a /inicio cuando la sesión se abre.
  void _submit() => submit(() => context.app.login(_email.text.trim(), _pass.text));

  Future<void> _useSaved(SavedAccount a) => submit(() => context.app.loginSaved(a));

  @override
  void dispose() {
    _email.dispose();
    _pass.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AuthScaffold(title: 'Entrar', footnote: '0% de comisión. El dinero de cada pago llega directo a tu cuenta.', children: [
        if (context.app.accounts.isNotEmpty) ...[
          Text('Cuentas guardadas', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.text2)),
          const SizedBox(height: 8),
          for (final a in context.app.accounts)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(border: Border.all(color: C.border2), borderRadius: BorderRadius.circular(10)),
              child: Row(children: [
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: busy ? null : () => _useSaved(a),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      child: Row(children: [
                        Avatar(name: a.name.isEmpty ? a.businessName : a.name, isTech: a.isTech, size: 46),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(a.name.isEmpty ? a.businessName : a.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 2),
                            Text(a.name.isNotEmpty && !a.isTech ? a.businessName : a.email, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: C.text2)),
                            const SizedBox(height: 5),
                            RoleChip(isTech: a.isTech),
                          ]),
                        ),
                      ]),
                    ),
                  ),
                ),
                IconButton(tooltip: 'Quitar ${a.email}', icon: Icon(Icons.close, size: 18, color: C.text2), onPressed: busy ? null : () => context.app.forgetAccount(a.email)),
              ]),
            ),
          const SizedBox(height: 8),
          Text('O entra con otra cuenta', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.text2)),
          const SizedBox(height: 8),
        ],
        LabeledField(label: 'Correo', controller: _email, keyboard: TextInputType.emailAddress, hints: const [AutofillHints.email], action: TextInputAction.next),
        LabeledField(label: 'Contraseña', controller: _pass, obscure: true, hints: const [AutofillHints.password], onSubmit: _submit),
        errorText(),
        PrimaryButton(label: 'Entrar', busy: busy, onPressed: _submit),
        const SizedBox(height: 12),
        Center(
          child: TextButton(
            onPressed: () => context.go('/registro'),
            child: Text.rich(TextSpan(text: '¿No tienes cuenta? ', style: TextStyle(color: C.text2), children: [
              TextSpan(text: 'Regístrate', style: TextStyle(color: C.link, fontWeight: FontWeight.w600)),
            ])),
          ),
        ),
      ]);
}
