import 'package:flutter/material.dart';
import '../../core/brand.dart';
import '../../core/theme.dart';

/// Pantallas de acceso: cabecera azul de la marca con borde de ola (el nivel del
/// agua en el garrafón) y el formulario directo sobre el fondo claro.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({super.key, required this.title, required this.children, this.footnote});
  final String title;
  final List<Widget> children;

  /// Nota discreta al pie del formulario.
  final String? footnote;

  @override
  Widget build(BuildContext context) {
    // Con el teclado abierto la cabecera se compacta para que el formulario respire.
    final compact = MediaQuery.of(context).viewInsets.bottom > 0;
    return Scaffold(
      backgroundColor: C.bg,
      resizeToAvoidBottomInset: true,
      body: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _Header(compact: compact),
          Padding(
            padding: EdgeInsets.fromLTRB(24, 20, 24, 24 + MediaQuery.of(context).padding.bottom),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Semantics(header: true, child: Text(title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.3))),
              const SizedBox(height: 20),
              ...children,
              if (footnote != null) ...[
                const SizedBox(height: 20),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(padding: EdgeInsets.only(top: 1), child: Icon(Icons.verified_outlined, size: 16, color: C.ok)),
                  const SizedBox(width: 8),
                  Expanded(child: Text(footnote!, style: TextStyle(fontSize: 13, color: C.text2, height: 1.35))),
                ]),
              ],
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.compact});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return ClipPath(
      clipper: _WaveClipper(),
      child: Container(
        width: double.infinity,
        color: C.accent,
        padding: EdgeInsets.fromLTRB(24, top + (compact ? 12 : 36), 24, compact ? 44 : 64),
        child: compact
            ? Row(mainAxisSize: MainAxisSize.min, children: const [
                BrandMark(size: 44),
                SizedBox(width: 12),
                _Wordmark(size: 26),
              ])
            : Column(children: const [
                BrandMark(size: 96),
                SizedBox(height: 12),
                _Wordmark(size: 34),
                SizedBox(height: 6),
                Text('Cobra con CoDi en tu purificadora', style: TextStyle(fontSize: 14, color: Color(0xFFD6ECFA))),
              ]),
      ),
    );
  }
}

class _Wordmark extends StatelessWidget {
  const _Wordmark({required this.size});
  final double size;
  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(children: [
          const TextSpan(text: 'Chido', style: TextStyle(color: Colors.white)),
          TextSpan(text: 'Pago', style: TextStyle(color: Colors.white.withValues(alpha: .72))),
        ]),
        style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, letterSpacing: -0.5),
      );
}

class _WaveClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size s) => Path()
    ..lineTo(0, s.height - 22)
    ..quadraticBezierTo(s.width * .25, s.height + 2, s.width * .5, s.height - 16)
    ..quadraticBezierTo(s.width * .75, s.height - 34, s.width, s.height - 12)
    ..lineTo(s.width, 0)
    ..close();

  @override
  bool shouldReclip(_WaveClipper old) => false;
}

class LabeledField extends StatefulWidget {
  const LabeledField({super.key, required this.label, required this.controller, this.keyboard, this.obscure = false, this.hints, this.onSubmit, this.action});
  final String label;
  final TextEditingController controller;
  final TextInputType? keyboard;
  final bool obscure;
  final Iterable<String>? hints;
  final VoidCallback? onSubmit;
  final TextInputAction? action;

  @override
  State<LabeledField> createState() => _LabeledFieldState();
}

class _LabeledFieldState extends State<LabeledField> {
  late bool _hidden = widget.obscure;

  OutlineInputBorder _border(Color c, [double w = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c, width: w));

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.text2)),
          const SizedBox(height: 6),
          TextField(
            controller: widget.controller,
            keyboardType: widget.keyboard,
            obscureText: _hidden,
            autocorrect: false,
            enableSuggestions: !widget.obscure,
            autofillHints: widget.hints,
            textInputAction: widget.action,
            onSubmitted: widget.onSubmit == null ? null : (_) => widget.onSubmit!(),
            style: const TextStyle(fontSize: 16),
            decoration: InputDecoration(
              filled: true,
              fillColor: C.surface,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              enabledBorder: _border(C.border2),
              focusedBorder: _border(C.link, 2),
              border: _border(C.border2),
              suffixIcon: widget.obscure
                  ? IconButton(
                      tooltip: _hidden ? 'Mostrar contraseña' : 'Ocultar contraseña',
                      icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined, color: C.text2, size: 22),
                      onPressed: () => setState(() => _hidden = !_hidden),
                    )
                  : null,
            ),
          ),
        ]),
      );
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({super.key, required this.label, required this.busy, required this.onPressed});
  final String label;
  final bool busy;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        height: 54,
        child: FilledButton(
          onPressed: busy ? null : onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: C.accent,
            disabledBackgroundColor: C.accent.withValues(alpha: .6),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          child: busy
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
              : Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white)),
        ),
      );
}

/// Ejecuta [action] mostrando el error en el formulario; mantiene el estado `busy`.
mixin SubmitState<T extends StatefulWidget> on State<T> {
  bool busy = false;
  String? error;

  Future<void> submit(Future<void> Function() action) async {
    setState(() { busy = true; error = null; });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() { busy = false; error = '$e'; });
    }
  }

  Widget errorText() => error == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: C.warnBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.warnBorder)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.error_outline, size: 18, color: C.warn),
              const SizedBox(width: 8),
              Expanded(child: Text(error!, style: TextStyle(color: C.warn, fontSize: 13, fontWeight: FontWeight.w600, height: 1.3))),
            ]),
          ),
        );
}
