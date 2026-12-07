import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

/// El logo viaja al módulo como bitmap de 1 bit, 48x48, filas de 6 bytes (MSB primero): 288 bytes.
/// El módulo lo dibuja en el color de acento. Mismo formato que el backend y el firmware.
const logoSize = 48;
const logoBytes = logoSize * 6;

/// Convierte cualquier imagen a ese bitmap: la ajusta sin deformarla, la centra sobre fondo blanco
/// (lo transparente cuenta como blanco) y enciende los puntos oscuros. [invert] es para logos claros sobre fondo oscuro.
Uint8List logoToBits(img.Image src, {bool invert = false}) {
  final scale = logoSize / (src.width > src.height ? src.width : src.height);
  final w = (src.width * scale).round().clamp(1, logoSize);
  final h = (src.height * scale).round().clamp(1, logoSize);
  final small = img.copyResize(src, width: w, height: h, interpolation: img.Interpolation.average);
  final canvas = img.Image(width: logoSize, height: logoSize)..clear(img.ColorRgb8(255, 255, 255));
  img.compositeImage(canvas, small, dstX: (logoSize - w) ~/ 2, dstY: (logoSize - h) ~/ 2);
  final bits = Uint8List(logoBytes);
  for (var y = 0; y < logoSize; y++) {
    for (var x = 0; x < logoSize; x++) {
      final dark = img.getLuminance(canvas.getPixel(x, y)) < 128;
      if (dark != invert) bits[y * 6 + (x >> 3)] |= 0x80 >> (x & 7);
    }
  }
  return bits;
}

String logoToBase64(Uint8List bits) => base64Encode(bits);

/// Null si no hay logo o no mide lo que debe (así nunca se dibuja basura).
Uint8List? logoFromBase64(String? s) {
  if (s == null || s.isEmpty) return null;
  try {
    final b = base64Decode(s);
    return b.length == logoBytes ? Uint8List.fromList(b) : null;
  } catch (_) {
    return null;
  }
}

/// Así se verá en la pantalla del módulo: el bitmap en el color de acento, o el logo genérico si no hay.
class LogoPreview extends StatelessWidget {
  const LogoPreview({super.key, required this.bits, required this.accent, this.size = 72});
  final Uint8List? bits;
  final Color accent;
  final double size;

  @override
  Widget build(BuildContext context) {
    final b = bits;
    return Semantics(
      label: b == null ? 'Logo genérico' : 'Logo del negocio',
      image: true,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: b == null ? accent : Colors.white,
          borderRadius: BorderRadius.circular(size / 5),
          border: b == null ? null : Border.all(color: const Color(0xFFD5DEE6)),
        ),
        child: b == null
            ? Icon(Icons.water_drop_outlined, color: Colors.white, size: size * .55)
            : CustomPaint(painter: _BitsPainter(b, accent)),
      ),
    );
  }
}

class _BitsPainter extends CustomPainter {
  _BitsPainter(this.bits, this.color);
  final Uint8List bits;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    final cell = size.width / logoSize;
    for (var y = 0; y < logoSize; y++) {
      for (var x = 0; x < logoSize; x++) {
        if (bits[y * 6 + (x >> 3)] & (0x80 >> (x & 7)) != 0) {
          // +0.5 para que no queden rendijas entre celdas vecinas.
          canvas.drawRect(Rect.fromLTWH(x * cell, y * cell, cell + .5, cell + .5), p);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_BitsPainter old) => old.bits != bits || old.color != color;
}
