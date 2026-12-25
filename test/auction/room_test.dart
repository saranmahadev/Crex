import 'package:crex/auction/screens/common.dart';
import 'package:crex/auction/screens/entry_screens.dart';
import 'package:crex/auction/screens/room_screen.dart';
import 'package:crex/design/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_auction_repository.dart';
import '../support/room_data.dart';

late FakeAuctionRepository repo;

class FakeChime extends Chime {
  int played = 0;

  @override
  Future<void> play() async => played++;
}

Future<void> show(WidgetTester tester, Widget screen) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: screen));
  await settle(tester);
}

/// Countdowns never settle, so pump a fixed while instead.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> open(WidgetTester tester, Map<String, dynamic> snapshot) async {
  repo = FakeAuctionRepository(snapshot: snapshot);
  await show(tester, RoomScreen(auctions: repo, roomId: 'r1', poll: null));
}

Future<void> tap(WidgetTester tester, String text) async {
  // Long lists build rows only as they scroll into view.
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

Map<String, Object?> only(String function) => repo.sent(function).single;

void main() {
  WidgetController.hitTestWarningShouldBeFatal = true;
  testWidgets(
    'BID-3 BID-13 SALE-9 a team is told when it is outbid or a star is up',
    (tester) async {
      final chime = FakeChime();
      Chime.instance = chime;
      Map<String, dynamic> at(Map<String, dynamic> up) => room(
        as: 'owner',
        status: 'live',
        openLot: up,
        change: {'alert': true},
        plans: [
          {'player': 'p2', 'starred': true},
        ],
      );
      await open(tester, at(lot(price: 20000000, leader: 't1')));
      repo.change(at(lot(price: 25000000, leader: 't2', next: 27500000)));
      await settle(tester);
      expect(find.text('You were outbid'), findsOneWidget);
      repo.change(at(lot()..addAll({'id': 'lot2', 'player': 'p2'})));
      await tester.pump(const Duration(seconds: 5));
      await settle(tester);
      expect(find.text('A player you starred is up'), findsOneWidget);
      expect(chime.played, 2);
    },
  );

  testWidgets('BID-12 a rule that differs from the template is marked', (
    tester,
  ) async {
    await open(tester, room(as: 'owner', change: {'squad_max': 20}));
    repo.answers = {'default_rules': rules};
    await tap(tester, 'Rules');
    expect(find.text('Changed'), findsOneWidget);
  });

  testWidgets('ROOM-1 creating a room sends the name and purse', (
    tester,
  ) async {
    repo = FakeAuctionRepository(
      answers: {'create_room': 'r9', 'my_templates': <Object>[]},
    );
    await show(tester, CreateRoomScreen(auctions: repo));
    await tester.enterText(find.byKey(const Key('room-name')), 'Friday');
    await tap(tester, 'Create auction');
    expect(only('create_room')['name'], 'Friday');
    expect((only('create_room')['rules']! as Map)['purse'], 1200000000);
  });

  testWidgets('BID-17 a team asks to join with its name, code and colour', (
    tester,
  ) async {
    repo = FakeAuctionRepository(
      answers: {
        'join_room': {'room': 'r1'},
      },
    );
    await show(tester, JoinScreen(auctions: repo));
    await tester.enterText(find.byKey(const Key('code')), 'crx7k4qm');
    await tester.enterText(
      find.byKey(const Key('team-name')),
      'Sethi Strikers',
    );
    await tester.enterText(find.byKey(const Key('short-code')), 'SST');
    await tester.pump();
    await tap(tester, 'Ask to join');
    expect(only('join_room'), containsPair('team_name', 'Sethi Strikers'));
    expect(only('join_room'), containsPair('as_role', 'owner'));
  });

  testWidgets('BID-22 a watcher chooses a team and cannot bid', (tester) async {
    repo = FakeAuctionRepository(
      answers: {
        'teams_for_code': [
          {
            'id': 't1',
            'name': 'Sethi Strikers',
            'short_code': 'SST',
            'owner': 'Vikram',
          },
        ],
        'join_room': {'room': 'r1'},
      },
    );
    await show(tester, JoinScreen(auctions: repo));
    await tester.enterText(find.byKey(const Key('code')), 'CRX7K4QM');
    await tap(tester, 'Watcher');
    await tap(tester, 'Find teams');
    await tap(tester, 'Sethi Strikers');
    await tap(tester, 'Ask to watch');
    expect(only('join_room'), containsPair('team', 't1'));
    await open(tester, room(as: 'watcher', status: 'live', openLot: lot()));
    expect(find.textContaining('Bid 2 Cr'), findsNothing);
    expect(find.textContaining('You are watching'), findsOneWidget);
  });

  testWidgets('ROOM-3 a waiting joiner sees no auction data', (tester) async {
    await open(tester, room(as: 'waiting'));
    expect(find.text('Waiting for the auctioneer'), findsOneWidget);
    expect(find.text('Arjun Verma'), findsNothing);
  });

  testWidgets(
    'ROOM-4 TEAM-2 the auctioneer enables a team with its own purse',
    (tester) async {
      await open(
        tester,
        room(
          teams: [],
          members: [
            {
              'id': 'm9',
              'name': 'Priya',
              'role': 'owner',
              'status': 'waiting',
              'team': 't9',
              'team_name': 'Nair Knights',
            },
          ],
        ),
      );
      await tap(tester, 'Priya');
      await tester.enterText(find.widgetWithText(TextField, '120 Cr'), '90 Cr');
      await tap(tester, 'Enable team');
      expect(only('enable_member'), containsPair('member', 'm9'));
      expect(only('enable_member'), containsPair('purse', 900000000));
    },
  );

  testWidgets('ROOM-2 ROOM-5 the lobby shows the code, teams and purses', (
    tester,
  ) async {
    await open(tester, room());
    expect(find.text('CRX7K4QM'), findsOneWidget);
    expect(find.text('Sethi Strikers'), findsOneWidget);
    expect(find.text('Vikram · online'), findsOneWidget);
    await tap(tester, 'New code');
    expect(only('set_room_access'), containsPair('new_code', true));
  });

  testWidgets('TEAM-3 points are adjusted with a reason', (tester) async {
    await open(tester, room());
    await tap(tester, 'Sethi Strikers');
    await tap(tester, 'Adjust points');
    await tap(tester, 'Save');
    expect(find.text('Give a reason'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), '2 Cr');
    await tester.enterText(find.byType(TextField).at(1), 'Late fee');
    await tap(tester, 'Deduct');
    await tap(tester, 'Save');
    expect(only('adjust_points'), containsPair('amount', -20000000));
  });

  testWidgets('SALE-1 the auctioneer starts and puts up the next player', (
    tester,
  ) async {
    await open(tester, room(status: 'live'));
    await tap(tester, 'Put up Arjun Verma');
    expect(repo.sent('open_lot'), hasLength(1));
  });

  testWidgets('SALE-8 a sale needs a second confirmation', (tester) async {
    await open(
      tester,
      room(
        status: 'live',
        openLot: lot(price: 62500000, leader: 't1', closed: true),
      ),
    );
    await tap(tester, 'Sold to Sethi Strikers');
    expect(repo.sent('confirm_sold'), isEmpty);
    expect(find.text('Sell Arjun Verma?'), findsOneWidget);
    await tap(tester, 'Confirm sold');
    expect(only('confirm_sold'), containsPair('lot', 'lot1'));
  });

  testWidgets(
    'CTRL-2 CTRL-5 when time is up the auctioneer can add time or hold',
    (tester) async {
      await open(tester, room(status: 'live', openLot: lot(closed: true)));
      await tap(tester, '+15 s');
      expect(only('add_time'), containsPair('seconds', 15));
      await tap(tester, 'Hold');
      expect(repo.sent('hold_lot'), hasLength(1));
    },
  );

  testWidgets('CTRL-4 CTRL-13 CTRL-14 controls act on the block and the room', (
    tester,
  ) async {
    await open(
      tester,
      room(
        status: 'live',
        openLot: lot(price: 20000000, leader: 't1'),
      ),
    );
    await tap(tester, 'More controls');
    await tap(tester, 'Undo the last bid');
    expect(repo.sent('undo_bid'), hasLength(1));
    await tap(tester, 'Freeze a team');
    await tester.tap(find.byType(Switch).first);
    await settle(tester);
    expect(only('freeze_team'), containsPair('frozen', true));
    await tap(tester, 'Done');
    await tap(tester, 'Announce a message');
    await tester.enterText(find.byType(TextField), 'Five minutes');
    await tap(tester, 'Send');
    expect(only('announce'), containsPair('message', 'Five minutes'));
  });

  testWidgets('CTRL-6 CTRL-7 recalling a sold player says the points go back', (
    tester,
  ) async {
    await open(
      tester,
      room(
        status: 'live',
        players: [
          player(
            'p1',
            'Arjun Verma',
            status: 'sold',
            team: 't2',
            price: 50000000,
          ),
        ],
      ),
    );
    await tap(tester, 'More controls');
    await tap(tester, 'Recall a player');
    await tap(tester, 'Arjun Verma');
    expect(find.textContaining('gets 5 Cr back'), findsOneWidget);
    await tap(tester, 'Recall at base price');
    expect(only('recall_player'), containsPair('from_last', false));
  });

  testWidgets('SALE-3 BID-2 one tap bids the amount shown', (tester) async {
    await open(
      tester,
      room(
        as: 'owner',
        status: 'live',
        openLot: lot(price: 60000000, leader: 't2', next: 62500000),
      ),
    );
    expect(find.text('Rao Royals leads'), findsOneWidget);
    await tap(tester, 'Bid 6.25 Cr');
    expect(only('place_bid'), {
      'room': 'r1',
      'lot': 'lot1',
      'amount': 62500000,
    });
  });

  testWidgets('SALE-4 a refused bid says why', (tester) async {
    await open(tester, room(as: 'owner', status: 'live', openLot: lot()));
    repo.failures['place_bid'] = 'stale_price';
    await tap(tester, 'Bid 2 Cr');
    expect(find.textContaining('The price moved'), findsOneWidget);
    // The message must not sit on the button.
    await tester.tap(find.text('Bid 2 Cr'));
    await settle(tester);
    expect(repo.sent('place_bid'), hasLength(2));
  });

  testWidgets('SALE-5 BID-3 the leader cannot bid again', (tester) async {
    await open(
      tester,
      room(
        as: 'owner',
        status: 'live',
        openLot: lot(price: 20000000, leader: 't1'),
      ),
    );
    expect(find.text('You are leading'), findsOneWidget);
    await tap(tester, 'You are leading');
    expect(repo.sent('place_bid'), isEmpty);
  });

  testWidgets('SALE-6 BID-4 a blocked team is told the reason', (tester) async {
    await open(
      tester,
      room(
        as: 'owner',
        status: 'live',
        openLot: lot(blocked: 'foreign_limit'),
      ),
    );
    expect(find.text('Foreign player limit reached'), findsOneWidget);
  });

  testWidgets('SALE-11 with tap twice on, the first tap only arms', (
    tester,
  ) async {
    await open(
      tester,
      room(
        as: 'owner',
        status: 'live',
        openLot: lot(),
        change: {'confirm_bid': true},
      ),
    );
    await tap(tester, 'Bid 2 Cr');
    expect(repo.sent('place_bid'), isEmpty);
    await tap(tester, 'Tap again to bid 2 Cr');
    expect(repo.sent('place_bid'), hasLength(1));
  });

  testWidgets(
    'BID-5 BID-7 BID-8 BID-9 BID-11 the tabs keep the bid button in place',
    (tester) async {
      await open(
        tester,
        room(
          as: 'owner',
          status: 'live',
          openLot: lot(),
          events: [
            {
              'id': 1,
              'kind': 'sold',
              'message': 'Varun sold to Rao Royals for 5 Cr',
              'at': '2026-12-25T10:00:00Z',
            },
          ],
        ),
      );
      for (final (tab, expected) in [
        ('Squad', '18 more players'),
        ('Teams', 'Sethi Strikers (you)'),
        ('Players', 'Liam Hart'),
        ('Feed', 'Varun sold to Rao Royals for 5 Cr'),
      ]) {
        await tap(tester, tab);
        expect(find.text(expected), findsWidgets, reason: tab);
        expect(find.text('Bid 2 Cr'), findsOneWidget, reason: tab);
        expect(
          find.text('0 / 25 squad · 0 / 8 foreign'),
          findsOneWidget,
          reason: tab,
        );
      }
    },
  );

  testWidgets('BID-6 RTM-3 the previous team is asked about its card', (
    tester,
  ) async {
    await open(
      tester,
      room(
        as: 'owner',
        status: 'live',
        openLot: lot(
          status: 'rtm',
          price: 60000000,
          leader: 't2',
          rtmTeam: 't1',
        ),
      ),
    );
    await tap(tester, 'Use a card');
    expect(only('rtm_decide'), containsPair('use_card', true));
  });

  testWidgets('BID-14 passing a private target warns only that team', (
    tester,
  ) async {
    await open(
      tester,
      room(
        as: 'owner',
        status: 'live',
        openLot: lot(price: 70000000, leader: 't2', next: 72500000),
        plans: [
          {'player': 'p1', 'starred': true, 'target': 70000000},
        ],
      ),
    );
    expect(find.textContaining('Past your target of 7 Cr'), findsOneWidget);
  });

  testWidgets('BID-21 RESULT-5 a change on the server replaces what is shown', (
    tester,
  ) async {
    await open(tester, room(as: 'owner', status: 'live', openLot: lot()));
    repo.change(
      room(
        as: 'owner',
        status: 'live',
        openLot: lot(price: 90000000, leader: 't2', next: 92500000),
      ),
    );
    await settle(tester);
    expect(find.text('Bid 9.25 Cr'), findsOneWidget);
  });

  testWidgets(
    'SALE-2 BID-1 the block shows the player, price, leader, clock and bids',
    (tester) async {
      await open(
        tester,
        room(
          as: 'owner',
          status: 'live',
          openLot: lot(price: 60000000, leader: 't2', next: 62500000),
        ),
      );
      for (final text in [
        'Arjun Verma',
        'Batter',
        'Marquee',
        'Base 2 Cr',
        'Current bid',
        'Rao Royals leads',
        'seconds',
        'Bids',
      ]) {
        expect(find.text(text), findsWidgets, reason: text);
      }
    },
  );

  testWidgets('BID-10 BID-12 teams can open the running order and the rules', (
    tester,
  ) async {
    await open(
      tester,
      room(
        as: 'owner',
        status: 'live',
        openLot: lot(),
        events: [
          {
            'id': 1,
            'kind': 'rules',
            'message': 'The auctioneer changed the rules',
            'at': '2026-12-25T10:00:00Z',
          },
        ],
      ),
    );
    await tap(tester, 'Players');
    await tap(tester, 'Coming up');
    expect(find.text('Liam Hart'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await settle(tester);
    repo.answers = {'default_rules': rules};
    await tap(tester, 'Rules');
    expect(find.text('Rules in force'), findsOneWidget);
    expect(find.text('Changed'), findsNothing);
    expect(find.text('The auctioneer changed the rules'), findsOneWidget);
  });

  testWidgets(
    'BID-18 before the start a team sees the countdown, teams and retained players',
    (tester) async {
      final snapshot = room(
        as: 'owner',
        players: [
          player(
            'p3',
            'Dev Iyer',
            status: 'sold',
            team: 't1',
            price: 10000000,
            acquired: 'retained',
          ),
        ],
      );
      (snapshot['room'] as Map)['scheduled_at'] = DateTime.now()
          .add(const Duration(hours: 2))
          .toUtc()
          .toIso8601String();
      await open(tester, snapshot);
      expect(find.textContaining('Starts in 0'), findsOneWidget);
      expect(find.text('Retained players'), findsOneWidget);
      expect(find.text('Players'), findsOneWidget);
    },
  );

  testWidgets(
    'RTM-7 with Right to Match and retention off their screens are gone',
    (tester) async {
      await open(
        tester,
        room(change: {'rtm_on': false, 'retention_on': false}),
      );
      await tap(tester, 'Players');
      expect(find.text('Retentions'), findsNothing);
      await open(
        tester,
        room(
          as: 'owner',
          status: 'live',
          openLot: lot(),
          change: {'rtm_on': false},
        ),
      );
      await tap(tester, 'Teams');
      expect(find.textContaining('RTM cards'), findsNothing);
    },
  );

  testWidgets('POOL-15 a profile shows status, price and history', (
    tester,
  ) async {
    await open(
      tester,
      room(
        status: 'live',
        players: [
          player(
            'p1',
            'Arjun Verma',
            status: 'sold',
            team: 't2',
            price: 50000000,
          ),
        ],
        events: [
          {
            'id': 1,
            'kind': 'sold',
            'message': 'Arjun Verma sold to Rao Royals for 5 Cr',
            'at': '2026-12-25T10:00:00Z',
          },
        ],
      ),
    );
    await tap(tester, 'More controls');
    await tap(tester, 'Player pool');
    await tap(tester, 'Arjun Verma');
    expect(find.text('With Rao Royals'), findsOneWidget);
    expect(find.text('History'), findsOneWidget);
  });

  testWidgets('RESULT-3 BID-20 a team copies the summary and sees its spend', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await open(
      tester,
      room(
        as: 'owner',
        status: 'finished',
        players: [
          player(
            'p1',
            'Arjun Verma',
            status: 'sold',
            team: 't1',
            price: 50000000,
          ),
        ],
      ),
    );
    await tap(tester, 'Copy summary');
    expect(copied, contains('Arjun Verma - 5 Cr'));
    await tap(tester, 'My spend by role');
    expect(find.text('Spend by role'), findsOneWidget);
    expect(find.text('Top buys'), findsWidgets);
  });

  testWidgets('RESULT-1 RESULT-2 a finished auction shows squads and the log', (
    tester,
  ) async {
    await open(
      tester,
      room(
        status: 'finished',
        players: [
          player(
            'p1',
            'Arjun Verma',
            status: 'sold',
            team: 't1',
            price: 50000000,
          ),
          player('p2', 'Liam Hart', status: 'unsold'),
        ],
        events: [
          {
            'id': 1,
            'kind': 'auction',
            'message': 'The auction finished',
            'at': '2026-12-25T10:00:00Z',
          },
        ],
      ),
    );
    expect(find.text('1 player · spent 5 Cr'), findsOneWidget);
    await tap(tester, 'Unsold');
    expect(find.text('Liam Hart'), findsOneWidget);
    await tap(tester, 'Log');
    expect(find.text('The auction finished'), findsOneWidget);
    await tap(tester, 'Reopen auction');
    await tap(tester, 'Reopen');
    expect(repo.sent('reopen_auction'), hasLength(1));
  });
}
