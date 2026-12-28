/// Read-only views over the room snapshot the server sends.
library;

typedef Json = Map<String, dynamic>;

List<Json> _list(Object? v) => [
  for (final e in (v as List?) ?? const []) (e as Map).cast<String, dynamic>(),
];
Json _map(Object? v) => ((v as Map?) ?? const {}).cast<String, dynamic>();
DateTime? _time(Object? v) => v == null ? null : DateTime.parse(v as String);
int? _int(Object? v) => (v as num?)?.toInt();

class RoomSummary {
  RoomSummary(this.json);
  final Json json;
  String get id => json['id'] as String;
  String get name => json['name'] as String;
  String get status => json['status'] as String;
  bool get auctioneer => json['auctioneer'] as bool? ?? false;
  String? get memberStatus => json['member_status'] as String?;
  String? get role => json['role'] as String?;
  String? get team => json['team'] as String?;
  int get teams => _int(json['teams']) ?? 0;
  bool get practice => json['practice'] as bool? ?? false;
  bool get orphaned => json['orphaned'] as bool? ?? false;
  DateTime? get scheduledAt =>
      DateTime.tryParse(json['scheduled_at'] as String? ?? '');
}

class Member {
  Member(this.json);
  final Json json;
  String get id => json['id'] as String;
  String get name => json['name'] as String;
  bool get watcher => json['role'] == 'watcher';
  String get status => json['status'] as String;
  String? get team => json['team'] as String?;
  String get teamName => json['team_name'] as String? ?? 'No team';
  bool get online => json['online'] as bool? ?? false;
}

class Team {
  Team(this.json);
  final Json json;
  String get id => json['id'] as String;
  String get name => json['name'] as String;
  String get shortCode => json['short_code'] as String;
  String get colour => json['colour'] as String? ?? '#B7F34A';
  bool get frozen => json['frozen'] as bool? ?? false;

  /// The auctioneer has paused this team's reactions.
  bool get quiet => json['quiet'] as bool? ?? false;
  String? get owner => json['owner'] as String?;
  String? get ownerMember => json['owner_member'] as String?;
  String? get status => json['status'] as String?;
  bool get online => json['online'] as bool? ?? false;

  /// Null when the rules hide it from the reader.
  int? get purse => _int(json['purse']);
  int? get maxBid => _int(json['max_bid']);
  int? get rtmLeft => _int(json['rtm_left']);
}

const roles = {
  'batter': 'Batter',
  'bowler': 'Bowler',
  'allrounder': 'All-rounder',
  'keeper': 'Wicketkeeper',
};

class Player {
  Player(this.json);
  final Json json;
  String get id => json['id'] as String;
  String get name => json['name'] as String;
  String get role => json['role'] as String;
  String get roleName => roles[role] ?? role;
  int get basePrice => _int(json['base_price'])!;
  String? get batting => json['batting'] as String?;
  String? get bowling => json['bowling'] as String?;
  bool get marquee => json['marquee'] as bool? ?? false;
  bool get capped => json['capped'] as bool? ?? false;
  bool get u19 => json['u19'] as bool? ?? false;
  bool get overseas => json['overseas'] as bool? ?? false;
  String? get previousTeam => json['previous_team'] as String?;
  int? get matches => _int(json['matches']);
  int? get runs => _int(json['runs']);
  num? get strikeRate => json['strike_rate'] as num?;
  int? get wickets => _int(json['wickets']);
  num? get economy => json['economy'] as num?;
  String? get photoUrl => json['photo_url'] as String?;
  String? get set => json['set'] as String?;
  String get status => json['status'] as String;
  int? get position => _int(json['position']);
  String? get team => json['team'] as String?;
  int? get price => _int(json['price']);
  String? get acquired => json['acquired'] as String?;

  String get initials => initialsOf(name);
  List<String> get flags => [
    if (marquee) 'Marquee',
    capped ? 'Capped' : 'Uncapped',
    if (u19) 'U19',
    if (overseas) 'Foreign',
  ];
}

String initialsOf(String name) => name
    .split(RegExp(r'\s+'))
    .where((w) => w.isNotEmpty)
    .take(2)
    .map((w) => String.fromCharCode(w.runes.first))
    .join()
    .toUpperCase();

class AuctionSet {
  AuctionSet(this.json);
  final Json json;
  String get id => json['id'] as String;
  String get name => json['name'] as String;
}

class BidEntry {
  BidEntry(this.json);
  final Json json;
  String? get team => json['team'] as String?;
  int get amount => _int(json['amount'])!;
  bool get byAuctioneer => json['by_auctioneer'] as bool? ?? false;
  bool get boost => json['boost'] as bool? ?? false;
}

class Lot {
  Lot(this.json);
  final Json json;
  String get id => json['id'] as String;
  String get player => json['player'] as String;
  String get status => json['status'] as String;
  int get basePrice => _int(json['base_price'])!;
  int? get price => _int(json['price']);
  int get nextAmount => _int(json['next_amount'])!;

  /// The ladder step a boost must be a whole number of.
  int get step => _int(json['step']) ?? 1;
  bool get boosted => json['boosted'] as bool? ?? false;
  bool get closed => json['closed'] as bool? ?? false;
  DateTime? get endsAt => _time(json['ends_at']);
  int? get remainingMs => _int(json['remaining_ms']);
  int get hammerCall => _int(json['hammer_call']) ?? 0;
  String? get leader => json['leader'] as String?;
  bool get hasLeader => json['has_leader'] as bool? ?? false;
  String? get rtmTeam => json['rtm_team'] as String?;

  /// Why the reader's team may not bid, or null.
  String? get blocked => json['blocked'] as String?;
  List<BidEntry> get bids => _list(json['bids']).map(BidEntry.new).toList();

  /// Still on the block, waiting for bids or a decision.
  bool get open =>
      !const {'sold', 'unsold', 'held', 'withdrawn'}.contains(status);
}

class AuctionEvent {
  AuctionEvent(this.json);
  final Json json;
  int get id => _int(json['id'])!;
  String get kind => json['kind'] as String;
  String get message => json['message'] as String;
  bool get override => json['override'] as bool? ?? false;
  DateTime get at => _time(json['at'])!;
}

class PointEntry {
  PointEntry(this.json);
  final Json json;
  String get team => json['team'] as String;
  int get amount => _int(json['amount'])!;
  String get kind => json['kind'] as String;
  String? get reason => json['reason'] as String?;
}

class PlayerPlan {
  PlayerPlan(this.json);
  final Json json;
  String get player => json['player'] as String;
  bool get starred => json['starred'] as bool? ?? false;
  int? get target => _int(json['target']);
  String? get note => json['note'] as String?;

  /// 'must', 'want', 'cheap' or null.
  String? get priority => json['priority'] as String?;

  /// The player to chase if this one is lost.
  String? get backup => json['backup'] as String?;

  /// In the plan, not only a note.
  bool get planned => starred || priority != null || target != null;
}

const priorityNames = {
  'must': 'Must have',
  'want': 'Want',
  'cheap': 'If cheap',
};

/// The auction rules, with the names the server uses.
class Rules {
  Rules(this.json);
  final Json json;
  int number(String key) => _int(json[key]) ?? 0;
  bool on(String key) => json[key] as bool? ?? false;
  String text(String key) => json[key] as String? ?? '';
  List<int> amounts(String key) => [
    for (final v in (json[key] as List?) ?? const []) (v as num).toInt(),
  ];
  List<Json> get ladder => _list(json['ladder']);
}

class Snapshot {
  Snapshot(this.json)
    : teams = _list(json['teams']).map(Team.new).toList(),
      members = _list(json['members']).map(Member.new).toList(),
      players = _list(json['players']).map(Player.new).toList(),
      sets = _list(json['sets']).map(AuctionSet.new).toList(),
      events = _list(json['events']).map(AuctionEvent.new).toList(),
      points = _list(json['points']).map(PointEntry.new).toList(),
      plans = {
        for (final p in _list(json['plans']).map(PlayerPlan.new)) p.player: p,
      },
      roleTargets = {
        for (final role in roles.keys)
          role: ?_int(_map(json['role_targets'])[role]),
      },
      shortlist = {
        for (final e in _list(json['shortlist']))
          e['player'] as String: _int(e['teams'])!,
      },
      rules = Rules(_map(json['rules'])),
      lot = json['lot'] == null ? null : Lot(_map(json['lot']));

  final Json json;
  final List<Team> teams;
  final List<Member> members;
  final List<Player> players;
  final List<AuctionSet> sets;
  final List<AuctionEvent> events;
  final List<PointEntry> points;
  final Map<String, PlayerPlan> plans;
  final Map<String, int> shortlist;

  /// How many of each role the team aims for.
  final Map<String, int> roleTargets;
  final Rules rules;
  final Lot? lot;

  Json get _room => _map(json['room']);
  Json get _me => _map(json['me']);

  String get roomId => _room['id'] as String;
  String get name => _room['name'] as String;
  String get status => _room['status'] as String;
  DateTime? get scheduledAt => _time(_room['scheduled_at']);
  String? get code => _room['code'] as String?;
  bool get paused => _room['paused'] as bool? ?? false;
  DateTime? get breakEndsAt => _time(_room['break_ends_at']);
  bool get locked => _room['locked'] as bool? ?? false;
  bool get orderLocked => _room['order_locked'] as bool? ?? false;
  bool get accelerated => _room['accelerated'] as bool? ?? false;
  bool get practice => _room['practice'] as bool? ?? false;
  bool get reactionsOn => _room['reactions'] as bool? ?? true;
  bool get watcherReactions => _room['reaction_watchers'] as bool? ?? false;
  bool get reactionSounds => _room['reaction_sounds'] as bool? ?? false;
  DateTime get serverNow => _time(json['server_now']) ?? DateTime.now();

  bool get auctioneer => _me['auctioneer'] as bool? ?? false;
  String? get myRole => _me['role'] as String?;
  String? get myStatus => _me['status'] as String?;
  String? get myTeamId => _me['team'] as String?;
  String? get myTeamName => _me['team_name'] as String?;

  /// True once the reader may see the auction.
  bool get admitted => auctioneer || myStatus == 'enabled';
  bool get watcher => !auctioneer && myRole == 'watcher';

  /// Only an enabled owner bids or keeps plans.
  bool get canBid => !auctioneer && myRole == 'owner' && myStatus == 'enabled';

  Team? team(String? id) => teams.where((t) => t.id == id).firstOrNull;
  Team? get myTeam => team(myTeamId);
  Player? player(String? id) => players.where((p) => p.id == id).firstOrNull;
  AuctionSet? set(String? id) => sets.where((s) => s.id == id).firstOrNull;

  Lot? get openLot => lot != null && lot!.open ? lot : null;
  Player? get onBlock => player(openLot?.player);

  List<Player> squad(String teamId) =>
      players.where((p) => p.team == teamId).toList();

  /// Waiting players in running order, as far as the reader may see it.
  List<Player> get queue {
    final order = {for (var i = 0; i < sets.length; i++) sets[i].id: i};
    return players
        .where((p) => p.status == 'waiting' && p.position != null)
        .toList()
      ..sort((a, b) {
        final s = (order[a.set] ?? sets.length).compareTo(
          order[b.set] ?? sets.length,
        );
        return s != 0 ? s : a.position!.compareTo(b.position!);
      });
  }
}
