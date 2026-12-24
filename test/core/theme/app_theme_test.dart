import 'package:crex/core/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('light theme uses the Crex palette', () {
    final theme = AppTheme.light;

    expect(theme.colorScheme.primary, const Color(0xFF0B1F17));
    expect(theme.colorScheme.secondary, const Color(0xFF172B22));
    expect(theme.colorScheme.tertiary, const Color(0xFFB7F34A));
    expect(theme.colorScheme.surface, const Color(0xFFFFFFFF));
    expect(theme.scaffoldBackgroundColor, const Color(0xFFF4F6F2));
  });
}
