import 'package:material_ui/material_ui.dart';

import '../auth/auth_repository.dart';
import '../design/app_theme.dart';
import 'auth_gate.dart';

class CrexApp extends StatelessWidget {
  const CrexApp({super.key, required this.auth});

  final AuthRepository auth;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Crex',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light,
    home: AuthGate(auth: auth),
  );
}
