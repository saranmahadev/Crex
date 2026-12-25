import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Small settings kept on this phone.
abstract interface class LocalStore {
  /// Replaced in tests.
  static LocalStore instance = SecureLocalStore();

  Future<String?> read(String key);
  Future<void> write(String key, String? value);
}

class SecureLocalStore implements LocalStore {
  static const _storage = FlutterSecureStorage();

  @override
  Future<String?> read(String key) async {
    try {
      return await _storage.read(key: key);
    } catch (_) {
      return null; // The default applies.
    }
  }

  @override
  Future<void> write(String key, String? value) async {
    try {
      await _storage.write(key: key, value: value);
    } catch (_) {
      // Kept for this run only.
    }
  }
}
