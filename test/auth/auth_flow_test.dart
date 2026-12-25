import 'dart:async';

import 'package:crex/app/app.dart';
import 'package:crex/auth/auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_auth_repository.dart';

const priya = AuthUser(id: '1', email: 'priya@example.com', name: 'Priya Nair');

void main() {
  late FakeAuthRepository auth;

  Future<void> open(WidgetTester tester, {AuthUser? user}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    auth = FakeAuthRepository(user: user);
    await tester.pumpWidget(CrexApp(auth: auth));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    final finder = find.text(text).last;
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String key, String text) async {
    await tester.enterText(find.byKey(Key(key)), text);
  }

  Future<void> signUp(
    WidgetTester tester, {
    String name = 'Priya Nair',
    String email = 'priya@example.com',
    String password = 'cricket2027',
  }) async {
    await tap(tester, 'Get started');
    await type(tester, 'name', name);
    await type(tester, 'email', email);
    await type(tester, 'password', password);
    await tap(tester, 'Create account');
  }

  Future<void> logIn(WidgetTester tester) async {
    await tap(tester, 'I already have an account');
    await type(tester, 'email', 'priya@example.com');
    await type(tester, 'password', 'cricket2027');
    await tap(tester, 'Log in');
  }

  testWidgets('AUTH-1 start page leads to sign up and log in', (tester) async {
    await open(tester);
    await tap(tester, 'Get started');
    expect(find.text('Full name'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tap(tester, 'I already have an account');
    expect(find.text('Welcome back'), findsOneWidget);
  });

  testWidgets('AUTH-2 bad input never reaches the server', (tester) async {
    await open(tester);
    await signUp(tester, name: ' ', email: 'priya@', password: 'abcdefgh');
    expect(find.text('Enter your name.'), findsOneWidget);
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(find.text('This password is too weak.'), findsOneWidget);
    expect(auth.calls, isEmpty);
  });

  testWidgets('AUTH-3 valid sign up opens home', (tester) async {
    await open(tester);
    await signUp(tester, email: ' priya@example.com ');
    expect(auth.calls, ['signUp Priya Nair priya@example.com']);
    expect(find.text('Priya Nair'), findsOneWidget);
    expect(find.text('priya@example.com'), findsOneWidget);
    expect(find.text('Log out'), findsOneWidget);
  });

  testWidgets('AUTH-4 confirmation shows check your email', (tester) async {
    await open(tester);
    auth.signUpResult = SignUpResult.confirmEmail;
    await signUp(tester);
    expect(find.text('Check your email'), findsOneWidget);
    await tap(tester, 'Back to log in');
    expect(find.text('Welcome back'), findsOneWidget);
  });

  testWidgets('AUTH-5 taken email and weak password are explained', (
    tester,
  ) async {
    await open(tester);
    auth.failWith = AuthFailure.emailTaken;
    await signUp(tester);
    expect(
      find.text('That email already has an account. Log in instead.'),
      findsOneWidget,
    );
    auth.failWith = AuthFailure.weakPassword;
    await tap(tester, 'Create account');
    expect(find.text('Choose a stronger password.'), findsOneWidget);
  });

  testWidgets('AUTH-6 correct details open home', (tester) async {
    await open(tester);
    await logIn(tester);
    expect(find.text('Log out'), findsOneWidget);
  });

  testWidgets('AUTH-7 wrong details show one message', (tester) async {
    await open(tester);
    auth.failWith = AuthFailure.invalidCredentials;
    await logIn(tester);
    expect(find.text('Email or password is incorrect.'), findsOneWidget);
  });

  testWidgets('AUTH-8 offline is explained and requests are not doubled', (
    tester,
  ) async {
    await open(tester);
    auth.failWith = AuthFailure.offline;
    await logIn(tester);
    expect(
      find.text('No connection. Check your network and try again.'),
      findsOneWidget,
    );
    auth
      ..failWith = null
      ..calls.clear()
      ..hold = Completer<void>();
    final button = find.byKey(const Key('submit'));
    await tester.tap(button);
    await tester.pump();
    await tester.tap(button);
    await tester.pump();
    expect(auth.calls, hasLength(1));
    auth.hold!.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('AUTH-9 too many attempts', (tester) async {
    await open(tester);
    auth.failWith = AuthFailure.rateLimited;
    await logIn(tester);
    expect(
      find.text('Too many attempts. Wait a minute and try again.'),
      findsOneWidget,
    );
  });

  testWidgets('AUTH-10 signed-in user starts on home', (tester) async {
    await open(tester, user: priya);
    expect(find.text('Log out'), findsOneWidget);
    expect(find.text('Get started'), findsNothing);
  });

  testWidgets('AUTH-12 log out returns to the start page', (tester) async {
    await open(tester, user: priya);
    await tap(tester, 'Log out');
    expect(find.text('Get started'), findsOneWidget);
  });

  testWidgets('AUTH-13 losing the session closes open screens', (tester) async {
    await open(tester, user: priya);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const Text('protected')),
      ),
    );
    await tester.pumpAndSettle();
    auth.emit(null);
    await tester.pumpAndSettle();
    expect(find.text('protected'), findsNothing);
    expect(find.text('Get started'), findsOneWidget);
  });

  testWidgets('AUTH-14 reset code screen is the same for any email', (
    tester,
  ) async {
    await open(tester);
    await tap(tester, 'I already have an account');
    await tap(tester, 'Forgot password?');
    await type(tester, 'email', 'nobody@example.com');
    await tap(tester, 'Send code');
    expect(auth.calls, ['sendResetCode nobody@example.com']);
    expect(
      find.text('If the email has an account, a code is on its way.'),
      findsOneWidget,
    );
  });

  testWidgets('AUTH-15 code and new password sign in', (tester) async {
    await open(tester);
    await tap(tester, 'I already have an account');
    await tap(tester, 'Forgot password?');
    await type(tester, 'email', 'priya@example.com');
    await tap(tester, 'Send code');
    await type(tester, 'code', '123456');
    await type(tester, 'password', 'newcricket1');
    auth.failWith = AuthFailure.invalidCode;
    await tap(tester, 'Save and log in');
    expect(find.text('That code is wrong or has expired.'), findsOneWidget);
    auth.failWith = null;
    await tap(tester, 'Save and log in');
    expect(find.text('Log out'), findsOneWidget);
  });

  testWidgets('AUTH-16 leaving the reset screen cancels it', (tester) async {
    await open(tester);
    await tap(tester, 'I already have an account');
    await tap(tester, 'Forgot password?');
    await type(tester, 'email', 'priya@example.com');
    await tap(tester, 'Send code');
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(auth.calls, contains('cancelReset'));
  });

  testWidgets('AUTH-16 cannot leave while the reset is being saved', (
    tester,
  ) async {
    await open(tester);
    await tap(tester, 'I already have an account');
    await tap(tester, 'Forgot password?');
    await type(tester, 'email', 'priya@example.com');
    await tap(tester, 'Send code');
    await type(tester, 'code', '123456');
    await type(tester, 'password', 'newcricket1');
    auth.hold = Completer<void>();
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pump();
    await tester.tap(find.byTooltip('Back'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('New password'), findsWidgets);
    expect(auth.calls, isNot(contains('cancelReset')));
    auth.hold!.complete();
    await tester.pumpAndSettle();
  });
}
