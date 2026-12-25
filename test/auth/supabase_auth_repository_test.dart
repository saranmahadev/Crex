import 'dart:convert';

import 'package:crex/auth/auth_repository.dart';
import 'package:crex/auth/secure_session_storage.dart';
import 'package:crex/auth/supabase_auth_repository.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;

http.Response json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

Map<String, Object> get user => {
  'id': '1',
  'aud': 'authenticated',
  'email': 'priya@example.com',
  'created_at': '2027-01-01T00:00:00Z',
  'app_metadata': <String, Object>{},
  'user_metadata': {'full_name': 'Priya Nair'},
};

String get token {
  String part(Object o) => base64Url.encode(utf8.encode(jsonEncode(o)));
  final exp = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
  return '${part({'alg': 'HS256'})}.${part({'sub': '1', 'exp': exp})}.sig';
}

Map<String, Object> get session => {
  'access_token': token,
  'token_type': 'bearer',
  'expires_in': 3600,
  'refresh_token': 'r',
  'user': user,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SecureSessionStorage storage;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    storage = SecureSessionStorage();
  });

  SupabaseAuthRepository repo(
    Future<http.Response> Function(http.Request) handler,
  ) {
    final client = GoTrueClient(
      url: 'http://localhost',
      httpClient: MockClient(handler),
      autoRefreshToken: false,
      flowType: AuthFlowType.implicit,
    );
    return SupabaseAuthRepository(client, storage);
  }

  Future<AuthFailure> failure(Future<void> Function() call) async {
    try {
      await call();
    } on AuthError catch (e) {
      return e.failure;
    }
    fail('expected a failure');
  }

  Future<AuthFailure> signInFailure(http.Response response) => failure(
    () =>
        repo((_) async => response)
            .signIn(email: 'a@b.co', password: 'cricket2027'),
  );

  test('AUTH-3 sign up sends the name and returns signed in', () async {
    late Map<String, dynamic> sent;
    final r = repo((request) async {
      sent = jsonDecode(request.body) as Map<String, dynamic>;
      return json(session);
    });
    final result = await r.signUp(
      name: 'Priya Nair',
      email: 'priya@example.com',
      password: 'cricket2027',
    );
    expect(result, SignUpResult.signedIn);
    expect((sent['data'] as Map)['full_name'], 'Priya Nair');
    expect(r.currentUser?.name, 'Priya Nair');
  });

  test('AUTH-4 no session means confirmation is needed', () async {
    final r = repo((_) async => json(user));
    final result = await r.signUp(
      name: 'P',
      email: 'priya@example.com',
      password: 'cricket2027',
    );
    expect(result, SignUpResult.confirmEmail);
  });

  test('AUTH-5 AUTH-7 AUTH-9 server errors are mapped', () async {
    http.Response error(String code, int status) =>
        json({'error_code': code, 'msg': code}, status);
    expect(
      await signInFailure(error('invalid_credentials', 400)),
      AuthFailure.invalidCredentials,
    );
    expect(
      await signInFailure(error('user_already_exists', 422)),
      AuthFailure.emailTaken,
    );
    expect(
      await signInFailure(error('weak_password', 422)),
      AuthFailure.weakPassword,
    );
    expect(
      await signInFailure(error('over_request_rate_limit', 429)),
      AuthFailure.rateLimited,
    );
  });

  test('AUTH-8 a network failure reads as offline', () async {
    final r = repo((_) async => throw http.ClientException('no network'));
    expect(
      await failure(() => r.signIn(email: 'a@b.co', password: 'cricket2027')),
      AuthFailure.offline,
    );
  });

  test('AUTH-11 the session is written to secure storage', () async {
    await storage.persistSession('saved');
    expect(await storage.accessToken(), 'saved');
    expect(await storage.hasAccessToken(), isTrue);
    await storage.removePersistedSession();
    expect(await storage.hasAccessToken(), isFalse);
  });

  test('AUTH-12 log out works without a connection', () async {
    var online = true;
    final r = repo((_) async {
      if (!online) throw http.ClientException('no network');
      return json(session);
    });
    await r.signIn(email: 'a@b.co', password: 'cricket2027');
    online = false;
    await r.signOut();
    expect(r.currentUser, isNull);
  });

  test('AUTH-16 no user or saved session until the password is set', () async {
    var rejectPassword = true;
    var verifications = 0;
    final r = repo((request) async {
      if (request.url.path.endsWith('/verify')) {
        verifications++;
        return json(session);
      }
      if (request.method == 'PUT') {
        return rejectPassword
            ? json({'error_code': 'same_password', 'msg': 'same'}, 422)
            : json(user);
      }
      return json({});
    });
    final seen = <AuthUser?>[];
    r.changes.listen(seen.add);
    Future<void> reset() => r.resetPassword(
      email: 'priya@example.com',
      code: '123456',
      newPassword: 'newcricket1',
    );

    expect(await failure(reset), AuthFailure.samePassword);
    await pumpEventQueue();
    await storage.persistSession('recovery session');
    expect(seen.whereType<AuthUser>(), isEmpty);
    expect(r.currentUser, isNull);
    expect(await storage.hasAccessToken(), isFalse);

    rejectPassword = false;
    await reset();
    await pumpEventQueue();
    expect(verifications, 1, reason: 'a code works only once');
    expect(r.currentUser?.email, 'priya@example.com');
    expect(seen.last?.email, 'priya@example.com');
    expect(await storage.hasAccessToken(), isTrue);
  });
}
