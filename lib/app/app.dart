import 'package:material_ui/material_ui.dart';

import '../account/app_lock.dart';
import '../auction/data/auction_repository.dart';
import '../auth/auth_repository.dart';
import '../design/app_theme.dart';
import 'auth_gate.dart';

class CrexApp extends StatelessWidget {
  const CrexApp({super.key, required this.auth, required this.auctions});

  final AuthRepository auth;
  final AuctionRepository auctions;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Crex',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light,
    // Above the navigator, so the lock covers every screen.
    builder: (context, child) => LockGate(auth: auth, child: child!),
    home: AuthGate(auth: auth, auctions: auctions),
  );
}
