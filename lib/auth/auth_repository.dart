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

  /// Always signs out here; other phones only with a connection.
  Future<void> signOutEverywhere();

  Future<void> changeName(String name);

  /// Signs in again with the current account, to prove it is the owner.
  Future<void> confirmPassword(String password);

  Future<void> changePassword({required String current, required String next});

  /// Emails a link to the web page where the new password is set.
  Future<void> sendResetLink(String email);
}
