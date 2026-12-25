import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/services.dart';
import 'app/startup.dart';
import 'auction/data/supabase_auction_repository.dart';
import 'auth/secure_session_storage.dart';
import 'auth/supabase_auth_repository.dart';
import 'config/env.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const Startup(connect: _connect));
}

Future<Services> _connect() async {
  if (!Env.isComplete) {
    throw StateError('Build with --dart-define-from-file=env.json');
  }
  final supabase = await Supabase.initialize(
    url: Env.supabaseUrl,
    publishableKey: Env.publishableKey,
    authOptions: FlutterAuthClientOptions(
      localStorage: SecureSessionStorage(),
      // Reset links open our web page, which reads the token itself.
      authFlowType: AuthFlowType.implicit,
      detectSessionInUri: false,
    ),
  );
  return Services(
    SupabaseAuthRepository(supabase.client.auth),
    SupabaseAuctionRepository(supabase.client),
  );
}
