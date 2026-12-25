import 'dart:io';
import 'dart:typed_data';

import 'package:crex/auction/screens/common.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/room_data.dart';
import 'room_test.dart' show open, repo, settle, tap, only;

class FakeFiles extends FileAccess {
  ({String name, Uint8List bytes})? next;
  final saved = <String>[];

  @override
  Future<({String name, Uint8List bytes})?> pick(
    List<String> extensions,
  ) async => next;

  @override
  Future<bool> save(String name, Uint8List bytes) async {
    saved.add(name);
    return true;
  }
}

void main() {
  WidgetController.hitTestWarningShouldBeFatal = true;
  testWidgets('SALE-1 POOL-5 a set can be played next or merged', (
    tester,
  ) async {
    final snapshot = room(
      players: [
        player('p1', 'Arjun Verma'),
        player('p2', 'Liam Hart')..['set'] = 's2',
      ],
    );
    snapshot['sets'] = [
      {'id': 's1', 'name': 'Marquee', 'position': 1},
      {'id': 's2', 'name': 'Bowlers', 'position': 2},
    ];
    await open(tester, snapshot);
    await tap(tester, 'Players');
    await tap(tester, 'Sets and order');
    await tap(tester, 'Bowlers');
    await tap(tester, 'Play this set next');
    expect(only('order_sets')['sets'], ['s2', 's1']);
    await tap(tester, 'Bowlers');
    await tap(tester, 'Merge into another set');
    await tap(tester, 'Marquee');
    expect(only('order_players'), containsPair('set_id', 's1'));
    expect(only('order_players')['players'], ['p1', 'p2']);
    expect(only('delete_set')['set_id'], 's2');
  });

  testWidgets('IMP-1 the blank template can be saved from the app', (
    tester,
  ) async {
    final files = FakeFiles();
    FileAccess.instance = files;
    await open(tester, room());
    await tap(tester, 'Players');
    await tap(tester, 'Import sheet');
    await tester.runAsync(() => tap(tester, 'Download template'));
    await settle(tester);
    expect(files.saved, ['crex-players-template.xlsx']);
  });

  testWidgets('POOL-1 POOL-2 a player is added with flags and stats', (
    tester,
  ) async {
    await open(tester, room());
    await tap(tester, 'Players');
    await tap(tester, 'Add player');
    await tester.enterText(find.byKey(const Key('name')), 'Parth Menon');
    await tester.enterText(find.byKey(const Key('price')), '30 L');
    await tap(tester, 'Keeper');
    await tap(tester, 'Marquee');
    await tap(tester, 'Save player');
    final data = only('save_player')['data']! as Map;
    expect(data['name'], 'Parth Menon');
    expect(data['base_price'], 3000000);
    expect(data['role'], 'keeper');
    expect(data['marquee'], true);
  });

  testWidgets('POOL-12 base price cannot be changed while there are bids', (
    tester,
  ) async {
    await open(
      tester,
      room(
        status: 'live',
        openLot: lot(price: 20000000, leader: 't1'),
      ),
    );
    await tap(tester, 'Arjun Verma');
    await tap(tester, 'Edit');
    expect(find.text('Base price is locked'), findsOneWidget);
    expect(find.byKey(const Key('price')), findsNothing);
    await tap(tester, 'Save player');
    expect(only('save_player')['data'], isNot(contains('base_price')));
  });

  testWidgets('POOL-9 search and filters narrow the pool', (tester) async {
    await open(tester, room());
    await tap(tester, 'Players');
    await tester.enterText(find.byKey(const Key('search')), 'liam');
    await settle(tester);
    expect(find.text('Liam Hart'), findsOneWidget);
    expect(find.text('Arjun Verma'), findsNothing);
  });

  testWidgets('POOL-13 POOL-14 selected players are deleted after confirming', (
    tester,
  ) async {
    await open(tester, room());
    await tap(tester, 'Players');
    await tap(tester, 'Select');
    await tap(tester, 'Arjun Verma');
    await tap(tester, 'Liam Hart');
    await tap(tester, 'Delete 2');
    expect(repo.sent('delete_players'), isEmpty);
    await tap(tester, 'Delete');
    expect(only('delete_players')['players'], ['p1', 'p2']);
  });

  testWidgets('POOL-5 POOL-6 POOL-7 sets are shuffled and locked', (
    tester,
  ) async {
    await open(tester, room());
    await tap(tester, 'Players');
    await tap(tester, 'Sets and order');
    await tap(tester, 'Shuffle players');
    expect(only('shuffle'), containsPair('mode', 'within'));
    await tap(tester, 'Lock order');
    expect(only('lock_order'), containsPair('locked', true));
  });

  testWidgets('IMP-3 IMP-4 IMP-5 a file is previewed, matched and imported', (
    tester,
  ) async {
    final files = FakeFiles()
      ..next = (
        name: 'players.xlsx',
        bytes: File('test/fixtures/players.xlsx').readAsBytesSync(),
      );
    FileAccess.instance = files;
    await open(tester, room());
    await tap(tester, 'Players');
    await tap(tester, 'Import sheet');
    await tap(tester, 'Choose file');
    expect(find.text('Role "Spiner" is not a role'), findsOneWidget);
    expect(repo.sent('import_players'), isEmpty);
    await tap(tester, 'Import 2 players');
    final rows = only('import_players')['rows']! as List;
    expect((rows[0] as Map)['id'], 'p1', reason: 'matched by name, so updated');
    expect((rows[1] as Map)['id'], 'p2');
  });

  testWidgets('RULE-2 RULE-11 switches save to the server', (tester) async {
    await open(tester, room());
    await tap(tester, 'Rules');
    await tap(tester, 'Right to Match and retention');
    await tap(tester, 'Right to Match');
    expect(only('save_rules')['change'], {'rtm_on': false});
  });

  testWidgets('RULE-4 a ladder band with a falling limit is refused', (
    tester,
  ) async {
    await open(tester, room());
    await tap(tester, 'Rules');
    await tap(tester, 'Bid ladder');
    await tester.enterText(find.widgetWithText(TextField, '1 Cr'), '');
    await tap(tester, 'Save ladder');
    expect(find.textContaining('Check band 1'), findsOneWidget);
    expect(repo.sent('save_rules'), isEmpty);
  });

  testWidgets('RULE-10 a purse too small for a squad is pointed out', (
    tester,
  ) async {
    await open(
      tester,
      room(teams: [team('t1', 'Sethi Strikers', purse: 1000000)]),
    );
    expect(find.textContaining('cannot fill a squad of 18'), findsOneWidget);
  });

  testWidgets(
    'BID-13 BID-14 BID-15 a team stars a player with a target and note',
    (tester) async {
      await open(tester, room(as: 'owner'));
      await tap(tester, 'Players');
      await tap(tester, 'Arjun Verma');
      await tester.enterText(find.widgetWithText(TextField, '').first, '7 Cr');
      await tap(tester, 'Save plan');
      expect(only('set_plan'), containsPair('target', 70000000));
    },
  );

  testWidgets('BID-16 the plan adds targets against the purse', (tester) async {
    await open(
      tester,
      room(
        as: 'owner',
        plans: [
          {'player': 'p1', 'starred': true, 'target': 70000000},
          {'player': 'p2', 'starred': true, 'target': 30000000},
        ],
      ),
    );
    await tap(tester, 'My plan');
    expect(find.text('110 Cr'), findsOneWidget);
  });

  testWidgets('TEAM-5 hidden purses are not shown', (tester) async {
    await open(
      tester,
      room(
        as: 'owner',
        status: 'live',
        teams: [
          team('t1', 'Sethi Strikers'),
          team('t2', 'Rao Royals')..remove('purse'),
        ],
      ),
    );
    await tap(tester, 'Teams');
    expect(find.text('Hidden by the auctioneer'), findsOneWidget);
  });
}
