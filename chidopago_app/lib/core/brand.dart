import 'package:flutter/material.dart';
import 'theme.dart';

/// Logo de ChidoPago (diseno/modulo/Ícono): gota con palomita y moneda.
/// [onDark] pinta la gota en blanco para usarla sobre el azul de la marca.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 96, this.onDark = true});
  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'ChidoPago',
        image: true,
        child: CustomPaint(size: Size.square(size), painter: _MarkPainter(onDark)),
      );
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.onDark);
  final bool onDark;

  @override
  void paint(Canvas canvas, Size size) {
    // Se recorta a la gota y la moneda (zona 90×90 del dibujo original de 112×112).
    canvas.scale(size.width / 90, size.height / 90);
    canvas.translate(-22.5, -14.5);

    final drop = Path()
      ..moveTo(56, 18)
      ..cubicTo(69, 33.5, 78, 46, 78, 58.5)
      ..arcToPoint(const Offset(34, 58.5), radius: const Radius.circular(22), clockwise: true)
      ..cubicTo(34, 46, 43, 33.5, 56, 18)
      ..close();
    canvas.drawPath(drop, Paint()..color = onDark ? Colors.white : C.accent);

    final check = Path()
      ..moveTo(45.5, 60.5)
      ..relativeLineTo(7.5, 7.5)
      ..relativeLineTo(14, -15);
    canvas.drawPath(
      check,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = onDark ? C.accent : Colors.white,
    );

    canvas.drawCircle(const Offset(86, 86), 13, Paint()..color = const Color(0xFFFFC46B));
    canvas.drawCircle(
      const Offset(86, 86),
      13,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = onDark ? C.accent : C.text,
    );

    final peso = Path()
      ..moveTo(86, 79.5)
      ..relativeLineTo(0, 13)
      ..moveTo(82.5, 82.5)
      ..relativeLineTo(5, 0)
      ..arcToPoint(const Offset(87.5, 86.5), radius: const Radius.circular(2), clockwise: true)
      ..relativeLineTo(-3, 0)
      ..arcToPoint(const Offset(84.5, 90.5), radius: const Radius.circular(2), clockwise: false)
      ..relativeLineTo(5, 0);
    canvas.drawPath(
      peso,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = C.text,
    );
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.onDark != onDark;
}
