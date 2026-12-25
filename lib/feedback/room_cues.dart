/// Listens to a room and plays what happens in it, including the last seconds
/// of the clock.
library;

import 'dart:async';

import '../auction/data/models.dart';
import '../auction/data/room_controller.dart';
import 'cues.dart';
import 'moments.dart';

class RoomCues {
  RoomCues(this.room) {
    unawaited(Cues.instance.load());
    room.addListener(_changed);
  }

  final RoomController room;
  Snapshot? _last;
  Timer? _clock;

  /// The deadline being counted, and the last second sounded for it.
  DateTime? _deadline;
  int _sounded = 0;

  void dispose() {
    room.removeListener(_changed);
    _clock?.cancel();
  }

  void _play(Cue cue) {
    final s = room.snapshot!;
    Cues.instance.play(
      cue,
      speaker: s.auctioneer,
      speakerOnly: s.admitted && s.rules.on('speaker_only'),
    );
  }

  void _changed() {
    final next = room.snapshot;
    if (next == null || identical(next, _last)) return;
    final before = _last;
    _last = next;
    if (before != null) {
      final found = moments(before, next);
      if (found.isNotEmpty) _play(found.first);
    }
    _watchClock(next);
  }

  void _watchClock(Snapshot s) {
    final ends = s.admitted && !s.paused ? s.openLot?.endsAt : null;
    if (ends == _deadline) return;
    _clock?.cancel();
    _deadline = ends;
    _sounded = 0;
    if (ends == null || room.until(ends) == Duration.zero) return;
    _clock = Timer.periodic(const Duration(milliseconds: 200), (_) => _tick());
  }

  void _tick() {
    final s = room.snapshot!;
    final lot = s.openLot;
    if (lot == null) return;
    final left = room.until(_deadline!);
    final second = (left.inMilliseconds / 1000).ceil();
    final deciding = lot.status != 'open';
    if (left == Duration.zero) {
      _clock?.cancel();
      if (!deciding) _play(Cue.timeUp);
      return;
    }
    if (second > 5 || second == _sounded) return;
    _sounded = second;
    if (deciding) {
      if (second == 5 && myDecision(s)) _play(Cue.rtm);
    } else if (s.auctioneer || s.canBid) {
      _play(Cue.tick);
    }
  }
}
