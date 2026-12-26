/// A call server, camera and connections that exist only in memory.
library;

import 'dart:async';

import 'package:crex/auction/data/auction_repository.dart';
import 'package:crex/call/call_models.dart';
import 'package:crex/call/call_repository.dart';
import 'package:crex/call/media.dart';
import 'package:crex/call/policy.dart';
import 'package:flutter/widgets.dart';

Map<String, Object?> person(
  String user,
  String name, {
  String role = 'owner',
  int session = 1,
  bool mic = false,
  bool cam = false,
  Map<String, Object?> more = const {},
}) => {
  'user': user,
  'name': name,
  'role': role,
  'session': session,
  'mic': mic,
  'cam': cam,
  ...more,
};

class FakeCallRepository implements CallRepository {
  FakeCallRepository({this.me = 'a', this.role = 'owner'});

  final String me, role;
  bool on = false;
  String mode = 'voice';
  String? speaker, leader;
  bool mutedOnJoin = true, camerasAllowed = true, removed = false;
  final people = <Map<String, Object?>>[];
  final calls = <(String, Map<String, Object?>)>[];
  final failures = <String, String>{};
  final changed = StreamController<void>.broadcast();
  final incoming = StreamController<Signal>.broadcast();
  int mySession = 7;

  Map<String, Object?> get mine => people.firstWhere((p) => p['user'] == me);

  List<String> get names => [for (final c in calls) c.$1];

  List<Map<String, Object?>> sent(String kind) => [
    for (final c in calls)
      if (c.$1 == 'call_signal' && c.$2['kind'] == kind) c.$2,
  ];

  @override
  Future<Object?> call(String function, Map<String, Object?> args) async {
    final failure = failures[function];
    if (failure != null) throw AuctionError(failure);
    calls.add((function, args));
    switch (function) {
      case 'call_start':
        on = true;
        mode = args['mode']! as String;
      case 'call_end':
        on = false;
      case 'call_join':
        people.add(
          person(
            me,
            'Me',
            role: role,
            session: mySession,
            mic: args['mic']! as bool,
            cam: args['cam']! as bool,
          ),
        );
        return mySession;
      case 'call_leave':
        people.removeWhere((p) => p['user'] == me);
      case 'call_beat':
        for (final p in people.where((p) => p['user'] == me)) {
          p['mic'] = args['mic'];
          p['cam'] = args['cam'];
          p['hand'] = args['hand'];
        }
      case 'call_state':
        return {
          'on': on,
          if (on) ...{
            'id': 'call-1',
            'mode': mode,
            'speaker': speaker,
            'leader': leader,
            'me': me,
            'role': role,
            'muted_on_join': mutedOnJoin,
            'cameras_allowed': camerasAllowed,
            'removed': removed,
            'host_name': 'Priya',
            'people': [for (final p in people) Map.of(p)],
          },
        };
    }
    return null;
  }

  @override
  Stream<void> changes(String room) => changed.stream;

  @override
  Future<SignalSubscription> signals(String room, String me) async =>
      _Signals(incoming.stream);

  /// A signal from [from], in their session, to mine.
  void deliver(
    String from,
    String kind,
    Map<String, Object?> data, {
    int theirSession = 1,
    int? to,
  }) => incoming.add(
    Signal('call-1', from, kind, {
      ...data,
      'from_session': theirSession,
      'to_session': to ?? mySession,
    }),
  );
}

class _Signals implements SignalSubscription {
  _Signals(this.stream);

  @override
  final Stream<Signal> stream;

  @override
  Future<void> close() async {}
}

class FakeMedia implements LocalMedia {
  bool mic = true, camera = false, disposed = false;
  int flips = 0;

  @override
  bool get hasMic => true;

  @override
  bool get hasCamera => camera;

  @override
  set micOn(bool on) => mic = on;

  @override
  Future<void> setCamera(bool on) async => camera = on;

  @override
  Future<void> flipCamera() async => flips++;

  @override
  Widget? preview({bool mirror = true}) => null;

  @override
  Future<void> dispose() async => disposed = true;
}

class FakeLink implements PeerLink {
  FakeLink(this.onCandidate, this.onState);

  final void Function(Map<String, Object?>) onCandidate;
  final void Function(LinkState) onState;
  final candidates = <Map<String, Object?>>[];
  final videos = <String>[];
  int offers = 0, restarts = 0;
  bool described = false, closed = false, plays = true;
  LinkStats next = const LinkStats();

  @override
  Future<String> offer({bool restart = false}) async {
    offers++;
    if (restart) restarts++;
    return 'offer';
  }

  @override
  Future<String> answer(String offer) async {
    described = true;
    return 'answer';
  }

  @override
  Future<void> acceptAnswer(String answer) async => described = true;

  @override
  Future<void> addCandidate(Map<String, Object?> candidate) async {
    if (!described) throw StateError('candidate before description');
    candidates.add(candidate);
  }

  @override
  Future<void> setVideo(VideoParams video) async => videos.add('$video');

  @override
  set playAudio(bool play) => plays = play;

  @override
  Widget? video() => null;

  @override
  Future<LinkStats> stats() async => next;

  @override
  Future<void> close() async => closed = true;
}

class FakeEngine implements MediaEngine {
  bool refuseMic = false, loud = true;
  FakeMedia? media;
  final links = <FakeLink>[];

  @override
  Future<LocalMedia?> open() async => refuseMic ? null : media = FakeMedia();

  @override
  Future<PeerLink> connect(
    LocalMedia? local, {
    required void Function(Map<String, Object?>) onCandidate,
    required void Function(LinkState) onState,
    required VoidCallback onVideo,
  }) async {
    final link = FakeLink(onCandidate, onState);
    links.add(link);
    return link;
  }

  @override
  Future<void> speaker(bool on) async => loud = on;
}

CallState stateOf(Map<String, Object?> json) => CallState(json);
