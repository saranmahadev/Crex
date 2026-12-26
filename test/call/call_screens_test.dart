import 'package:crex/auction/screens/room_screen.dart';
import 'package:crex/call/call_repository.dart';
import 'package:crex/call/media.dart';
import 'package:crex/design/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_auction_repository.dart';
import '../support/fake_call.dart';
import '../support/fake_phone.dart';
import '../support/room_data.dart';

late FakeAuctionRepository auctions;
late FakeCallRepository calls;
late FakeEngine engine;
late FakePhone phone;

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find.byType(Scrollable).last,
    );
  }
  await tester.ensureVisible(finder.last);
  await tester.pump();
  await tester.tap(finder.last);
  await settle(tester);
}

Future<void> text(WidgetTester tester, String label) =>
    tap(tester, find.text(label));

Future<void> open(
  WidgetTester tester, {
  String as = 'owner',
  bool on = false,
  Map<String, dynamic>? snapshot,
  void Function()? before,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  phone = FakePhone()..install();
  auctions = FakeAuctionRepository(
    snapshot: snapshot ?? room(as: as, status: 'live'),
  );
  calls = FakeCallRepository(me: 'me', role: as)..on = on;
  engine = FakeEngine();
  CallRepository.instance = calls;
  MediaEngine.instance = engine;
  addTearDown(() {
    CallRepository.instance = null;
    MediaEngine.instance = null;
  });
  before?.call();
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: RoomScreen(auctions: auctions, roomId: 'r1', poll: null),
    ),
  );
  await settle(tester);
}

/// Stops the call's timers.
Future<void> close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await settle(tester);
}

void main() {
  testWidgets('CALL-1 CALL-2 the auctioneer starts it, voice first', (
    tester,
  ) async {
    await open(tester, as: 'host');
    await text(tester, 'Start');
    expect(find.text('Start the call'), findsOneWidget);
    await text(tester, 'Start call');
    final args = calls.calls.singleWhere((c) => c.$1 == 'call_start').$2;
    expect(
      (args['mode'], args['muted_on_join'], args['watchers_allowed']),
      ('voice', true, false),
    );
    expect(find.text('Join the call'), findsOneWidget);
    await close(tester);
  });

  testWidgets('CALL-1 a team sees nothing while the call is off', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Voice and video call'), findsNothing);
    expect(find.textContaining('Call is on'), findsNothing);
    await close(tester);
  });

  testWidgets('CALL-7 CALL-5 invited once, then a check before joining', (
    tester,
  ) async {
    await open(tester, on: true);
    expect(find.text('Priya started the call'), findsOneWidget);
    await text(tester, 'Not now');
    calls.changed.add(null);
    await settle(tester);
    expect(find.text('Priya started the call'), findsNothing);
    await text(tester, 'Join');
    expect(find.text('About 0.3 GB an hour'), findsOneWidget);
    await tap(tester, find.text('Join call'));
    expect(calls.names, contains('call_join'));
    expect(find.text('Auction call'), findsOneWidget);
    expect(phone.inCall, isTrue);
    await close(tester);
  });

  testWidgets('CALL-6 without a microphone, settings or listen', (
    tester,
  ) async {
    await open(tester, on: true, before: () {});
    engine.refuseMic = true;
    await text(tester, 'Join call');
    expect(find.text('Crex cannot use your microphone'), findsOneWidget);
    await text(tester, 'Open phone settings');
    expect(phone.settingsOpened, isTrue);
    await text(tester, 'Join to listen');
    expect(find.text('Listening only'), findsOneWidget);
    await close(tester);
  });

  testWidgets('CALL-8 bid from the call screen', (tester) async {
    await open(
      tester,
      on: true,
      snapshot: room(as: 'owner', status: 'live', openLot: lot()),
    );
    await text(tester, 'Join call');
    await tap(tester, find.text('Join call'));
    await tap(tester, find.textContaining('Bid '));
    expect(auctions.sent('place_bid'), hasLength(1));
    // Back on the auction, the strip and the bid button are both there.
    await tap(tester, find.byTooltip('Back'));
    expect(find.textContaining('tap to see everyone'), findsOneWidget);
    expect(find.textContaining('Bid '), findsWidgets);
    await close(tester);
  });

  testWidgets('CALL-15 CALL-17 the auctioneer manages people', (tester) async {
    await open(
      tester,
      as: 'host',
      on: true,
      before: () => calls.people.add(person('z', 'Nair Knights', mic: true)),
    );
    await text(tester, 'Join');
    await tap(tester, find.text('Join call'));
    await tap(tester, find.byTooltip('People'));
    await text(tester, 'Mute all');
    await text(tester, 'Nair Knights');
    expect(find.text('Ask to speak'), findsOneWidget);
    await text(tester, 'Remove from call');
    final actions = [
      for (final c in calls.calls)
        if (c.$1 == 'call_moderate') c.$2['action'],
    ];
    expect(actions, ['mute_all', 'remove']);
    await text(tester, 'Change mode');
    await text(tester, 'All cameras');
    expect(calls.names, contains('call_mode'));
    await text(tester, 'End call for everyone');
    expect(calls.names, contains('call_end'));
    // The call is over, so the call screens close themselves.
    expect(find.text('Auction call'), findsNothing);
    await close(tester);
  });

  testWidgets('CALL-18 CALL-13 CALL-14 settings, data and leaving', (
    tester,
  ) async {
    await open(tester, on: true);
    await text(tester, 'Join call');
    await tap(tester, find.text('Join call'));
    await tap(tester, find.byTooltip('People'));
    await text(tester, 'Raise hand');
    expect(calls.mine['hand'], isTrue);
    await text(tester, 'Back to call');
    await tap(tester, find.byTooltip('Audio'));
    await text(tester, 'Earpiece');
    expect(engine.loud, isFalse);
    await text(tester, 'Data used');
    expect(find.text('This call · measured'), findsOneWidget);
    await tap(tester, find.byTooltip('Back'));
    await tap(tester, find.byTooltip('Leave'));
    await text(tester, 'Leave call');
    expect(calls.names, contains('call_leave'));
    expect(engine.media!.disposed, isTrue);
    expect(find.textContaining('Call is on'), findsOneWidget);
    await close(tester);
  });

  testWidgets('CALL-16 CALL-17 asked to speak, then removed', (tester) async {
    await open(tester, on: true);
    await text(tester, 'Join call');
    await tap(tester, find.text('Join call'));
    calls.mine['asks'] = 1;
    calls.changed.add(null);
    await settle(tester);
    expect(find.text('Priya asks you to speak'), findsOneWidget);
    await text(tester, 'Unmute');
    expect(calls.mine['mic'], isTrue);
    calls.removed = true;
    calls.changed.add(null);
    await settle(tester);
    expect(find.text('You were removed from the call'), findsOneWidget);
    await close(tester);
  });
}
