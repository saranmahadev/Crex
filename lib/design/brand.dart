import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'app_theme.dart';
import 'auction_ui.dart';

/// The Crex mark: stumps inside a C, as on the app icon.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, required this.size, this.opacity = 1});

  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Opacity(
      opacity: opacity,
      child: CpSymbol(size: size, color: AppColors.accent),
    ),
  );
}

/// Mark and wordmark for dark backgrounds.
class BrandLockup extends StatelessWidget {
  const BrandLockup({super.key});

  @override
  Widget build(BuildContext context) => const Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 10,
    children: [
      BrandMark(size: 32),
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
