/// What the screens know about accounts. No server types leak through here.
library;

class AuthUser {
  const AuthUser({required this.id, required this.email, required this.name});

  final String id;
  final String email;
  final String name;
}

enum AuthFailure {
  invalidCredentials,
  emailTaken,
  emailNotConfirmed,
  weakPassword,
  samePassword,
  invalidCode,
  offline,
  rateLimited,
  unknown,
}

class AuthError implements Exception {
  const AuthError(this.failure);

  final AuthFailure failure;

  @override
  String toString() => 'AuthError(${failure.name})';
}

enum SignUpResult { signedIn, confirmEmail }

/// Requests throw [AuthError] when they fail.
abstract interface class AuthRepository {
  AuthUser? get currentUser;

  /// Emits whenever the user signs in or out.
  Stream<AuthUser?> get changes;

  Future<SignUpResult> signUp({
    required String name,
    required String email,
    required String password,
  });

  Future<void> signIn({required String email, required String password});

  /// Always signs out on this device, even without a connection.
  Future<void> signOut();

  Future<void> sendResetCode(String email);

  /// Signs in only once the new password is saved.
  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  });

  /// Abandons a half finished reset.
  Future<void> cancelReset();
}
