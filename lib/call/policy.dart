/// Every decision about quality and speaking, free of any media library.
library;

import 'dart:math';

import 'call_models.dart';

/// Only STUN: it finds a phone's public address. No relay is configured.
const iceServers = [
  {'urls': 'stun:stun.cloudflare.com:3478'},
  {'urls': 'stun:stun.l.google.com:19302'},
];

const maxPeople = 10;
const captureWidth = 640, captureHeight = 360, captureFps = 20;
const audioBitrate = 24000;

/// What one outgoing video stream should be. Zero bitrate sends nothing.
class VideoParams {
  const VideoParams(this.bitrate, this.fps, this.scale);
  static const off = VideoParams(0, 0, 1);
  static const high = VideoParams(350000, 20, 1);
  static const normal = VideoParams(250000, 15, 1);
  static const reduced = VideoParams(175000, 13, 1.5);
  static const low = VideoParams(120000, 10, 2);

  final int bitrate, fps;

  /// How much smaller than the captured 360p picture.
  final double scale;
  bool get active => bitrate > 0;

  VideoParams worseOf(VideoParams other) =>
      other.bitrate < bitrate ? other : this;

  @override
  String toString() => active ? '${360 ~/ scale}p$fps' : 'off';
}

/// The network's state on one connection, best first.
enum Network { excellent, good, average, poor, veryPoor }

const _forNetwork = {
  Network.excellent: VideoParams.high,
  Network.good: VideoParams.normal,
  Network.average: VideoParams.reduced,
  Network.poor: VideoParams.low,
  Network.veryPoor: VideoParams.off,
};

/// What to send one recipient.
VideoParams videoFor({
  required CallMode mode,
  required bool speaking,
  required bool recipientSavesData,
  required Network network,
}) {
  final wanted = switch (mode) {
    CallMode.all => VideoParams.high,
    _ when speaking => VideoParams.normal,
    CallMode.voice => VideoParams.off,
    CallMode.balanced => VideoParams.low,
  };
  if (recipientSavesData && !speaking) return VideoParams.off;
  // The network only ever lowers what the mode asks for.
  return wanted.worseOf(_forNetwork[network]!);
}

Network gradeSample({
  required double loss,
  required double rttMs,
  double? availableBitrate,
}) {
  final bw = availableBitrate ?? double.infinity;
  if (loss > .15 || rttMs > 1200 || bw < 60000) return Network.veryPoor;
  if (loss > .08 || rttMs > 700 || bw < 150000) return Network.poor;
  if (loss > .04 || rttMs > 400 || bw < 250000) return Network.average;
  if (loss > .01 || rttMs > 200) return Network.good;
  return Network.excellent;
}

/// Goes down after two bad samples and up one step after five good ones.
class NetworkGrader {
  Network level = Network.good;
  int _worse = 0, _better = 0;

  Network add(Network sample) {
    if (sample.index > level.index) {
      _better = 0;
      if (++_worse >= 2) {
        level = sample;
        _worse = 0;
      }
    } else if (sample.index < level.index) {
      _worse = 0;
      if (++_better >= 5) {
        level = Network.values[level.index - 1];
        _better = 0;
      }
    } else {
      _worse = _better = 0;
    }
    return level;
  }
}

/// Chooses who is speaking from sound levels, ignoring short noises.
class SpeakerPicker {
  SpeakerPicker({
    this.threshold = .02,
    this.minSpeaking = const Duration(milliseconds: 500),
    this.hold = const Duration(seconds: 1),
    this.debounce = const Duration(milliseconds: 500),
  });

  final double threshold;
  final Duration minSpeaking, hold, debounce;

  String? speaker;
  final _since = <String, DateTime>{};
  DateTime? _heard, _changed;

  /// Returns the new speaker when it changes.
  String? add(Map<String, double> levels, DateTime now) {
    _since.removeWhere((who, _) => (levels[who] ?? 0) < threshold);
    for (final e in levels.entries) {
      if (e.value >= threshold) _since.putIfAbsent(e.key, () => now);
    }
    if ((levels[speaker] ?? 0) >= threshold) _heard = now;
    // The current speaker keeps the floor through short pauses.
    if (_heard != null && now.difference(_heard!) < hold) return null;
    if (_changed != null && now.difference(_changed!) < debounce) return null;
    final ready = [
      for (final e in _since.entries)
        if (e.key != speaker && now.difference(e.value) >= minSpeaking) e.key,
    ];
    if (ready.isEmpty) return null;
    ready.sort((a, b) => levels[b]!.compareTo(levels[a]!));
    speaker = ready.first;
    _heard = _changed = now;
    return speaker;
  }
}

/// Totals from connection counters, which restart with each connection.
class DataMeter {
  int sent = 0, received = 0;
  final _last = <String, (int, int)>{};

  void add(String connection, int bytesSent, int bytesReceived) {
    final (s, r) = _last[connection] ?? (0, 0);
    sent += max(0, bytesSent - s);
    received += max(0, bytesReceived - r);
    _last[connection] = (bytesSent, bytesReceived);
  }

  int get total => sent + received;
}

/// Opus as speech: mono, silent when quiet, repairs lost packets.
String tuneOpus(String sdp) {
  final pt = RegExp(
    r'a=rtpmap:(\d+) opus/48000',
    caseSensitive: false,
  ).firstMatch(sdp)?[1];
  if (pt == null) return sdp;
  const want = {
    'useinbandfec': '1',
    'usedtx': '1',
    'stereo': '0',
    'maxaveragebitrate': '$audioBitrate',
  };
  return sdp.replaceFirstMapped(RegExp('a=fmtp:$pt ([^\r\n]*)'), (m) {
    final params = {
      for (final part in m[1]!.split(';'))
        if (part.contains('='))
          part.split('=').first.trim(): part.split('=').last.trim(),
      ...want,
    };
    return 'a=fmtp:$pt ${params.entries.map((e) => '${e.key}=${e.value}').join(';')}';
  });
}
