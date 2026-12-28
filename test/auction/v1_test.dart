import 'package:crex/auction/data/auction_repository.dart';
import 'package:crex/auction/reaction_list.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/room_data.dart';
import 'room_test.dart' show open, repo, settle, tap, only;

Map<String, dynamic> live({
  Map<String, dynamic>? up,
  List<Map<String, dynamic>> plans = const [],
  String as = 'owner',
}) => room(
  as: as,
  status: 'live',
  openLot:
      up ??
      (lot(price: 20000000, leader: 't2', next: 22500000)..['step'] = 2500000),
  plans: plans,
);

Future<void> press(WidgetTester tester, String tooltip) async {
  await tester.tap(find.byTooltip(tooltip));
  await settle(tester);
}

void main() {
  WidgetController.hitTestWarningShouldBeFatal = true;

  testWidgets('BOOST-1 BOOST-6 a boost is bid only after a second tap', (
    tester,
  ) async {
    await open(tester, live());
    await press(tester, 'Boost your bid');
    await tester.enterText(find.byKey(const Key('boost')), '8.1 Cr');
    await settle(tester);
    // 8.1 Cr is not a whole number of 25 L steps above 2.25 Cr.
    expect(find.textContaining('Go up in steps of 25 L'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('boost')), '7.25 Cr');
    await settle(tester);
    await tap(tester, 'Boost to 7.25 Cr');
    expect(repo.sent('place_bid'), isEmpty);
    await tap(tester, 'Yes, bid 7.25 Cr');
    expect(only('place_bid'), containsPair('amount', 72500000));
  });

  testWidgets('BOOST-5 everyone sees a boost', (tester) async {
    await open(
      tester,
      live(up: lot(price: 80000000, leader: 't2')..['boosted'] = true),
    );
    expect(find.text('BOOST'), findsOneWidget);
    expect(find.text('Rao Royals jumped to 8 Cr'), findsOneWidget);
  });

  testWidgets('ORDER-3 a bidder is shown no coming players', (tester) async {
    await open(tester, live());
    expect(find.text('Coming up'), findsNothing);
    expect(find.textContaining('Next:'), findsNothing);
    await tap(tester, 'Players');
    expect(find.text('Coming up'), findsNothing);
    expect(find.textContaining('surprise'), findsNothing);
  });

  testWidgets('PLAN-5 filters sit behind one icon and narrow the list', (
    tester,
  ) async {
    await open(tester, live());
    await tap(tester, 'Players');
    await press(tester, 'Filters');
    await tap(tester, 'Bowler');
    await tap(tester, 'Show 1 player');
    expect(find.text('Liam Hart'), findsWidgets);
    expect(find.text('Base price'), findsNothing);
    expect(find.text('Arjun Verma · 2 Cr'), findsOneWidget);
  });

  testWidgets('PLAN-1 PLAN-2 a player is planned with priority and max', (
    tester,
  ) async {
    await open(tester, live());
    await tap(tester, 'Players');
    await tap(tester, 'Liam Hart');
    await tap(tester, 'Add to my plan');
    await tap(tester, 'Must have');
    await tester.enterText(find.widgetWithText(TextField, '').first, '7 Cr');
    await tap(tester, 'Backup if I miss out');
    await tap(tester, 'Arjun Verma');
    await tap(tester, 'Save');
    expect(only('set_plan'), {
      'room': 'r1',
      'player': 'p2',
      'starred': true,
      'target': 70000000,
      'note': '',
      'priority': 'must',
      'backup': 'p1',
    });
  });

  testWidgets('PLAN-3 role numbers are saved', (tester) async {
    await open(tester, live());
    await tap(tester, 'Players');
    await press(tester, 'My plan');
    await tap(tester, 'Squad');
    await tap(tester, 'Edit my numbers');
    await tester.enterText(find.widgetWithText(TextField, '0').first, '6');
    await tap(tester, 'Save');
    expect(only('set_role_targets'), containsPair('batter', 6));
  });

  testWidgets('PLAN-6 the plan guides bidding and offers the backup', (
    tester,
  ) async {
    Map<String, dynamic> plan(int target) => {
      'player': 'p1',
      'starred': true,
      'priority': 'must',
      'target': target,
      'backup': 'p2',
    };
    await open(tester, live(plans: [plan(80000000)]));
    expect(find.text('Must have'), findsOneWidget);
    expect(find.textContaining('6 Cr of room left'), findsOneWidget);
    await open(tester, live(plans: [plan(21000000)]));
    expect(find.text('Backup: Liam Hart'), findsOneWidget);
  });

  testWidgets('EMOJI-1 a reaction is sent from the tray and others float up', (
    tester,
  ) async {
    await open(tester, live());
    await press(tester, 'Send a reaction');
    await tap(tester, 'Banter');
    await tap(tester, 'Quack');
    expect(only('react'), {'room': 'r1', 'emoji': 'duck'});
    repo.reacting.add(const Reaction('fire', 'Rao Royals'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.bySemanticsLabel('Bidding war'), findsOneWidget);
    final label = find.descendant(
      of: find.byType(IgnorePointer),
      matching: find.text('Rao Royals'),
    );
    expect(
      DefaultTextStyle.of(tester.element(label.last)).style.fontFamily,
      'Inter',
    );
    await tester.pump(const Duration(seconds: 4));
    expect(find.bySemanticsLabel('Bidding war'), findsNothing);
  });

  testWidgets('EMOJI-6 there are 40 reactions, each with its picture', (
    tester,
  ) async {
    expect(reactionList, hasLength(40));
    expect({for (final r in reactionList) r.$1}, hasLength(40));
    for (final (id, _, _) in reactionList) {
      final bytes = await tester.runAsync(
        () =>
            DefaultAssetBundle.of(tester.element(find.byType(View)))
                .load(reactionAsset(id)),
      );
      expect(bytes!.lengthInBytes, greaterThan(500), reason: id);
    }
  });

  testWidgets('EMOJI-5 a paused team has no reaction button', (tester) async {
    final snapshot = live();
    ((snapshot['teams'] as List).first as Map)['quiet'] = true;
    await open(tester, snapshot);
    expect(find.byTooltip('Send a reaction'), findsNothing);
  });

  testWidgets('EMOJI-5 the auctioneer switches reactions and pauses a team', (
    tester,
  ) async {
    await open(tester, live(as: 'host'));
    await tap(tester, 'More controls');
    await tap(tester, 'Reactions');
    await tap(tester, 'Watchers can react');
    expect(only('set_reactions'), containsPair('watchers', true));
    await tap(tester, 'Rao Royals');
    expect(only('quiet_team'), {'room': 'r1', 'team': 't2', 'quiet': true});
  });
}
