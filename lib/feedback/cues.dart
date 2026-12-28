/// Every sound and vibration in the app, and each phone's switches for them.
library;

import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

enum Buzz { selection, light, medium, heavy, long }

/// A pattern: each entry waits that many milliseconds, then buzzes.
typedef BuzzPattern = List<(int, Buzz)>;

const BuzzPattern _twoHeavy = [(0, Buzz.heavy), (130, Buzz.heavy)];

/// A moment worth hearing. A higher [priority] is not talked over by a lower
/// one. [shared] sounds are for the room; the rest are for one team or person.
enum Cue {
  bidYou('bid_you', [(0, Buzz.medium)], 210),
  bidOther('bid_other', [], 100, shared: true),
  outbid('outbid', _twoHeavy, 580, priority: 3),
  refused('refused', [(0, Buzz.light), (80, Buzz.light)], 310),
  tick('tick', [(0, Buzz.selection)], 60, priority: 0, shared: true),
  timeUp('time_up', [(0, Buzz.medium)], 360, shared: true),
  goingOnce('going_1', [(0, Buzz.medium)], 190, shared: true),
  goingTwice(
    'going_2',
    [(0, Buzz.medium), (240, Buzz.medium)],
    450,
    shared: true,
  ),
  sold('sold', [(0, Buzz.heavy)], 1140, priority: 2, shared: true),
  youWon(
    'you_won',
    [(0, Buzz.light), (90, Buzz.medium), (110, Buzz.heavy)],
    1460,
    priority: 4,
  ),
  unsold('unsold', [(0, Buzz.light)], 610, priority: 2, shared: true),
  playerUp('player_up', [(0, Buzz.light)], 740, shared: true),
  starred('starred', _twoHeavy, 760),
  rtm('rtm', [(0, Buzz.long), (300, Buzz.long)], 640, priority: 5),
  announce('announce', [(0, Buzz.medium)], 880, shared: true),
  pause('pause', [(0, Buzz.light)], 510, shared: true),
  resume('resume', [(0, Buzz.light)], 510, shared: true),
  welcome('welcome', [(0, Buzz.medium)], 940),
  react('react', [], 160, priority: 0, shared: true);

  const Cue(
    this.file,
    this.pattern,
    this.millis, {
    this.priority = 1,
    this.shared = false,
  });

  final String file;
  final BuzzPattern pattern;
  final int millis;
  final int priority;
  final bool shared;
}

/// What this phone's owner has switched on.
@immutable
class CuePrefs {
  const CuePrefs({this.sound = true, this.haptics = true, this.ticks = true});

  final bool sound, haptics, ticks;

  CuePrefs copyWith({bool? sound, bool? haptics, bool? ticks}) => CuePrefs(
    sound: sound ?? this.sound,
    haptics: haptics ?? this.haptics,
    ticks: ticks ?? this.ticks,
  );
}

abstract interface class SoundPlayer {
  Future<void> play(String file);
}

abstract interface class Buzzer {
  Future<void> play(BuzzPattern pattern);
}

abstract interface class CueStore {
  Future<CuePrefs> load();
  Future<void> save(CuePrefs prefs);
}

class Cues {
  Cues({
    SoundPlayer? player,
    Buzzer? buzzer,
    CueStore? store,
    DateTime Function()? clock,
  }) : _player = player ?? PhoneSoundPlayer(),
       _buzzer = buzzer ?? PhoneBuzzer(),
       _store = store ?? SecureCueStore(),
       _now = clock ?? DateTime.now;

  /// Replaced in tests.
  static Cues instance = Cues();

  final SoundPlayer _player;
  final Buzzer _buzzer;
  final CueStore _store;
  final DateTime Function() _now;

  final prefs = ValueNotifier(const CuePrefs());
  bool _loaded = false;
  Cue? _current;
  DateTime? _until;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      prefs.value = await _store.load();
    } catch (_) {
      // The defaults stand if the phone cannot read them.
    }
  }

  Future<void> update(CuePrefs next) async {
    prefs.value = next;
    try {
      await _store.save(next);
    } catch (_) {
      // Kept for this run at least.
    }
  }

  /// [speaker] is the auctioneer's phone. With [speakerOnly], the room's
  /// sounds come from that phone alone.
  void play(Cue cue, {bool speaker = false, bool speakerOnly = false}) {
    final on = prefs.value;
    if (cue == Cue.tick && !on.ticks) return;
    final now = _now();
    if (_current != null &&
        now.isBefore(_until!) &&
        cue.priority < _current!.priority) {
      return;
    }
    _current = cue;
    _until = now.add(Duration(milliseconds: cue.millis));
    if (on.sound && !(speakerOnly && cue.shared && !speaker)) {
      unawaited(_player.play(cue.file));
    }
    if (on.haptics && cue.pattern.isNotEmpty) {
      unawaited(_buzzer.play(cue.pattern));
    }
  }

  /// The light touch under an important button.
  void tap() {
    if (prefs.value.haptics) unawaited(_buzzer.play(const [(0, Buzz.light)]));
  }
}

class PhoneSoundPlayer implements SoundPlayer {
  AudioPlayer? _player;

  /// Follows the phone's silent switch and leaves other audio playing.
  Future<AudioPlayer> _ready() async {
    if (_player case final ready?) return ready;
    final player = AudioPlayer();
    await player.setAudioContext(
      AudioContext(
        android: const AudioContextAndroid(
          usageType: AndroidUsageType.assistanceSonification,
          contentType: AndroidContentType.sonification,
          audioFocus: AndroidAudioFocus.none,
        ),
        iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
      ),
    );
    return _player = player;
  }

  @override
  Future<void> play(String file) async {
    try {
      final player = await _ready();
      await player.stop();
      await player.play(AssetSource('sounds/$file.wav'));
    } catch (_) {
      // A phone that cannot play it still shows the news on screen.
    }
  }
}

class PhoneBuzzer implements Buzzer {
  @override
  Future<void> play(BuzzPattern pattern) async {
    for (final (wait, buzz) in pattern) {
      if (wait > 0) {
        await Future<void>.delayed(Duration(milliseconds: wait));
      }
      await switch (buzz) {
        Buzz.selection => HapticFeedback.selectionClick(),
        Buzz.light => HapticFeedback.lightImpact(),
        Buzz.medium => HapticFeedback.mediumImpact(),
        Buzz.heavy => HapticFeedback.heavyImpact(),
        Buzz.long => HapticFeedback.vibrate(),
      };
    }
  }
}

class SecureCueStore implements CueStore {
  static const _key = 'cue_prefs';
  static const _storage = FlutterSecureStorage();

  @override
  Future<CuePrefs> load() async {
    // Three flags: sound, haptics, ticks.
    final saved = await _storage.read(key: _key);
    if (saved == null || saved.length != 3) return const CuePrefs();
    return CuePrefs(
      sound: saved[0] == '1',
      haptics: saved[1] == '1',
      ticks: saved[2] == '1',
    );
  }

  @override
  Future<void> save(CuePrefs prefs) => _storage.write(
    key: _key,
    value: [
      prefs.sound,
      prefs.haptics,
      prefs.ticks,
    ].map((on) => on ? '1' : '0').join(),
  );
}
