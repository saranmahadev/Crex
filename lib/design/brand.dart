import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'app_theme.dart';

/// The cricket ball mark.
class BallMark extends StatelessWidget {
  const BallMark({super.key, required this.size, this.opacity = 1});

  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Opacity(
      opacity: opacity,
      child: CustomPaint(size: Size.square(size), painter: _BallPainter()),
    ),
  );
}

class _BallPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    canvas.drawCircle(
      const Offset(50, 50),
      48,
      Paint()..color = AppColors.accent,
    );
    final seam = Paint()
      ..color = AppColors.primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawPath(
      Path()
        ..moveTo(24, 12)
        ..cubicTo(48, 28, 64, 52, 70, 86)
        ..moveTo(32, 8)
        ..cubicTo(56, 24, 72, 48, 78, 82),
      seam,
    );
    seam.strokeWidth = 2;
    for (final (x, y) in const [
      (27.0, 22.0),
      (36.0, 31.0),
      (44.0, 42.0),
      (51.0, 54.0),
      (57.0, 66.0),
      (61.0, 77.0),
    ]) {
      canvas.drawLine(Offset(x, y), Offset(x + 9, y - 4), seam);
    }
  }

  @override
  bool shouldRepaint(_BallPainter oldDelegate) => false;
}

/// Mark and wordmark for dark backgrounds.
class BrandLockup extends StatelessWidget {
  const BrandLockup({super.key});

  @override
  Widget build(BuildContext context) => const Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 10,
    children: [
      BallMark(size: 32),
      Text(
        'CREX',
        style: TextStyle(
          fontFamily: AppFonts.display,
          fontSize: 24,
          fontWeight: FontWeight.w700,
          letterSpacing: 1,
          color: AppColors.surface,
        ),
      ),
    ],
  );
}
