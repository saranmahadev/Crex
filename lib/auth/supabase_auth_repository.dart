import 'dart:async';
import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;

import 'auth_repository.dart';
import 'secure_session_storage.dart';

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._auth, this._storage) {
    _auth.onAuthStateChange.listen(
      (_) => _publish(),
      // A failed background refresh keeps the current state.
      onError: (Object _) {},
    );
  }

  final GoTrueClient _auth;
  final SecureSessionStorage _storage;
  final _changes = StreamController<AuthUser?>.broadcast();

  @override
  AuthUser? get currentUser {
    if (_storage.paused) return null;
    final user = _auth.currentUser;
    if (user == null) return null;
    return AuthUser(
      id: user.id,
      email: user.email ?? '',
      name: user.userMetadata?['full_name'] as String? ?? 'Player',
    );
  }

  @override
  Stream<AuthUser?> get changes => _changes.stream;

  void _publish() => _changes.add(currentUser);

  @override
  Future<SignUpResult> signUp({
    required String name,
    required String email,
    required String password,
  }) => _guard(() async {
    final response = await _auth.signUp(
      email: email,
      password: password,
      data: {'full_name': name},
    );
    return response.session == null
        ? SignUpResult.confirmEmail
        : SignUpResult.signedIn;
  });

  @override
  Future<void> signIn({required String email, required String password}) =>
      _guard(() => _auth.signInWithPassword(email: email, password: password));

  @override
  Future<void> signOut() async {
    try {
      await _auth.signOut();
    } catch (_) {
      // The local session is removed before the server is told.
    }
  }

  @override
  Future<void> sendResetCode(String email) async {
    await cancelReset();
    await _guard(() => _auth.resetPasswordForEmail(email));
  }

  @override
  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) => _guard(() async {
    // A code works once, so a retry reuses the session it already opened.
    if (!(_storage.paused && _auth.currentSession != null)) {
      _storage.paused = true;
      try {
        await _auth.verifyOTP(
          email: email,
          token: code,
          type: OtpType.recovery,
        );
      } catch (_) {
        _storage.paused = false;
        rethrow;
      }
    }
    await _auth.updateUser(UserAttributes(password: newPassword));
    _storage.paused = false;
    final session = _auth.currentSession;
    if (session != null) {
      await _storage.persistSession(jsonEncode(session.toJson()));
    }
    _publish();
  });

  @override
  Future<void> cancelReset() async {
    if (!_storage.paused) return;
    await signOut();
    _storage.paused = false;
  }

  Future<T> _guard<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on AuthRetryableFetchException {
      throw const AuthError(AuthFailure.offline);
    } on AuthWeakPasswordException {
      throw const AuthError(AuthFailure.weakPassword);
    } on AuthException catch (e) {
      throw AuthError(_failureFor(e));
    } catch (_) {
      throw const AuthError(AuthFailure.unknown);
    }
  }

  AuthFailure _failureFor(AuthException e) {
    if (e.statusCode == '429') return AuthFailure.rateLimited;
    return switch (e.code) {
      'invalid_credentials' => AuthFailure.invalidCredentials,
      'user_already_exists' || 'email_exists' => AuthFailure.emailTaken,
      'email_not_confirmed' => AuthFailure.emailNotConfirmed,
      'weak_password' => AuthFailure.weakPassword,
      'same_password' => AuthFailure.samePassword,
      'otp_expired' => AuthFailure.invalidCode,
      _ => AuthFailure.unknown,
    };
  }
}
