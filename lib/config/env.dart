/// Passed in at build time: `--dart-define-from-file=env.json`.
/// Both values are public. The secret key never belongs in the app.
abstract final class Env {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );

  static bool get isComplete =>
      supabaseUrl.isNotEmpty && publishableKey.isNotEmpty;
}
