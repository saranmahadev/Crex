import 'dart:async';

import 'package:crex/auth/auth_repository.dart';

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this._user});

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
  Future<void> signOutEverywhere() async {
    await _run('signOutEverywhere');
    emit(null);
  }

  @override
  Future<void> changeName(String name) async {
    await _run('changeName $name');
    emit(AuthUser(id: _user!.id, email: _user!.email, name: name));
  }

  @override
  Future<void> confirmPassword(String password) =>
      _run('confirmPassword $password');

  @override
  Future<void> changePassword({
    required String current,
    required String next,
  }) => _run('changePassword $current $next');

  @override
  Future<void> sendResetLink(String email) => _run('sendResetLink $email');
}
