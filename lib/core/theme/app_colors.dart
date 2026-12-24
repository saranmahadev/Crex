import 'package:material_ui/material_ui.dart';

/// The Crex design palette. Widgets should read colors from
/// `Theme.of(context).colorScheme`; only the theme uses these directly.
abstract final class AppColors {
  /// Deep Cricket Green.
  static const Color primary = Color(0xFF0B1F17);

  /// Forest Green.
  static const Color secondary = Color(0xFF172B22);

  /// Electric Lime. Too light for text on white; use it as a fill behind
  /// [primary], or as a highlight on the dark greens.
  static const Color accent = Color(0xFFB7F34A);

  static const Color surface = Color(0xFFFFFFFF);

  static const Color background = Color(0xFFF4F6F2);
}
