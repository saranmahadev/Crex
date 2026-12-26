import 'package:crex/call/call_models.dart';
import 'package:crex/call/policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String video(
    CallMode mode, {
    bool speaking = false,
    bool saves = false,
    Network network = Network.excellent,
  }) =>
      '${videoFor(mode: mode, speaking: speaking, recipientSavesData: saves, network: network)}';

  test('CALL-9 the mode decides who sends what', () {
    expect(video(CallMode.voice), 'off');
    expect(video(CallMode.voice, speaking: true), '360p15');
    expect(video(CallMode.balanced), '180p10');
    expect(video(CallMode.balanced, speaking: true), '360p15');
    expect(video(CallMode.all), '360p20');
    expect(video(CallMode.all, network: Network.good), '360p15');
  });

  test('CALL-12 saving data leaves only the speaker', () {
    expect(video(CallMode.all, saves: true), 'off');
    expect(video(CallMode.all, saves: true, speaking: true), '360p20');
  });

  test('CALL-11 the network only lowers, falling fast and rising slowly', () {
    expect(video(CallMode.balanced, network: Network.excellent), '180p10');
    expect(video(CallMode.all, network: Network.average), '240p13');
    expect(video(CallMode.all, network: Network.veryPoor), 'off');
    final grader = NetworkGrader();
    final bad = gradeSample(loss: .2, rttMs: 100);
    expect(grader.add(bad), Network.good);
    expect(grader.add(bad), Network.veryPoor);
    final fine = gradeSample(loss: 0, rttMs: 50);
    for (var i = 0; i < 4; i++) {
      expect(grader.add(fine), Network.veryPoor);
    }
    expect(grader.add(fine), Network.poor, reason: 'one step at a time');
  });

  test('CALL-10 short noises are ignored and the speaker holds the floor', () {
    final picker = SpeakerPicker();
    var now = DateTime(2027);
    String? after(int ms, Map<String, double> levels) {
      now = now.add(Duration(milliseconds: ms));
      return picker.add(levels, now);
    }

    expect(after(0, {'a': .3}), isNull);
    expect(after(200, {'a': 0}), isNull);
    expect(after(200, {'a': .3}), isNull);
    expect(after(500, {'a': .3}), 'a');
    expect(after(200, {'a': 0, 'b': .4}), isNull);
    expect(after(500, {'b': .4}), isNull, reason: 'a was heard under 1 s ago');
    expect(after(400, {'b': .4}), 'b');
  });

  test('CALL-13 data is added up once across connections', () {
    final meter = DataMeter()
      ..add('x:1', 100, 10)
      ..add('x:1', 250, 40)
      ..add('y:1', 50, 50);
    expect((meter.sent, meter.received), (300, 90));
    meter.add('x:1', 260, 40);
    expect(meter.total, 400);
  });

  test('CALL-23 Opus is mono, quiet when silent and repairs losses', () {
    const sdp =
        'm=audio 9 RTP 111\r\na=rtpmap:111 opus/48000/2\r\n'
        'a=fmtp:111 minptime=10;useinbandfec=0\r\n';
    final tuned = tuneOpus(sdp);
    expect(tuned, contains('minptime=10'));
    expect(tuned, contains('useinbandfec=1'));
    expect(tuned, contains('usedtx=1'));
    expect(tuned, contains('stereo=0'));
    expect(tuned, contains('maxaveragebitrate=24000'));
    expect(tuneOpus('v=0'), 'v=0');
  });

  test('CALL-20 only STUN is configured, so no media is relayed', () {
    for (final s in iceServers) {
      expect(s['urls'], startsWith('stun:'));
      expect(s.keys, ['urls']);
    }
  });
}
