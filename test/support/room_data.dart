/// A room as the server describes it, for widget tests.
library;

const rules = <String, dynamic>{
  'purse': 1200000000,
  'max_teams': 10,
  'min_teams': 2,
  'late_join': true,
  'watchers': true,
  'squad_min': 18,
  'squad_max': 25,
  'foreign_on': true,
  'foreign_max': 8,
  'u19_on': false,
  'u19_min': 0,
  'u19_max': 25,
  'role_min_on': false,
  'min_batter': 0,
  'min_bowler': 0,
  'min_allrounder': 0,
  'min_keeper': 0,
  'price_cap_on': false,
  'price_cap': 300000000,
  'reserve_on': true,
  'ladder': [
    {'below': 10000000, 'step': 500000},
    {'below': null, 'step': 2500000},
  ],
  'base_prices': [3000000, 20000000],
  'jump_bids': false,
  'confirm_bid': false,
  'timer_mode': 'clock',
  'open_seconds': 30,
  'bid_seconds': 15,
  'alert': true,
  'speaker_only': false,
  'auto_next': false,
  'rtm_on': true,
  'rtm_limit': 6,
  'rtm_seconds': 20,
  'rtm_raise': true,
  'retention_on': true,
  'retention_costs': [180000000],
  'retention_uncapped': 40000000,
  'accel_on': true,
  'accel_picker': 'teams',
  'accel_open': 15,
  'accel_bid': 10,
  'accel_lower_base': false,
  'flags': <Object>[],
  'show_purses': true,
  'show_leader': true,
  'show_history': true,
  'upcoming': 'all',
};

Map<String, dynamic> player(
  String id,
  String name, {
  String status = 'waiting',
  String? team,
  int? price,
  String role = 'batter',
  int base = 20000000,
  int position = 1,
  bool overseas = false,
  String? acquired,
}) => {
  'id': id,
  'name': name,
  'role': role,
  'base_price': base,
  'status': status,
  'position': position,
  'team': ?team,
  'price': ?price,
  'acquired': ?acquired,
  'set': 's1',
  'overseas': overseas,
};

Map<String, dynamic> team(
  String id,
  String name, {
  int purse = 1200000000,
  String? owner = 'Vikram',
}) => {
  'id': id,
  'name': name,
  'short_code': name.substring(0, 2).toUpperCase(),
  'colour': '#B7F34A',
  'frozen': false,
  'owner': owner,
  'owner_member': 'm-$id',
  'status': 'enabled',
  'online': true,
  'purse': purse,
  'max_bid': purse,
  'rtm_left': 6,
};

Map<String, dynamic> lot({
  String status = 'open',
  int? price,
  String? leader,
  bool closed = false,
  int next = 20000000,
  String? blocked,
  String? rtmTeam,
  int seconds = 30,
}) => {
  'id': 'lot1',
  'player': 'p1',
  'status': status,
  'base_price': 20000000,
  'price': price,
  'leader': leader,
  'has_leader': leader != null || price != null,
  'next_amount': next,
  'closed': closed,
  'blocked': blocked,
  'rtm_team': rtmTeam,
  'hammer_call': 0,
  'ends_at': closed
      ? null
      : DateTime.now()
            .add(Duration(seconds: seconds))
            .toUtc()
            .toIso8601String(),
  'bids': <Object>[
    if (price != null) {'team': leader, 'amount': price},
  ],
};

/// [as] is 'host', 'owner', 'watcher' or 'waiting'.
Map<String, dynamic> room({
  String as = 'host',
  String status = 'lobby',
  Map<String, dynamic>? openLot,
  List<Map<String, dynamic>>? players,
  List<Map<String, dynamic>>? teams,
  List<Map<String, dynamic>> members = const [],
  List<Map<String, dynamic>> events = const [],
  List<Map<String, dynamic>> plans = const [],
  Map<String, dynamic> change = const {},
  bool paused = false,
}) => {
  'server_now': DateTime.now().toUtc().toIso8601String(),
  'room': {
    'id': 'r1',
    'name': 'Friday Night League',
    'status': status,
    'code': 'CRX7K4QM',
    'paused': paused,
    'locked': false,
    'order_locked': false,
  },
  'me': {
    'auctioneer': as == 'host',
    'role': as == 'host' ? null : (as == 'watcher' ? 'watcher' : 'owner'),
    'status': as == 'host' ? null : (as == 'waiting' ? 'waiting' : 'enabled'),
    'team': as == 'host' ? null : 't1',
    'team_name': as == 'host' ? null : 'Sethi Strikers',
  },
  if (as != 'waiting') ...{
    'rules': {...rules, ...change},
    'teams':
        teams ??
        [
          team('t1', 'Sethi Strikers'),
          team('t2', 'Rao Royals', owner: 'Anita'),
        ],
    'members': members,
    'sets': [
      {'id': 's1', 'name': 'Marquee', 'position': 1},
    ],
    'players':
        players ??
        [
          player(
            'p1',
            'Arjun Verma',
            status: openLot == null ? 'waiting' : 'on_block',
          ),
          player('p2', 'Liam Hart', position: 2, role: 'bowler'),
        ],
    'lot': openLot,
    'events': events,
    'points': <Object>[],
    'plans': plans,
    'shortlist': <Object>[],
    'imports': <Object>[],
  },
};
