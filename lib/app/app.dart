import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';
import '../features/home/presentation/home_screen.dart';

/// Root widget: wires the theme and the first screen.
class CrexApp extends StatelessWidget {
  const CrexApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Crex',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const HomeScreen(),
    );
  }
}
