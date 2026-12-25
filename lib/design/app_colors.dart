import 'package:flutter/painting.dart';

/// The Crex palette and the few shades derived from it.
abstract final class AppColors {
  static const primary = Color(0xFF0B1F17); // Deep Cricket Green
  static const secondary = Color(0xFF172B22); // Forest Green
  static const accent = Color(0xFFB7F34A); // Electric Lime
  static const surface = Color(0xFFFFFFFF);
  static const background = Color(0xFFF4F6F2);

  static const muted = Color(0xFF50625A); // secondary text on light
  static const onDarkMuted = Color(0xFFAFC3B7); // secondary text on dark
  static const outline = Color(0xFFC3CDC0);
  static const outlineOnDark = Color(0xFF4F6B5C);
  static const pitch = Color(0xFF24463A); // decorative lines
  static const error = Color(0xFFA8231B);
  static const errorContainer = Color(0xFFFDECEA);
  static const warning = Color(0xFF704800);
  static const warningContainer = Color(0xFFFFEFC4);
  static const successContainer = Color(0xFFE9F9CF);
}
