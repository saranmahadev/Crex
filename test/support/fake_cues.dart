import 'package:crex/feedback/cues.dart';

/// Records what would have been heard and felt.
class FakeCues implements SoundPlayer, Buzzer, CueStore {
  final sounds = <String>[];
  final buzzes = <BuzzPattern>[];
  CuePrefs saved = const CuePrefs();
  DateTime now = DateTime(2026, 12, 25);

  late final cues = Cues(
    player: this,
    buzzer: this,
    store: this,
    clock: () => now,
  );

  @override
  Future<void> play(Object what) async {
    if (what is String) sounds.add(what);
    if (what is BuzzPattern) buzzes.add(what);
  }

  @override
  Future<CuePrefs> load() async => saved;

  @override
  Future<void> save(CuePrefs prefs) async => saved = prefs;
}
