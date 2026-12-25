import 'dart:io';

import 'package:crex/auction/data/models.dart';
import 'package:crex/auction/screens/room_screen.dart';
import 'package:crex/design/app_theme.dart';
import 'package:crex/feedback/cues.dart';
import 'package:crex/feedback/moments.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_auction_repository.dart';
import '../support/fake_cues.dart';
import '../support/room_data.dart';

Snapshot look({
  String as = 'owner',
  Map<String, dynamic>? up,
  List<Map<String, dynamic>> events = const [],
  List<Map<String, dynamic>>? players,
  Map<String, dynamic> change = const {},
  bool paused = false,
}) => Snapshot(
  room(
    as: as,
    status: 'live',
    openLot: up,
    events: events,
    players: players,
    change: change,
    paused: paused,
  ),
);

Map<String, dynamic> event(String kind, [int id = 1]) => {
  'id': id,
  'kind': kind,
  'message': kind,
  'at': '2026-12-25T10:00:00Z',
};

void main() {
  test('FX-1 bids, outbid, time up and the hammer are told apart', () {
    final start = look(up: lot());
    final mine = look(up: lot(price: 20000000, leader: 't1'));
    final theirs = look(up: lot(price: 25000000, leader: 't2'));
    expect(moments(start, mine), [Cue.bidYou]);
    expect(moments(mine, theirs), [Cue.outbid]);
    expect(moments(start, theirs), [Cue.bidOther]);
    expect(
      moments(
        theirs,
        look(up: lot(price: 25000000, leader: 't2', closed: true)),
      ),
      [Cue.timeUp],
    );
    final once = look(up: lot()..['hammer_call'] = 1);
    expect(moments(start, once), [Cue.goingOnce]);
    expect(moments(once, look(up: lot()..['hammer_call'] = 2)), [
      Cue.goingTwice,
    ]);
  });

  test('FX-2 results, players, decisions and the room are announced', () {
    final up = look(up: lot());
    expect(moments(up, look(events: [event('sold')])), [Cue.sold]);
    expect(moments(up, look(events: [event('held')])), [Cue.unsold]);
    expect(moments(up, look(events: [event('announce')])), [Cue.announce]);
    expect(moments(look(), up), [Cue.playerUp]);
    expect(moments(up, look(up: lot(), paused: true)), [Cue.pause]);
    expect(moments(look(up: lot(), paused: true), up), [Cue.resume]);
    final won = look(
      events: [event('sold')],
      players: [player('p1', 'Arjun', status: 'sold', team: 't1')],
    );
    expect(moments(up, won), [Cue.youWon]);
    expect(
      moments(
        up,
        look(
          up: lot(status: 'rtm', rtmTeam: 't1'),
        ),
      ),
      [Cue.rtm],
    );
    expect(moments(Snapshot(room(as: 'waiting')), look()), [Cue.welcome]);
    // Old news is not repeated.
    final after = look(events: [event('sold')]);
    expect(moments(after, after), isEmpty);
  });

  test('FX-3 a lesser sound never cuts off a greater one', () {
    final heard = FakeCues();
    heard.cues.play(Cue.youWon);
    heard.cues.play(Cue.playerUp);
    expect(heard.sounds, ['you_won']);
    heard.now = heard.now.add(const Duration(seconds: 2));
    heard.cues.play(Cue.playerUp);
    heard.cues.play(Cue.outbid);
    expect(heard.sounds, ['you_won', 'player_up', 'outbid']);
  });

  test('FX-4 each switch silences its own thing and is remembered', () async {
    final heard = FakeCues();
    await heard.cues.update(const CuePrefs(sound: false));
    heard.cues.play(Cue.sold);
    expect(heard.sounds, isEmpty);
    expect(heard.buzzes, hasLength(1));
    await heard.cues.update(const CuePrefs(haptics: false, ticks: false));
    heard.now = heard.now.add(const Duration(seconds: 2));
    heard.cues
      ..play(Cue.tick)
      ..tap()
      ..play(Cue.sold);
    expect(heard.sounds, ['sold']);
    expect(heard.buzzes, hasLength(1));
    expect(heard.saved.ticks, isFalse);
  });

  test('FX-5 with a speaker phone, room sounds come from it alone', () {
    final team = FakeCues();
    team.cues.play(Cue.sold, speakerOnly: true);
    team.cues.play(Cue.outbid, speakerOnly: true);
    expect(team.sounds, ['outbid']);
    expect(team.buzzes, hasLength(2), reason: 'vibration is private');
    final host = FakeCues();
    host.cues.play(Cue.sold, speaker: true, speakerOnly: true);
    expect(host.sounds, ['sold']);
    final theirs = look(
      as: 'host',
      up: lot(price: 20000000, leader: 't2'),
    );
    expect(moments(look(as: 'host', up: lot()), theirs), isEmpty);
    expect(
      moments(
        look(as: 'host', up: lot()),
        look(
          as: 'host',
          up: lot(price: 20000000, leader: 't2'),
          change: {'speaker_only': true},
        ),
      ),
      [Cue.bidOther],
    );
  });

  testWidgets('FX-4 FX-6 the header icon opens switches; Bid taps back', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final heard = FakeCues();
    Cues.instance = heard.cues;
    final repo = FakeAuctionRepository(
      snapshot: room(as: 'owner', status: 'live', openLot: lot()),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: RoomScreen(auctions: repo, roomId: 'r1', poll: null),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await settle();
    await tester.tap(find.text('Bid 2 Cr'));
    await settle();
    expect(heard.buzzes.single.single.$2, Buzz.light);
    await tester.tap(find.byTooltip('Sound and vibration'));
    await settle();
    await tester.tap(find.text('Sound'));
    await settle();
    expect(heard.saved.sound, isFalse);
  });

  test('FX-1 FX-2 every cue has its sound file', () {
    for (final cue in Cue.values) {
      expect(File('assets/sounds/${cue.file}.wav').existsSync(), isTrue);
    }
  });

  test('FX-8 the Android icon is the stumps, not the default', () {
    const res = 'android/app/src/main/res';
    expect(
      File('$res/mipmap-anydpi-v26/ic_launcher.xml').readAsStringSync(),
      contains('ic_launcher_foreground'),
    );
    expect(
      File('$res/drawable/ic_launcher_foreground.xml').readAsStringSync(),
      contains('Stumps inside a C'),
    );
  });
}
