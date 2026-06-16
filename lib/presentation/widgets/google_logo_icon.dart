import 'package:flutter/material.dart';

/// Google's brand logo drawn with CustomPaint (G logo).
class GoogleLogoIcon extends StatelessWidget {
  final double size;

  const GoogleLogoIcon({super.key, this.size = 20});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _GoogleLogoPainter(),
      ),
    );
  }
}

class _GoogleLogoPainter extends CustomPainter {
  const _GoogleLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const r = 9.5;
    final c = Offset(size.width / 2, size.height / 2);

    final redPaint = Paint()..color = const Color(0xFFEA4335);
    canvas.drawCircle(c.translate(0, -r * 0.4), r, redPaint);

    final yellowPaint = Paint()..color = const Color(0xFFFBBC05);
    canvas.drawArc(
      Rect.fromCircle(center: c.translate(-r * 0.65, -r * 0.65), radius: r),
      0.5, 1.8, true, yellowPaint);

    final greenPaint = Paint()..color = const Color(0xFF34A853);
    canvas.drawArc(
      Rect.fromCircle(center: c.translate(0, r * 0.65), radius: r),
      2.5, 2.0, true, greenPaint);

    final bluePaint = Paint()..color = const Color(0xFF4285F4);
    canvas.drawCircle(c.translate(r * 0.65, -r * 0.65), r, bluePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
