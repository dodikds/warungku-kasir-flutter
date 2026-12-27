import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Gelembung obrolan berisi gagang telepon; Material Icons tidak punya ikon WhatsApp.
class WhatsAppIcon extends StatelessWidget {
  const WhatsAppIcon({super.key, this.size = 16, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size.square(size),
        painter: _Bubble(color),
        child: SizedBox.square(dimension: size, child: Icon(Icons.call, size: size * .52, color: color)),
      );
}

class _Bubble extends CustomPainter {
  const _Bubble(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final center = Offset(s * .52, s * .48);
    final r = s * .42;
    Offset at(double degrees) => center + Offset(math.cos(degrees * math.pi / 180), math.sin(degrees * math.pi / 180)) * r;
    // Lingkaran dengan celah di kiri bawah untuk ekor.
    final path = Path()
      ..arcTo(Rect.fromCircle(center: center, radius: r), 160 * math.pi / 180, 310 * math.pi / 180, true)
      ..lineTo(s * .06, s * .94)
      ..lineTo(at(160).dx, at(160).dy)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * .09
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_Bubble old) => old.color != color;
}
