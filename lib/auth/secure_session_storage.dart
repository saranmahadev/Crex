import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Keeps the session in the Android Keystore or iOS Keychain.
class SecureSessionStorage extends LocalStorage {
  SecureSessionStorage([this._store = const FlutterSecureStorage()]);

  static const _key = 'crex.session';
  final FlutterSecureStorage _store;

  /// While true nothing is saved, so an unfinished password reset
  /// cannot be resumed as a signed-in session.
  bool paused = false;

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() => _store.containsKey(key: _key);

  @override
  Future<String?> accessToken() => _store.read(key: _key);

  @override
  Future<void> persistSession(String persistSessionString) async {
    if (paused) return;
    await _store.write(key: _key, value: persistSessionString);
  }

  @override
  Future<void> removePersistedSession() => _store.delete(key: _key);
}
