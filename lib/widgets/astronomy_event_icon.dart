import 'dart:math' as math;

import 'package:flutter/material.dart';

enum AstronomyEventType { sunrise, sunset, moonrise, moonset }

class AstronomyEventIcon extends StatelessWidget {
  const AstronomyEventIcon({super.key, required this.event, this.size = 28});

  final AstronomyEventType event;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size.square(size),
        painter: _AstronomyEventPainter(event),
      ),
    );
  }
}

class _AstronomyEventPainter extends CustomPainter {
  const _AstronomyEventPainter(this.event);

  final AstronomyEventType event;

  bool get _isSun =>
      event == AstronomyEventType.sunrise || event == AstronomyEventType.sunset;
  bool get _isRising =>
      event == AstronomyEventType.sunrise ||
      event == AstronomyEventType.moonrise;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / 32;
    canvas.save();
    canvas.scale(scale, scale);

    const horizonColor = Color(0xFF315B8E);
    final horizon = Paint()
      ..color = horizonColor
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    if (_isSun) {
      _paintSun(canvas);
    } else {
      _paintMoon(canvas);
    }
    // L'orizzonte viene dipinto dopo il corpo celeste: Sole e Luna devono
    // apparire dietro entrambe le linee, non appoggiati davanti ad esse.
    canvas.drawLine(const Offset(3.5, 23.5), const Offset(28.5, 23.5), horizon);
    canvas.drawLine(const Offset(7, 27), const Offset(25, 27), horizon);
    _paintDirection(canvas, horizonColor);
    canvas.restore();
  }

  void _paintSun(Canvas canvas) {
    final color = event == AstronomyEventType.sunrise
        ? const Color(0xFFFFC928)
        : const Color(0xFFF26922);
    final center = Offset(14.5, _isRising ? 18 : 20.5);
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final stroke = Paint()
      ..color = color
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    canvas.save();
    canvas.clipRect(const Rect.fromLTWH(0, 0, 32, 23));
    canvas.drawCircle(center, 5.5, fill);
    for (var index = 0; index < 7; index++) {
      final angle = 3.141592653589793 + index * 3.141592653589793 / 6;
      final start = Offset(
        center.dx + 7.7 * math.cos(angle),
        center.dy + 7.7 * math.sin(angle),
      );
      final end = Offset(
        center.dx + 9.7 * math.cos(angle),
        center.dy + 9.7 * math.sin(angle),
      );
      canvas.drawLine(start, end, stroke);
    }
    canvas.restore();
  }

  void _paintMoon(Canvas canvas) {
    final center = Offset(14.5, _isRising ? 17.5 : 20);
    final outer = Path()..addOval(Rect.fromCircle(center: center, radius: 6.5));
    final cutout = Path()
      ..addOval(
        Rect.fromCircle(
          center: Offset(center.dx + 3.3, center.dy - 1.7),
          radius: 5.7,
        ),
      );
    final crescent = Path.combine(PathOperation.difference, outer, cutout);
    canvas.save();
    canvas.clipRect(const Rect.fromLTWH(0, 0, 32, 23));
    canvas.drawPath(
      crescent,
      Paint()
        ..color = _isRising ? const Color(0xFFC7D2FE) : const Color(0xFF818CF8),
    );
    canvas.restore();
  }

  void _paintDirection(Canvas canvas, Color color) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final path = Path();
    if (_isRising) {
      path
        ..moveTo(26, 20)
        ..lineTo(26, 12)
        ..moveTo(22.8, 15.2)
        ..lineTo(26, 12)
        ..lineTo(29.2, 15.2);
    } else {
      path
        ..moveTo(26, 12)
        ..lineTo(26, 20)
        ..moveTo(22.8, 16.8)
        ..lineTo(26, 20)
        ..lineTo(29.2, 16.8);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _AstronomyEventPainter oldDelegate) =>
      oldDelegate.event != event;
}
