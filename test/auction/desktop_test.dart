import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/room_data.dart';
import 'room_test.dart' show open, repo, settle, only;

/// Runs [body] as on a Windows computer with a wide window.
Future<void> onWindows(
  WidgetTester tester,
  Map<String, dynamic> snapshot,
  Future<void> Function() body,
) async {
  debugDefaultTargetPlatformOverride = TargetPlatform.windows;
  try {
    await open(tester, snapshot);
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await settle(tester);
    await body();
  } finally {
    debugDefaultTargetPlatformOverride = null;
  }
}

Future<void> key(WidgetTester tester, LogicalKeyboardKey k) async {
  await tester.sendKeyEvent(k);
  await settle(tester);
}

void main() {
  testWidgets('WIN-1 a wide window puts the buttons beside the player', (
    tester,
  ) async {
    await onWindows(
      tester,
      room(
        status: 'live',
        openLot: lot(price: 20000000, leader: 't2'),
      ),
      () async {
        expect(
          tester.getTopLeft(find.text('Close bidding')).dx,
          greaterThan(850),
        );
        expect(tester.takeException(), isNull);
      },
    );
  });

  testWidgets('WIN-2 the auctioneer pauses and sells from the keyboard', (
    tester,
  ) async {
    await onWindows(
      tester,
      room(
        status: 'live',
        openLot: lot(price: 20000000, leader: 't2'),
      ),
      () async {
        await key(tester, LogicalKeyboardKey.space);
        expect(repo.sent('pause_auction'), hasLength(1));
        await key(tester, LogicalKeyboardKey.enter);
        // Enter asks first, as the button does.
        expect(repo.sent('confirm_sold'), isEmpty);
        expect(find.text('Confirm sold'), findsOneWidget);
      },
    );
  });

  testWidgets('WIN-3 a team bids and boosts from the keyboard', (tester) async {
    await onWindows(
      tester,
      room(
        as: 'owner',
        status: 'live',
        openLot: lot(price: 20000000, leader: 't2', next: 22500000),
      ),
      () async {
        await key(tester, LogicalKeyboardKey.keyB);
        expect(find.text('Boost your bid'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await settle(tester);
        await key(tester, LogicalKeyboardKey.enter);
        expect(only('place_bid'), containsPair('amount', 22500000));
      },
    );
  });
}
