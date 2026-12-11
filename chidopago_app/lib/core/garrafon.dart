import 'package:flutter/material.dart';

/// Garrafón que se llena con lo cobrado hoy. [level] va de 0 (vacío) a 1 (el mejor día del mes);
/// [yesterday], si se da, marca el nivel de ayer con una línea punteada.
class Garrafon extends StatelessWidget {
  const Garrafon({super.key, required this.level, this.yesterday, this.width = 132, required this.semanticLabel});
  final double level;
  final double? yesterday;
  final double width;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) => Semantics(
        label: semanticLabel,
        image: true,
        child: CustomPaint(size: Size(width, width * 180 / 150), painter: _GarrafonPainter(level.clamp(0, 1), yesterday?.clamp(0, 1))),
      );
}

class _GarrafonPainter extends CustomPainter {
  _GarrafonPainter(this.level, this.yesterday);
  final double level;
  final double? yesterday;

  // Todo se dibuja en una caja de 150×180 y se escala.
  static Path _jug() => Path()
    ..moveTo(46, 8)
    ..lineTo(74, 8)
    ..lineTo(74, 30)
    ..cubicTo(74, 46, 108, 52, 108, 76)
    ..lineTo(108, 158)
    ..quadraticBezierTo(108, 172, 94, 172)
    ..lineTo(26, 172)
    ..quadraticBezierTo(12, 172, 12, 158)
    ..lineTo(12, 76)
    ..cubicTo(12, 52, 46, 46, 46, 30)
    ..close();

  static double _y(double l) => 172 - l * 132;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 150);
    final jug = _jug();
    canvas.drawPath(jug, Paint()..color = Colors.white.withValues(alpha: .12));

    final top = _y(level);
    canvas.save();
    canvas.clipPath(jug);
    final water = Path()..moveTo(0, top);
    // Superficie ondulada: cada tramo de 30 sube o baja alternando.
    for (var i = 0; i < 4; i++) {
      water.quadraticBezierTo(15 + i * 30, top + (i.isEven ? -7 : 7), 30 + i * 30, top);
    }
    water
      ..lineTo(150, 180)
      ..lineTo(0, 180)
      ..close();
    canvas.drawPath(water, Paint()..color = const Color(0xFF9AD6FA));
    canvas.restore();

    canvas.drawPath(jug, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.5..strokeJoin = StrokeJoin.round..color = Colors.white);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(43, 1, 34, 9), const Radius.circular(3)), Paint()..color = Colors.white);

    if (yesterday != null) {
      final y = _y(yesterday!);
      final dash = Paint()..color = Colors.white..strokeWidth = 1.5;
      for (double x = 104; x < 118; x += 5.5) {
        canvas.drawLine(Offset(x, y), Offset((x + 3).clamp(0, 118), y), dash);
      }
      final tp = TextPainter(
        text: const TextSpan(text: 'ayer', style: TextStyle(color: Colors.white, fontSize: 12, fontFamily: 'Archivo')),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(121, y - tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(_GarrafonPainter old) => old.level != level || old.yesterday != yesterday;
}
