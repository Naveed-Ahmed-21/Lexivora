import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';

/// Minimal geometric Lexivora brand mark.
///
/// Represents an open dictionary leaf and a clean voice notch in flat brand
/// ink with no gradients or decorative effects.
class LexivoraMark extends StatelessWidget {
  const LexivoraMark({
    super.key,
    this.size = 48,
    this.backgroundColor = AppColors.primary,
    this.foregroundColor = AppColors.surface,
  });

  final double size;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Lexivora logo',
      image: true,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(size * 0.28),
        ),
        child: CustomPaint(
          painter: _LexivoraGlyphPainter(color: foregroundColor),
        ),
      ),
    );
  }
}

class _LexivoraGlyphPainter extends CustomPainter {
  const _LexivoraGlyphPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.095
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      // Stylized upright "L" forming the spine and baseline of an open book.
      ..moveTo(size.width * 0.34, size.height * 0.27)
      ..lineTo(size.width * 0.34, size.height * 0.72)
      ..lineTo(size.width * 0.68, size.height * 0.72);
    canvas.drawPath(path, stroke);

    // Subtle accent dot representing spoken voice / phonetic stress.
    final dotPaint = Paint()..color = AppColors.accent;
    canvas.drawCircle(
      Offset(size.width * 0.65, size.height * 0.34),
      size.width * 0.075,
      dotPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _LexivoraGlyphPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
