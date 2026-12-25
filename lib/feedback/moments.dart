/// What happened between two looks at a room, as this reader should hear it.
library;

import '../auction/data/models.dart';
import 'cues.dart';

/// The cues for the change, the most important first.
List<Cue> moments(Snapshot before, Snapshot after) {
  if (!before.admitted) {
    return after.admitted && !after.auctioneer ? const [Cue.welcome] : const [];
  }
  if (!after.admitted) return const [];
  final found = <Cue>{};
  final team = after.auctioneer ? null : after.myTeamId;
  final was = before.openLot;
  final lot = after.openLot;

  if (after.paused != before.paused) {
    found.add(after.paused ? Cue.pause : Cue.resume);
  }
  if (after.breakEndsAt != null && before.breakEndsAt == null) {
    found.add(Cue.announce);
  }

  final seen = before.events.fold(0, (top, e) => e.id > top ? e.id : top);
  for (final event in after.events.where((e) => e.id > seen)) {
    switch (event.kind) {
      case 'sold':
        found.add(Cue.sold);
      case 'unsold' || 'held':
        found.add(Cue.unsold);
      case 'announce':
        found.add(Cue.announce);
    }
  }
  if (team != null) {
    final had = before.squad(team).map((p) => p.id).toSet();
    if (after.squad(team).any((p) => !had.contains(p.id))) {
      found
        ..remove(Cue.sold)
        ..add(Cue.youWon);
    }
  }

  if (lot != null && lot.id != was?.id) {
    final starred = team != null && (after.plans[lot.player]?.starred ?? false);
    found.add(starred ? Cue.starred : Cue.playerUp);
  } else if (lot != null && was != null) {
    final mine = team != null && lot.leader == team;
    final wasMine = team != null && was.leader == team;
    if (lot.hasLeader && lot.price != was.price && lot.status == 'open') {
      found.add(
        mine
            ? Cue.bidYou
            : wasMine
            ? Cue.outbid
            : Cue.bidOther,
      );
    }
    if (lot.closed && !was.closed && lot.status == 'open') {
      found.add(Cue.timeUp);
    }
    if (lot.hammerCall > was.hammerCall) {
      found.add(lot.hammerCall == 1 ? Cue.goingOnce : Cue.goingTwice);
    }
  }
  if (lot != null && lot.status != was?.status && myDecision(after)) {
    found.add(Cue.rtm);
  }
  // The auctioneer hears other teams' bids only when playing for the room.
  if (after.auctioneer && !after.rules.on('speaker_only')) {
    found.remove(Cue.bidOther);
  }
  return found.toList()..sort((a, b) => b.priority.compareTo(a.priority));
}

/// A Right to Match step is waiting on this reader.
bool myDecision(Snapshot s) {
  final lot = s.openLot;
  if (lot == null || !s.canBid) return false;
  return switch (lot.status) {
    'rtm' || 'rtm_match' => lot.rtmTeam == s.myTeamId,
    'rtm_raise' => lot.leader == s.myTeamId,
    _ => false,
  };
}
