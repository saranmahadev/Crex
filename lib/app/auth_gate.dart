import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../account/app_lock.dart';
import '../alerts/reminders.dart';
import '../auction/data/auction_repository.dart';
import '../auth/auth_repository.dart';
import '../auth/screens/start_screen.dart';
import '../home/home_screen.dart';

/// Shows the start page or home, following the signed-in user. When that
/// changes, every screen opened on top is closed.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key, required this.auth, required this.auctions});

  final AuthRepository auth;
  final AuctionRepository auctions;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late AuthUser? _user = widget.auth.currentUser;
  late final StreamSubscription<AuthUser?> _changes;

  @override
  void initState() {
    super.initState();
    _changes = widget.auth.changes.listen((user) {
      if (!mounted) return;
      final switched = user?.id != _user?.id;
      final left = switched && _user != null;
      setState(() => _user = user);
      // Nothing of one account's carries to the next.
      if (left) {
        AppLock.instance.reset();
        Reminders.instance.clear();
      }
      if (switched) Navigator.of(context).popUntil((route) => route.isFirst);
    });
  }

  @override
  void dispose() {
    _changes.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => switch (_user) {
    null => StartScreen(auth: widget.auth),
    final user => HomeScreen(
      auth: widget.auth,
      auctions: widget.auctions,
      user: user,
    ),
  };
}
