import 'dart:async';

import 'package:crex/auth/auth_repository.dart';

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({AuthUser? user}) : _user = user;

  AuthUser? _user;
  final _changes = StreamController<AuthUser?>.broadcast();
  final calls = <String>[];

  /// Thrown by the next request.
  AuthFailure? failWith;
  SignUpResult signUpResult = SignUpResult.signedIn;

  /// When set, requests wait for it, to hold them in progress.
  Completer<void>? hold;

  void emit(AuthUser? user) {
    _user = user;
    _changes.add(user);
  }

  Future<void> _run(String call) async {
    calls.add(call);
    await hold?.future;
    final failure = failWith;
    if (failure != null) throw AuthError(failure);
  }

  @override
  AuthUser? get currentUser => _user;

  @override
  Stream<AuthUser?> get changes => _changes.stream;

  @override
  Future<SignUpResult> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    await _run('signUp $name $email');
    if (signUpResult == SignUpResult.signedIn) {
      emit(AuthUser(id: '1', email: email, name: name));
    }
    return signUpResult;
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    await _run('signIn $email');
    emit(AuthUser(id: '1', email: email, name: 'Priya Nair'));
  }

  @override
  Future<void> signOut() async {
    calls.add('signOut');
    emit(null);
  }

  @override
  Future<void> sendResetCode(String email) => _run('sendResetCode $email');

  @override
  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    await _run('resetPassword $email $code');
    emit(AuthUser(id: '1', email: email, name: 'Priya Nair'));
  }

  @override
  Future<void> cancelReset() async => calls.add('cancelReset');
}
