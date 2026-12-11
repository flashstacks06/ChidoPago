import 'package:flutter/material.dart';
import '../../state/app_state.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';

/// Ancho del pulso y NA/NC del monedero. No sabe cómo llegan al módulo: [load] y [save] lo deciden
/// (Bluetooth al instalar, internet después), así que sirve para los dos caminos.
class CoinEditor extends StatefulWidget {
  const CoinEditor({
    super.key,
    required this.load,
    required this.save,
    this.hint = 'Cómo le llega cada crédito a la máquina. Los cambios se guardan en el módulo.',
    this.saveLabel = 'Guardar en el módulo',
    this.savedText = 'Guardado en el módulo',
  });

  /// Los ajustes que tiene el módulo ahora.
  final Future<CoinSettings> Function() load;

  /// Los manda al módulo y devuelve lo que quedó guardado.
  final Future<CoinSettings> Function(CoinSettings) save;
  final String hint, saveLabel, savedText;

  @override
  State<CoinEditor> createState() => _CoinEditorState();
}

class _CoinEditorState extends State<CoinEditor> {
  Color get _bg => (context.getInheritedWidgetOfExactType<AppScope>()?.notifier?.isTech ?? false) ? C.coin : C.accent;
  Color get _fg => (context.getInheritedWidgetOfExactType<AppScope>()?.notifier?.isTech ?? false) ? C.ink : Colors.white;
  CoinSettings? _coin, _saved; // lo que se edita / lo que tiene el módulo
  String? _error;
  bool _busy = false, _justSaved = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final c = await widget.load();
      if (mounted) setState(() { _coin = c; _saved = c; });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _save() async {
    setState(() { _busy = true; _error = null; _justSaved = false; });
    try {
      final saved = await widget.save(_coin!);
      if (mounted) setState(() { _coin = saved; _saved = saved; _busy = false; _justSaved = true; });
    } catch (e) {
      if (mounted) setState(() { _busy = false; _error = '$e'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _coin;
    final changed = c != null && c != _saved;
    return Box(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Monedero', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(widget.hint, style: TextStyle(fontSize: 12, color: C.text2, height: 1.35)),
        const SizedBox(height: 14),
        if (c == null && _error == null)
          const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
        else if (c == null)
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_error!, style: TextStyle(color: C.warn, fontSize: 13)),
            TextButton(onPressed: _load, child: const Text('Reintentar')),
          ])
        else ...[
          Row(children: [
            Expanded(child: Text('Ancho del pulso', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.text2))),
            Text('${c.onMs} ms', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          ]),
          Slider(
            value: c.onMs.clamp(CoinSettings.minMs, CoinSettings.maxMs).toDouble(),
            min: CoinSettings.minMs.toDouble(),
            max: CoinSettings.maxMs.toDouble(),
            divisions: (CoinSettings.maxMs - CoinSettings.minMs) ~/ 10,
            label: '${c.onMs} ms',
            semanticFormatterCallback: (v) => '${v.round()} milisegundos',
            onChanged: _busy ? null : (v) => setState(() { _coin = c.copyWith(onMs: v.round()); _justSaved = false; }),
          ),
          const SizedBox(height: 8),
          Text('Contacto de la máquina', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.text2)),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: false, label: Text('NA · abierto')),
                ButtonSegment(value: true, label: Text('NC · cerrado')),
              ],
              selected: {c.nc},
              onSelectionChanged: _busy ? null : (s) => setState(() { _coin = c.copyWith(nc: s.first); _justSaved = false; }),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            c.nc
                ? 'NC: el contacto está cerrado en reposo y se abre durante cada pulso.'
                : 'NA: el contacto está abierto en reposo y se cierra durante cada pulso.',
            style: TextStyle(fontSize: 12, color: C.text2, height: 1.35),
          ),
          const SizedBox(height: 14),
          if (_error != null)
            Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_error!, style: TextStyle(color: C.warn, fontSize: 13, fontWeight: FontWeight.w600))),
          if (_justSaved)
            Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(widget.savedText, style: TextStyle(color: C.ok, fontSize: 13, fontWeight: FontWeight.w700))),
          SizedBox(
            height: 54,
            child: FilledButton(
              onPressed: changed && !_busy ? _save : null,
              style: FilledButton.styleFrom(
                backgroundColor: _bg,
                foregroundColor: _fg,
                disabledBackgroundColor: _bg.withValues(alpha: .35),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: _busy
                  ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: _fg))
                  : Text(widget.saveLabel, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _fg)),
            ),
          ),
        ],
      ]),
    );
  }
}
