import 'package:crex/call/call_controller.dart';
import 'package:crex/call/media.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_call.dart';
import '../support/fake_phone.dart';

void main() {
  late FakeCallRepository repo;
  late FakeEngine engine;
  late CallController call;

  Future<void> start({String me = 'b', String role = 'owner'}) async {
    repo = FakeCallRepository(me: me, role: role)..on = true;
    engine = FakeEngine();
    call = CallController(repo, engine, 'r1', beat: null, listening: null)
      ..start();
    await call.refresh();
    addTearDown(call.dispose);
  }

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  test('CALL-21 one connection each; the smaller id offers', () async {
    await start();
    repo.people.addAll([person('a', 'Ann'), person('c', 'Cy')]);
    await call.join(mic: true, camera: false);
    await call.refresh();
    expect(engine.links, hasLength(2));
    final offers = repo.sent('offer');
    expect([for (final o in offers) o['recipient']], ['c']);
    expect((offers.single['data']! as Map)['from_session'], 7);
    expect((offers.single['data']! as Map)['to_session'], 1);
  });

  test('CALL-21 early candidates wait, and old sessions are ignored', () async {
    await start();
    repo.people.add(person('a', 'Ann', session: 3));
    await call.join(mic: false, camera: false);
    final link = engine.links.single;
    repo.deliver('a', 'ice', {
      'candidate': {'candidate': 'early'},
    }, theirSession: 3);
    await settle();
    expect(link.candidates, isEmpty);
    repo.deliver('a', 'offer', {'sdp': 'o'}, theirSession: 3, to: 99);
    await settle();
    expect(repo.sent('answer'), isEmpty, reason: 'meant for an old session');
    repo.deliver('a', 'offer', {'sdp': 'o'}, theirSession: 3);
    await settle();
    expect(repo.sent('answer'), hasLength(1));
    expect(link.candidates, hasLength(1));

    repo.people.first['session'] = 4;
    await call.refresh();
    expect(link.closed, isTrue);
    expect(engine.links, hasLength(2));
  });

  test('CALL-22 a failed link restarts twice, then is reported', () async {
    await start();
    repo.people.add(person('c', 'Cy'));
    await call.join(mic: true, camera: false);
    final link = engine.links.single;
    final peer = call.peers['c']!;
    for (var i = 0; i < 4; i++) {
      link.onState(LinkState.failed);
      await call.restart(peer);
    }
    expect(link.restarts, 2);
    expect(peer.unreachable, isTrue);
    await call.retryAll();
    expect(link.restarts, 3);
  });

  test('CALL-22 the other side asks for the restart', () async {
    await start();
    repo.people.add(person('a', 'Ann'));
    await call.join(mic: true, camera: false);
    await call.restart(call.peers['a']!);
    expect(repo.sent('restart'), hasLength(1));
  });

  test('CALL-15 CALL-16 the auctioneer mutes, blocks and asks', () async {
    await start();
    repo.mutedOnJoin = false;
    repo.people.add(person('a', 'Ann'));
    await call.join(mic: true, camera: true);
    expect(call.micOn, isTrue);
    repo.mine['mutes'] = 1;
    repo.mine['cam_offs'] = 1;
    await call.refresh();
    expect((call.micOn, call.camOn, engine.media!.mic), (false, false, false));
    repo.mine['mic_blocked'] = true;
    await call.refresh();
    await call.setMic(true);
    expect(call.micOn, isFalse);
    repo.mine['mic_blocked'] = false;
    repo.mine['asks'] = 1;
    await call.refresh();
    expect((call.asked, call.micOn), (1, false));
    repo.people.first['mic_blocked'] = true;
    await call.refresh();
    expect(engine.links.single.plays, isFalse, reason: 'not played either');
  });

  test('CALL-2 teams join muted when asked to', () async {
    await start();
    await call.join(mic: true, camera: false);
    expect(call.micOn, isFalse);
  });

  test('CALL-9 CALL-12 video follows the mode and the speaker', () async {
    await start();
    repo.people.add(person('c', 'Cy'));
    await call.join(mic: false, camera: true);
    final link = engine.links.single;
    expect(link.videos.last, 'off', reason: 'voice first, not speaking');
    repo.speaker = 'b';
    await call.refresh();
    expect(link.videos.last, '360p15');
    repo.mode = 'balanced';
    repo.speaker = 'c';
    await call.refresh();
    expect(link.videos.last, '180p10');
    repo.people.first['save_data'] = true;
    await call.refresh();
    expect(link.videos.last, 'off');
  });

  test('CALL-10 only the leading phone picks the speaker', () async {
    await start();
    var now = DateTime(2027);
    final leading = CallController(
      repo,
      engine,
      'r1',
      beat: null,
      listening: null,
      now: () => now,
    )..start();
    addTearDown(leading.dispose);
    repo.people.add(person('c', 'Cy', mic: true));
    repo.leader = 'b';
    await leading.refresh();
    await leading.join(mic: false, camera: false);
    engine.links.last.next = const LinkStats(remoteLevel: .4);
    await leading.hear();
    now = now.add(const Duration(milliseconds: 600));
    await leading.hear();
    expect(
      repo.calls.singleWhere((c) => c.$1 == 'call_speaker').$2['who'],
      'c',
    );
  });

  test(
    'CALL-13 CALL-14 measures, then releases everything on leaving',
    () async {
      final phone = FakePhone()..install();
      await start();
      repo.people.add(person('c', 'Cy'));
      await call.join(mic: true, camera: true);
      expect(phone.inCall, isTrue);
      final link = engine.links.single..next = const LinkStats(bytesSent: 500);
      link.onState(LinkState.connected);
      await call.measure();
      expect(call.meter.sent, 500);
      final media = engine.media!;
      await call.leave();
      expect((link.closed, media.disposed, phone.inCall), (true, true, false));
      expect(repo.names, contains('call_leave'));
    },
  );

  test('CALL-17 CALL-1 being removed or the call ending drops out', () async {
    await start();
    await call.join(mic: true, camera: false);
    repo.removed = true;
    await call.refresh();
    expect((call.joined, call.exit), (false, CallExit.removed));
    repo.removed = false;
    repo.people.clear();
    await call.join(mic: true, camera: false);
    repo.on = false;
    await call.refresh();
    expect((call.joined, call.exit), (false, CallExit.ended));
  });

  test('CALL-4 a full call is refused and nothing stays open', () async {
    await start();
    repo.failures['call_join'] = 'call_full';
    expect(await call.join(mic: true, camera: false), isFalse);
    expect((call.problem, engine.media!.disposed), ('call_full', true));
  });
}
