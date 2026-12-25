import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;

import 'auth_repository.dart';

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._auth) {
    _auth.onAuthStateChange.listen(
      (_) => _publish(),
      // A failed background refresh keeps the current state.
      onError: (Object _) {},
    );
  }

  final GoTrueClient _auth;
  final _changes = StreamController<AuthUser?>.broadcast();

  @override
  AuthUser? get currentUser {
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
  Future<void> signOutEverywhere() =>
      _guard(() => _auth.signOut(scope: SignOutScope.global));

  @override
  Future<void> changeName(String name) =>
      _guard(() => _auth.updateUser(UserAttributes(data: {'full_name': name})));

  @override
  Future<void> confirmPassword(String password) =>
      signIn(email: _auth.currentUser?.email ?? '', password: password);

  @override
  Future<void> changePassword({
    required String current,
    required String next,
  }) async {
    await confirmPassword(current);
    await _guard(() => _auth.updateUser(UserAttributes(password: next)));
  }

  @override
  Future<void> sendResetLink(String email) =>
      _guard(() => _auth.resetPasswordForEmail(email));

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
      _ => AuthFailure.unknown,
    };
  }
}
