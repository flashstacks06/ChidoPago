import 'package:flutter/material.dart';
import '../../state/app_state.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import '../../core/logo.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';

/// Elige una imagen de la galería. Devuelve null si el técnico cancela; lanza si no se puede leer.
Future<img.Image?> pickLogoImage() async {
  final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 512, maxHeight: 512);
  if (f == null) return null;
  final decoded = img.decodeImage(await f.readAsBytes());
  if (decoded == null) throw 'No se pudo leer esa imagen. Prueba con un PNG o JPG.';
  return decoded;
}

/// Logo, color y subtítulo de la pantalla del módulo (diseño "Pantalla"). Se envía por internet.
class DisplayEditor extends StatefulWidget {
  const DisplayEditor({super.key, required this.initial, required this.name, required this.save, this.pick = pickLogoImage});
  final DisplaySettings initial;
  final String name;

  /// Lo manda al servidor y devuelve lo que quedó guardado.
  final Future<DisplaySettings> Function(DisplaySettings) save;

  /// De dónde sale la imagen (en las pruebas se sustituye).
  final Future<img.Image?> Function() pick;

  @override
  State<DisplayEditor> createState() => _DisplayEditorState();
}

class _DisplayEditorState extends State<DisplayEditor> {
  Color get _bg => (context.getInheritedWidgetOfExactType<AppScope>()?.notifier?.isTech ?? false) ? C.coin : C.accent;
  Color get _fg => (context.getInheritedWidgetOfExactType<AppScope>()?.notifier?.isTech ?? false) ? C.ink : Colors.white;
  late DisplaySettings _s = widget.initial, _saved = widget.initial;
  late final _tagline = TextEditingController(text: widget.initial.tagline);
  img.Image? _source; // la imagen elegida, para poder invertirla sin volver a abrir la galería
  bool _invert = false, _busy = false, _justSaved = false;
  String? _error;

  @override
  void dispose() {
    _tagline.dispose();
    super.dispose();
  }

  Future<void> _pickLogo() async {
    try {
      final src = await widget.pick();
      if (src == null || !mounted) return;
      setState(() { _source = src; _invert = false; _s = _s.copyWith(logo: logoToBits(src)); _error = null; _justSaved = false; });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  void _toggleInvert(bool v) {
    final src = _source;
    if (src == null) return;
    setState(() { _invert = v; _s = _s.copyWith(logo: logoToBits(src, invert: v)); _justSaved = false; });
  }

  Future<void> _save() async {
    setState(() { _busy = true; _error = null; _justSaved = false; });
    try {
      final saved = await widget.save(_s);
      if (mounted) setState(() { _s = saved; _saved = saved; _busy = false; _justSaved = true; });
    } catch (e) {
      if (mounted) setState(() { _busy = false; _error = '$e'; });
    }
  }

  String _fmt(int h) => '${h.toString().padLeft(2, '0')}:00';

  Widget _hour(String label, int value, void Function(int) set) => DropdownButtonFormField<int>(
        key: ValueKey('$label$value'),
        initialValue: value,
        decoration: InputDecoration(labelText: label, isDense: true),
        items: [for (var h = 0; h < 24; h++) DropdownMenuItem(value: h, child: Text(_fmt(h)))],
        onChanged: _busy ? null : (h) { if (h != null) setState(() { set(h); _justSaved = false; }); },
      );

  @override
  Widget build(BuildContext context) {
    final accent = Color(0xFF000000 | _s.accent);
    final changed = _s != _saved;
    return Box(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Pantalla del módulo', style: Txt.section),
        const SizedBox(height: 4),
        Text('Logo, color y texto del negocio. Se envía por internet.', style: TextStyle(fontSize: 12, color: C.text2, height: 1.35)),
        const SizedBox(height: 14),
        Row(children: [
          LogoPreview(bits: _s.logo, accent: accent),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(_s.tagline.trim().isEmpty ? 'Sin subtítulo' : _s.tagline.trim(), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: C.text2)),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: OutlinedButton(onPressed: _busy || _s.logo == null ? null : () => setState(() { _source = null; _invert = false; _s = _s.copyWith(clearLogo: true); _justSaved = false; }), child: const Text('Genérico'))),
          const SizedBox(width: 10),
          Expanded(child: FilledButton.tonal(onPressed: _busy ? null : _pickLogo, child: const Text('Subir mi logo'))),
        ]),
        if (_source != null)
          MergeSemantics(
            child: Row(children: [
              Expanded(child: Text('Invertir (logo claro sobre fondo oscuro)', style: TextStyle(fontSize: 13, color: C.text2))),
              Switch(value: _invert, onChanged: _busy ? null : _toggleInvert),
            ]),
          ),
        const SizedBox(height: 14),
        Text('Color', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.text2)),
        const SizedBox(height: 8),
        Wrap(spacing: 10, children: [
          for (final c in DisplaySettings.palette)
            Semantics(
              button: true,
              selected: c == _s.accent,
              label: 'Color ${DisplaySettings.hex(c)}',
              excludeSemantics: true,
              child: GestureDetector(
                onTap: _busy ? null : () => setState(() { _s = _s.copyWith(accent: c); _justSaved = false; }),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: Color(0xFF000000 | c), shape: BoxShape.circle, border: Border.all(color: c == _s.accent ? C.text : Colors.transparent, width: 3)),
                  child: c == _s.accent ? const Icon(Icons.check, color: Colors.white, size: 20) : null,
                ),
              ),
            ),
        ]),
        const SizedBox(height: 14),
        TextField(
          controller: _tagline,
          enabled: !_busy,
          maxLength: DisplaySettings.maxTagline,
          onChanged: (v) => setState(() { _s = _s.copyWith(tagline: v); _justSaved = false; }),
          decoration: const InputDecoration(labelText: 'Subtítulo', hintText: 'Agua purificada · Autoservicio'),
        ),
        const SizedBox(height: 4),
        Row(children: [
          Expanded(child: Text('Modo oscuro automático', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: C.text))),
          Switch(value: _s.darkAuto, onChanged: _busy ? null : (v) => setState(() { _s = _s.copyWith(darkAuto: v); _justSaved = false; })),
        ]),
        if (_s.darkAuto) ...[
          Text('Pantalla oscura por la noche; el QR sigue en recuadro blanco.', style: TextStyle(fontSize: 12, color: C.text2, height: 1.35)),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: _hour('Desde', _s.darkFrom, (h) => _s = _s.copyWith(darkFrom: h))),
            const SizedBox(width: 10),
            Expanded(child: _hour('Hasta', _s.darkTo, (h) => _s = _s.copyWith(darkTo: h))),
          ]),
        ],
        const SizedBox(height: 8),
        if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_error!, style: TextStyle(color: C.warn, fontSize: 13, fontWeight: FontWeight.w600))),
        if (_justSaved) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text('Enviado al módulo', style: TextStyle(color: C.ok, fontSize: 13, fontWeight: FontWeight.w700))),
        SizedBox(
          height: 54,
          child: FilledButton(
            onPressed: changed && !_busy ? _save : null,
            style: FilledButton.styleFrom(backgroundColor: _bg, foregroundColor: _fg, disabledBackgroundColor: _bg.withValues(alpha: .35), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            child: _busy
                ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: _fg))
                : Text('Enviar pantalla al módulo', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _fg)),
          ),
        ),
      ]),
    );
  }
}
