import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/services.dart';
import 'app/startup.dart';
import 'auction/data/supabase_auction_repository.dart';
import 'auth/secure_session_storage.dart';
import 'auth/supabase_auth_repository.dart';
import 'call/call_repository.dart';
import 'call/media.dart';
import 'call/supabase_call_repository.dart';
import 'call/webrtc_media.dart';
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
  final auctions = SupabaseAuctionRepository(supabase.client);
  MediaEngine.instance = WebRtcEngine();
  CallRepository.instance = SupabaseCallRepository(supabase.client, auctions);
  return Services(SupabaseAuthRepository(supabase.client.auth), auctions);
}
