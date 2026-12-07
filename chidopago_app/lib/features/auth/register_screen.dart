import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import 'auth_scaffold.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> with SubmitState {
  final _business = TextEditingController();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _pass = TextEditingController();

  void _submit() {
    if (_pass.text.length < 8) {
      setState(() => error = 'La contraseña debe tener al menos 8 caracteres');
      return;
    }
    final app = context.app;
    final name = _name.text.trim();
    submit(() async {
      await app.register(_email.text.trim(), _pass.text, _business.text.trim());
      if (name.isNotEmpty) await app.updateName(name);
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _business.dispose();
    _email.dispose();
    _pass.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AuthScaffold(title: 'Crear cuenta', footnote: 'Con tu número de negocio, el técnico vincula el módulo y aparece aquí solo.', children: [
        LabeledField(label: 'Tu nombre', controller: _name, hints: const [AutofillHints.name], action: TextInputAction.next),
        LabeledField(label: 'Nombre de tu negocio', controller: _business, action: TextInputAction.next),
        LabeledField(label: 'Correo', controller: _email, keyboard: TextInputType.emailAddress, hints: const [AutofillHints.email], action: TextInputAction.next),
        LabeledField(label: 'Contraseña (mínimo 8 caracteres)', controller: _pass, obscure: true, hints: const [AutofillHints.newPassword], onSubmit: _submit),
        errorText(),
        PrimaryButton(label: 'Crear cuenta', busy: busy, onPressed: _submit),
        const SizedBox(height: 16),
        Center(
          child: TextButton(
            onPressed: () => context.go('/login'),
            child: Text.rich(TextSpan(text: '¿Ya tienes cuenta? ', style: TextStyle(color: C.text2), children: [
              TextSpan(text: 'Entrar', style: TextStyle(color: C.link, fontWeight: FontWeight.w600)),
            ])),
          ),
        ),
      ]);
}
