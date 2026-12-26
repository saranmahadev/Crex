/// The call as the server describes it.
library;

enum CallMode {
  voice('Voice first', 'Only the speaker’s camera. Least data'),
  balanced('Balanced', 'Speaker large, others small'),
  all('All cameras', 'Everyone clear. Most data');

  const CallMode(this.label, this.detail);
  final String label, detail;
}

typedef Json = Map<String, Object?>;

class CallPerson {
  CallPerson(this.json);
  final Json json;
  String get user => json['user'] as String;
  String get name => json['name'] as String? ?? 'Someone';
  bool get host => json['role'] == 'host';
  bool get watcher => json['role'] == 'watcher';
  int get session => (json['session'] as num? ?? 0).toInt();
  bool get mic => json['mic'] as bool? ?? false;
  bool get cam => json['cam'] as bool? ?? false;
  bool get hand => json['hand'] as bool? ?? false;
  bool get saveData => json['save_data'] as bool? ?? false;
  bool get micBlocked => json['mic_blocked'] as bool? ?? false;
  bool get camBlocked => json['cam_blocked'] as bool? ?? false;
  int get mutes => (json['mutes'] as num? ?? 0).toInt();
  int get camOffs => (json['cam_offs'] as num? ?? 0).toInt();
  int get asks => (json['asks'] as num? ?? 0).toInt();
}

class CallState {
  CallState([this.json = const {}]);
  final Json json;
  bool get on => json['on'] as bool? ?? false;
  String get id => json['id'] as String? ?? '';
  CallMode get mode =>
      CallMode.values.asNameMap()[json['mode']] ?? CallMode.voice;
  String? get speaker => json['speaker'] as String?;
  String? get leader => json['leader'] as String?;
  String get me => json['me'] as String? ?? '';
  bool get host => json['role'] == 'host';
  bool get mutedOnJoin => json['muted_on_join'] as bool? ?? true;
  bool get camerasAllowed => json['cameras_allowed'] as bool? ?? true;
  bool get removed => json['removed'] as bool? ?? false;
  String get hostName => json['host_name'] as String? ?? 'The auctioneer';
  DateTime? get startedAt =>
      DateTime.tryParse(json['started_at'] as String? ?? '');
  List<CallPerson> get people => _people('people');
  List<CallPerson> get removedPeople => _people('removed_people');
  List<String> get away => [
    for (final a in json['away'] as List? ?? const []) a as String,
  ];

  CallPerson? person(String? user) =>
      people.where((p) => p.user == user).firstOrNull;
  CallPerson? get mine => person(me);

  List<CallPerson> _people(String key) => [
    for (final p in json[key] as List? ?? const [])
      CallPerson((p as Map).cast<String, Object?>()),
  ];
}
