import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/startup.dart';
import 'auth/auth_repository.dart';
import 'auth/secure_session_storage.dart';
import 'auth/supabase_auth_repository.dart';
import 'config/env.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const Startup(connect: _connect));
}

Future<AuthRepository> _connect() async {
  if (!Env.isComplete) {
    throw StateError('Build with --dart-define-from-file=env.json');
  }
  final storage = SecureSessionStorage();
  final supabase = await Supabase.initialize(
    url: Env.supabaseUrl,
    publishableKey: Env.publishableKey,
    authOptions: FlutterAuthClientOptions(
      localStorage: storage,
      // Password reset uses a typed code, so there are no redirect links.
      authFlowType: AuthFlowType.implicit,
      detectSessionInUri: false,
    ),
  );
  return SupabaseAuthRepository(supabase.client.auth, storage);
}
