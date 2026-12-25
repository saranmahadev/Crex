import 'package:crex/account/app_lock.dart';
import 'package:crex/account/legal.dart';
import 'package:crex/alerts/reminders.dart';
import 'package:crex/app/app.dart';
import 'package:crex/auth/auth_repository.dart';
import 'package:crex/platform/local_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'dart:io';

import '../support/fake_auction_repository.dart';
import '../support/fake_auth_repository.dart';
import '../support/fake_phone.dart';
import '../support/room_data.dart';

const priya = AuthUser(id: '1', email: 'priya@example.com', name: 'Priya Nair');

late FakeAuthRepository auth;
late FakeAuctionRepository auctions;
late FakePhone phone;

Map<String, Object?> summary(
  String id,
  String name, {
  String status = 'lobby',
  bool host = true,
  String? member,
  DateTime? at,
}) => {
  'id': id,
  'name': name,
  'status': status,
  'auctioneer': host,
  'member_status': member,
  'role': host ? null : 'owner',
  'teams': 2,
  'scheduled_at': at?.toUtc().toIso8601String(),
};

Map<String, Object?> alert(int id, String kind, String title) => {
  'id': id,
  'room': 'r1',
  'kind': kind,
  'title': title,
  'body': 'Friday Night League',
  'at': DateTime.now().toUtc().toIso8601String(),
  'read': false,
};

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> open(
  WidgetTester tester, {
  List<Map<String, Object?>> rooms = const [],
  List<Map<String, Object?>> alerts = const [],
  void Function()? before,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  phone = FakePhone()..install();
  before?.call();
  auth = FakeAuthRepository(user: priya);
  auctions = FakeAuctionRepository(
    answers: {'my_rooms': rooms, 'my_alerts': alerts},
  );
  await tester.pumpWidget(CrexApp(auth: auth, auctions: auctions));
  await settle(tester);
}

Future<void> tap(WidgetTester tester, String text) async {
  if (find.text(text).evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      find.text(text),
      200,
      scrollable: find.byType(Scrollable).last,
    );
  }
  final finder = find.text(text).last;
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await settle(tester);
}

Future<void> profile(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Profile and settings'));
  await settle(tester);
}

Future<void> type(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.enterText(
    find.descendant(of: find.byKey(Key(key)), matching: find.byType(TextField)),
    text,
  );
}

Future<void> leaveAndReturn(WidgetTester tester, Duration away) async {
  for (final state in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
  phone.now = phone.now.add(away);
  for (final state in [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
  await settle(tester);
}

void main() {
  WidgetController.hitTestWarningShouldBeFatal = true;

  testWidgets('PROF-1 a new name is saved and shown', (tester) async {
    await open(tester);
    await profile(tester);
    await tap(tester, 'Your name');
    await type(tester, 'new_name', '  ');
    await tap(tester, 'Save name');
    expect(find.text('Enter your name.'), findsOneWidget);
    await type(tester, 'new_name', 'Priya N');
    await tap(tester, 'Save name');
    expect(auth.calls, ['changeName Priya N']);
    expect(find.text('Priya N'), findsWidgets);
  });

  testWidgets('PROF-2 changing a password needs the current one', (
    tester,
  ) async {
    await open(tester);
    await profile(tester);
    await tap(tester, 'Password');
    await type(tester, 'current_password', 'old');
    await type(tester, 'new_password', 'cricket2028');
    await type(tester, 'again_password', 'cricket2029');
    await tap(tester, 'Change password');
    expect(find.text('The passwords do not match.'), findsOneWidget);
    expect(auth.calls, isEmpty);
    await type(tester, 'again_password', 'cricket2028');
    auth.failWith = AuthFailure.invalidCredentials;
    await tap(tester, 'Change password');
    expect(find.text('That is not your current password.'), findsOneWidget);
    auth.failWith = null;
    await tap(tester, 'Change password');
    expect(auth.calls.last, 'changePassword old cricket2028');
  });

  testWidgets('PROF-3 log out here, or everywhere after asking', (
    tester,
  ) async {
    await open(tester);
    await profile(tester);
    await tap(tester, 'Log out all');
    expect(auth.calls, isEmpty);
    await tap(tester, 'Log out everywhere');
    expect(auth.calls, ['signOutEverywhere']);
    expect(find.text('Get started'), findsOneWidget);
  });

  testWidgets('PROF-4 PROF-5 sound, alert and reminder switches stick', (
    tester,
  ) async {
    await open(tester);
    await profile(tester);
    await tap(tester, 'Sound and alerts');
    await tap(tester, 'Start reminders');
    await tap(tester, 'Alerts while Crex is open');
    expect(phone.stored['reminders_on'], '0');
    expect(phone.stored['alert_banner'], '0');
  });

  testWidgets('PROF-6 privacy, terms and the version', (tester) async {
    await open(tester);
    await profile(tester);
    await tap(tester, 'Privacy policy');
    expect(find.text('What Crex keeps'), findsOneWidget);
    expect(
      File('pubspec.yaml').readAsStringSync(),
      contains('version: $appVersion+'),
    );
  });

  testWidgets('PROF-7 PROF-8 deleting asks for the password, then signs out', (
    tester,
  ) async {
    await open(
      tester,
      rooms: [
        summary('r1', 'Unstarted'),
        summary('r2', 'Done', status: 'finished'),
      ],
    );
    await profile(tester);
    await tap(tester, 'Delete account');
    expect(find.text('1 auction you have not finished'), findsOneWidget);
    await type(tester, 'delete_password', 'wrong');
    auth.failWith = AuthFailure.invalidCredentials;
    await tap(tester, 'Delete my account');
    expect(find.text('That is not your password.'), findsOneWidget);
    expect(auctions.sent('delete_account'), isEmpty);
    auth.failWith = null;
    await type(tester, 'delete_password', 'cricket2027');
    await tap(tester, 'Delete my account');
    expect(auth.calls, contains('confirmPassword cricket2027'));
    expect(auctions.deletedPhotos, ['r1']);
    expect(auctions.sent('delete_account'), hasLength(1));
    expect(find.text('Get started'), findsOneWidget);
  });

  testWidgets('PROF-8 a live auction blocks deletion', (tester) async {
    await open(tester, rooms: [summary('r1', 'Running', status: 'live')]);
    await profile(tester);
    await tap(tester, 'Delete account');
    expect(find.text('Finish your live auction first'), findsOneWidget);
    expect(find.text('Delete my account'), findsNothing);
  });

  testWidgets('LOCK-1 LOCK-2 LOCK-3 switching on, then locking by delay', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Crex is locked'), findsNothing);
    await profile(tester);
    await tap(tester, 'App lock');
    await tap(tester, 'Lock Crex');
    expect(phone.prompts, 1);
    expect(AppLock.instance.prefs.on, isTrue);
    await leaveAndReturn(tester, const Duration(seconds: 30));
    expect(find.text('Crex is locked'), findsNothing);
    phone.unlocks = false;
    await leaveAndReturn(tester, const Duration(minutes: 2));
    expect(find.text('Crex is locked'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    phone.unlocks = true;
    await tap(tester, 'Try again');
    expect(find.text('Crex is locked'), findsNothing);
  });

  testWidgets('LOCK-3 LOCK-8 a fresh start is locked; logging out frees it', (
    tester,
  ) async {
    await open(
      tester,
      before: () {
        phone.stored['lock_prefs'] = '1,1,1,0';
        phone.unlocks = false;
      },
    );
    expect(find.text('Crex is locked'), findsOneWidget);
    await tap(tester, 'Log out and use password');
    expect(find.text('Get started'), findsOneWidget);
    expect(find.text('Crex is locked'), findsNothing);
    expect(AppLock.instance.prefs.on, isFalse);
  });

  testWidgets('LOCK-4 LOCK-5 a live auction stays open; previews can hide', (
    tester,
  ) async {
    await open(tester);
    phone.unlocks = false;
    final lock = AppLock.instance;
    await lock.update(const LockPrefs(on: true, afterMinutes: 0));
    lock.inLiveAuction = true;
    await leaveAndReturn(tester, const Duration(minutes: 3));
    expect(lock.locked, isFalse);
    await lock.update(lock.prefs.copyWith(stayOpenLive: false));
    await leaveAndReturn(tester, const Duration(seconds: 1));
    expect(lock.locked, isTrue);
    await lock.update(lock.prefs.copyWith(hidePreview: true));
    expect(phone.previewHidden, isTrue);
  });

  testWidgets('LOCK-6 without a screen lock it cannot be switched on', (
    tester,
  ) async {
    await open(tester, before: () => phone.hasScreenLock = false);
    await profile(tester);
    await tap(tester, 'App lock');
    expect(find.text('No screen lock'), findsOneWidget);
    await tap(tester, 'Lock Crex');
    expect(AppLock.instance.prefs.on, isFalse);
    await tap(tester, 'Open phone settings');
    expect(phone.settingsOpened, isTrue);
  });

  testWidgets('NOTE-1 NOTE-3 the bell counts, lists and marks as read', (
    tester,
  ) async {
    await open(tester, alerts: [alert(2, 'enabled', 'You have been enabled')]);
    expect(find.text('1'), findsOneWidget);
    await tester.tap(find.byTooltip('Alerts'));
    await settle(tester);
    expect(find.text('You have been enabled'), findsOneWidget);
    await tap(tester, 'Mark all as read');
    expect(auctions.sent('mark_alerts_read').single, {'upto': 2});
  });

  testWidgets('NOTE-4 a new alert drops in while the app is open', (
    tester,
  ) async {
    await open(tester);
    await profile(tester);
    auctions.answers = {
      'my_rooms': <Object>[],
      'my_alerts': [alert(1, 'request', 'Nair Knights asks to join')],
    };
    auctions.alerts.add(null);
    await settle(tester);
    expect(find.text('Nair Knights asks to join'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    expect(find.text('Nair Knights asks to join'), findsNothing);
  });

  testWidgets('NOTE-5 reminders follow the auctions you are in', (
    tester,
  ) async {
    final soon = DateTime.now().add(const Duration(days: 1));
    await open(
      tester,
      rooms: [
        summary('r1', 'Mine', at: soon),
        summary('r2', 'Waiting', host: false, member: 'waiting', at: soon),
        summary('r3', 'Done', status: 'finished', at: soon),
      ],
    );
    expect(phone.scheduled.map((r) => r.body).toSet(), {'Mine'});
    expect(phone.scheduled, hasLength(2));
    await profile(tester);
    await tap(tester, 'Log out');
    expect(phone.scheduled, isEmpty);
  });

  test('NOTE-5 NOTE-8 only future times, and no money in them', () {
    final now = DateTime(2026, 12, 25, 10);
    final made = remindersFor([
      (room: 'r1', name: 'Cup', at: now.add(const Duration(minutes: 30))),
    ], now);
    expect(made.single.title, 'Auction starts in 10 minutes');
    expect(made.single.body, 'Cup');
  });

  testWidgets('NOTE-6 permission is asked once, after creating or joining', (
    tester,
  ) async {
    await open(tester, before: () => phone.stored.remove('reminders_asked'));
    expect(phone.permissionAsks, 0);
    expect(await LocalStore.instance.read('reminders_asked'), isNull);
    await tap(tester, 'Create an auction');
    await type(tester, 'room-name', 'Cup');
    auctions
      ..answers = {'create_room': 'r9', 'my_rooms': <Object>[]}
      ..snapshot = room(as: 'host');
    await tap(tester, 'Create auction');
    expect(find.text('Remind you before it starts?'), findsOneWidget);
    await tap(tester, 'Allow reminders');
    expect(phone.permissionAsks, 1);
    expect(phone.stored['reminders_asked'], '1');
  });
}
