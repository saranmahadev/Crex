/// One phone's part in a room's call: who to connect to, what to send them and
/// what the auctioneer has asked.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../auction/data/auction_repository.dart';
import '../platform/device.dart';
import 'call_models.dart';
import 'call_repository.dart';
import 'media.dart';
import 'policy.dart';

/// Why this phone is no longer on the call.
enum CallExit { left, ended, removed, dropped }

/// The connection to one other person.
class Peer {
  Peer(this.user, this.session);
  final String user;
  final int session;
  PeerLink? link;
  LinkState state = LinkState.connecting;
  final grader = NetworkGrader();
  LinkStats stats = const LinkStats();
  VideoParams? sending;

  /// Candidates that arrived before the offer or answer.
  final early = <Map<String, Object?>>[];
  bool described = false;
  int restarts = 0;
  Timer? retry;

  /// Signals and changes for one connection happen one at a time.
  Future<void> _queue = Future.value();
  Future<void> serially(Future<void> Function() work) =>
      _queue = _queue.then((_) => work()).catchError((Object e) {
        debugPrint('call connection: $e');
      });

  bool get unreachable => state == LinkState.failed && restarts >= 2;
}

class CallController extends ChangeNotifier {
  CallController(
    this.repo,
    this.engine,
    this.room, {
    this.me = '',
    this.beat = const Duration(seconds: 5),
    this.listening = const Duration(milliseconds: 200),
    this.now = DateTime.now,
  });

  /// The reader is this room's auctioneer; the server checks it too.
  bool canStart = false;

  final CallRepository repo;
  final MediaEngine engine;
  final String room;

  /// The reader's user id; the server's answer confirms it.
  String me;
  final Duration? beat, listening;
  final DateTime Function() now;

  CallState state = CallState();
  bool joined = false, joining = false;
  bool micOn = false, camOn = false, hand = false, saveData = false;
  bool speakerphone = true;
  String? problem;
  CallExit? exit;

  /// Raised when the auctioneer asks this person to speak.
  int asked = 0;

  LocalMedia? local;
  final peers = <String, Peer>{};
  final meter = DataMeter();
  DateTime? joinedAt;
  Duration cameraTime = Duration.zero;
  DateTime? _cameraSince;
  int lowered = 0;

  int _session = 0;
  String _call = '';
  int _mutes = 0, _camOffs = 0, _asks = 0;
  SignalSubscription? _signals;
  StreamSubscription<Signal>? _incoming;
  StreamSubscription<void>? _changes;
  Timer? _beat, _listen;
  final _picker = SpeakerPicker();
  bool _refreshing = false, _again = false, _disposed = false;
  Future<void>? _refresh;
  int _ticks = 0;

  bool get listenOnly => joined && local == null;
  String? get speaker => state.speaker;

  void start() {
    _changes = repo.changes(room).listen((_) => refresh());
    final every = beat;
    if (every != null) _beat = Timer.periodic(every, (_) => tick());
    unawaited(refresh());
  }

  Future<Object?> _rpc(
    String function, [
    Map<String, Object?> args = const {},
  ]) => repo.call(function, {'room': room, ...args});

  Future<bool> run(
    String function, [
    Map<String, Object?> args = const {},
  ]) async {
    try {
      await _rpc(function, args);
      problem = null;
      await refresh();
      return true;
    } on AuctionError catch (e) {
      problem = e.code;
      _notify();
      return false;
    }
  }

  Future<void> refresh() {
    if (_refreshing) {
      _again = true;
      return _refresh!;
    }
    _refreshing = true;
    return _refresh = () async {
      try {
        do {
          _again = false;
          final json = await _rpc('call_state');
          if (_disposed) return;
          state = CallState((json! as Map).cast<String, Object?>());
          if (state.me.isNotEmpty) me = state.me;
          problem = null;
          await _follow();
          _notify();
        } while (_again);
      } on AuctionError catch (e) {
        problem = e.code;
        _notify();
      } finally {
        _refreshing = false;
      }
    }();
  }

  /// Every few seconds: tell the server we are here and look again.
  Future<void> tick() async {
    if (joined) {
      try {
        await _rpc('call_beat', {
          'mic': micOn,
          'cam': camOn,
          'hand': hand,
          'save_data': saveData,
        });
      } on AuctionError catch (e) {
        if (e.code == 'call_over') return refresh();
        problem = e.code;
      }
      await measure();
    }
    // Those not on the call hear of changes, and check less often.
    if (joined || _ticks++ % 3 == 0) await refresh();
  }

  /// Opens the microphone for the check before joining.
  Future<void> prepare() async {
    if (joined) return;
    local ??= await engine.open();
    _notify();
  }

  Future<void> unprepare() async {
    if (joined || joining) return;
    final media = local;
    local = null;
    await media?.dispose();
  }

  Future<bool> join({required bool mic, required bool camera}) async {
    if (joined || joining) return joined;
    joining = true;
    exit = null;
    _notify();
    try {
      local ??= await engine.open();
      micOn = mic && local != null;
      camOn = camera && local != null && state.camerasAllowed;
      local?.micOn = micOn;
      if (camOn) await local?.setCamera(true);
      camOn = local?.hasCamera ?? false;
      // Listening before joining, so no offer can be missed.
      _signals = await repo.signals(room, me);
      _incoming = _signals!.stream.listen(_receive);
      _session = (await _rpc('call_join', {'mic': micOn, 'cam': camOn}) as num)
          .toInt();
      await Device.instance.callService(true, camera: camOn);
      await engine.speaker(speakerphone);
      joined = true;
      joinedAt = now();
      _call = '';
      problem = null;
      final every = listening;
      if (every != null) _listen = Timer.periodic(every, (_) => hear());
      await refresh();
      return true;
    } on AuctionError catch (e) {
      problem = e.code;
      await _release();
      return false;
    } finally {
      joining = false;
      _notify();
    }
  }

  Future<void> leave([CallExit why = CallExit.left]) async {
    if (!joined) return;
    exit = why;
    if (why == CallExit.left) {
      try {
        await _rpc('call_leave');
      } on AuctionError {
        // The server drops a silent phone anyway.
      }
    }
    await _release();
    _notify();
  }

  Future<void> _release() async {
    joined = false;
    _trackCamera(false);
    _listen?.cancel();
    final incoming = _incoming, signals = _signals, media = local;
    _incoming = null;
    _signals = null;
    local = null;
    final closing = peers.values.toList();
    peers.clear();
    unawaited(incoming?.cancel());
    await signals?.close();
    for (final peer in closing) {
      await _close(peer);
    }
    await media?.dispose();
    micOn = camOn = hand = false;
    await Device.instance.callService(false);
  }

  Future<void> _close(Peer peer) async {
    peer.retry?.cancel();
    await peer.link?.close();
  }

  /// Brings the phone in line with the latest state.
  Future<void> _follow() async {
    if (!joined) return;
    if (!state.on) return leave(CallExit.ended);
    if (state.removed) return leave(CallExit.removed);
    final mine = state.mine;
    if (mine == null || mine.session != _session) {
      return leave(CallExit.dropped);
    }

    // What the auctioneer asked since last time.
    if (_call != state.id) {
      _call = state.id;
      _mutes = mine.mutes;
      _camOffs = mine.camOffs;
      _asks = mine.asks;
      if (state.mutedOnJoin && !state.host && micOn) await setMic(false);
    }
    if (mine.mutes != _mutes || mine.micBlocked) {
      _mutes = mine.mutes;
      if (micOn) await setMic(false);
    }
    if (mine.camOffs != _camOffs || mine.camBlocked || !state.camerasAllowed) {
      _camOffs = mine.camOffs;
      if (camOn) await setCamera(false);
    }
    if (mine.asks != _asks) {
      _asks = mine.asks;
      asked++;
    }
    if (!mine.hand && hand && mine.asks == _asks) hand = false;

    final wanted = {
      for (final p in state.people)
        if (p.user != me) p.user: p,
    };
    for (final user in peers.keys.toList()) {
      if (wanted[user]?.session != peers[user]!.session) {
        await _close(peers.remove(user)!);
      }
    }
    for (final p in wanted.values) {
      if (!peers.containsKey(p.user)) await _meet(p);
    }
    // A blocked person is not played, whatever their phone sends.
    for (final peer in peers.values) {
      peer.link?.playAudio = !(wanted[peer.user]?.micBlocked ?? false);
      await _send(peer);
    }
  }

  /// The smaller id makes the offer, so two never cross.
  bool _offers(String other) => me.compareTo(other) < 0;

  Future<void> _meet(CallPerson person) async {
    final peer = peers[person.user] = Peer(person.user, person.session);
    await peer.serially(() async {
      final link = await engine.connect(
        local,
        onCandidate: (c) => _signal(peer, 'ice', {'candidate': c}),
        onState: (s) => _linkState(peer, s),
        onVideo: _notify,
      );
      if (peers[peer.user] != peer) return link.close();
      peer.link = link;
      if (_offers(peer.user)) {
        await _signal(peer, 'offer', {'sdp': await link.offer()});
      }
    });
  }

  Future<void> _signal(
    Peer peer,
    String kind,
    Map<String, Object?> data,
  ) async {
    if (!joined || peers[peer.user] != peer) return;
    try {
      await _rpc('call_signal', {
        'recipient': peer.user,
        'kind': kind,
        // Both sessions, so a late signal cannot touch a newer connection.
        'data': {...data, 'from_session': _session, 'to_session': peer.session},
      });
    } on AuctionError catch (e) {
      debugPrint('signal not sent: ${e.code}');
    }
  }

  Future<void> _receive(Signal s) async {
    if (!joined || s.call != state.id && _call.isNotEmpty) return;
    final theirs = (s.data['from_session'] as num?)?.toInt();
    if ((s.data['to_session'] as num?)?.toInt() != _session) return;
    // They may have joined since we last looked.
    if (peers[s.from]?.session != theirs) await refresh();
    final peer = peers[s.from];
    if (peer == null || peer.session != theirs) return;
    await peer.serially(() async {
      final link = peer.link;
      if (link == null) return;
      final sdp = s.data['sdp'] as String?;
      switch (s.kind) {
        case 'offer' when !_offers(s.from) && sdp != null:
          final answer = await link.answer(sdp);
          await _described(peer);
          await _signal(peer, 'answer', {'sdp': answer});
        case 'answer' when _offers(s.from) && sdp != null:
          await link.acceptAnswer(sdp);
          await _described(peer);
        case 'ice':
          final c = (s.data['candidate'] as Map?)?.cast<String, Object?>();
          if (c == null) return;
          if (peer.described) {
            await link.addCandidate(c);
          } else {
            peer.early.add(c);
          }
        case 'restart' when _offers(s.from):
          await _signal(peer, 'offer', {
            'sdp': await link.offer(restart: true),
          });
      }
    });
  }

  Future<void> _described(Peer peer) async {
    peer.described = true;
    for (final c in peer.early) {
      await peer.link?.addCandidate(c);
    }
    peer.early.clear();
  }

  void _linkState(Peer peer, LinkState s) {
    if (peers[peer.user] != peer) return;
    peer.state = s;
    peer.retry?.cancel();
    if (s == LinkState.connected) peer.restarts = 0;
    if (s == LinkState.failed || s == LinkState.disconnected) {
      // A short break often heals itself.
      peer.retry = Timer(
        Duration(seconds: s == LinkState.failed ? 1 : 5),
        () => restart(peer),
      );
    }
    _notify();
  }

  /// A new attempt at a direct route. There is no relay to fall back on.
  Future<void> restart(Peer peer, {bool asked = false}) async {
    if (peers[peer.user] != peer) return;
    if (!asked && peer.restarts >= 2) return _notify();
    peer.restarts++;
    if (_offers(peer.user)) {
      await peer.serially(() async {
        final link = peer.link;
        if (link == null) return;
        await _signal(peer, 'offer', {'sdp': await link.offer(restart: true)});
      });
    } else {
      await _signal(peer, 'restart', const {});
    }
    _notify();
  }

  Future<void> retryAll() async {
    for (final peer in peers.values.toList()) {
      if (peer.state != LinkState.connected) await restart(peer, asked: true);
    }
  }

  /// What to send this person right now.
  Future<void> _send(Peer peer) async {
    final them = state.person(peer.user);
    final video = !camOn
        ? VideoParams.off
        : videoFor(
            mode: state.mode,
            speaking: state.speaker == me,
            recipientSavesData: them?.saveData ?? false,
            network: peer.grader.level,
          );
    if (peer.sending?.toString() == video.toString()) return;
    peer.sending = video;
    await peer.link?.setVideo(video);
  }

  /// Sound levels, read only by the phone that picks the speaker.
  Future<void> hear() async {
    if (!joined || state.leader != me || peers.isEmpty) return;
    final levels = <String, double>{};
    for (final peer in peers.values.toList()) {
      final s = await peer.link?.stats();
      if (s == null) continue;
      levels[peer.user] = (state.person(peer.user)?.mic ?? false)
          ? s.remoteLevel
          : 0;
      if (s.localLevel != null) levels[me] = micOn ? s.localLevel! : 0;
    }
    final next = _picker.add(levels, now());
    if (next != null) await run('call_speaker', {'who': next});
  }

  /// Data used and network quality, from each connection's own counters.
  Future<void> measure() async {
    for (final peer in peers.values.toList()) {
      final s = await peer.link?.stats();
      if (s == null || peers[peer.user] != peer) continue;
      peer.stats = s;
      meter.add('${peer.user}:${peer.session}', s.bytesSent, s.bytesReceived);
      if (peer.state != LinkState.connected) continue;
      final before = peer.grader.level;
      final after = peer.grader.add(
        gradeSample(
          loss: s.loss,
          rttMs: s.rttMs,
          availableBitrate: s.availableBitrate,
        ),
      );
      if (after.index > before.index) lowered++;
      await _send(peer);
    }
    _notify();
  }

  /// The worst connection's state, for the warning.
  bool get weak =>
      peers.values.any((p) => p.grader.level.index >= Network.poor.index);

  Future<void> setMic(bool on) async {
    final blocked = state.mine?.micBlocked ?? false;
    micOn = on && local != null && !blocked;
    local?.micOn = micOn;
    _notify();
    await _report();
  }

  Future<void> setCamera(bool on) async {
    final allowed = state.camerasAllowed && !(state.mine?.camBlocked ?? false);
    await local?.setCamera(on && allowed);
    camOn = local?.hasCamera ?? false;
    _trackCamera(camOn);
    if (joined) await Device.instance.callService(true, camera: camOn);
    for (final peer in peers.values) {
      peer.sending = null;
      await _send(peer);
    }
    _notify();
    await _report();
  }

  Future<void> setHand(bool up) async {
    hand = up;
    _notify();
    await _report();
  }

  Future<void> setSaveData(bool on) async {
    saveData = on;
    _notify();
    await _report();
  }

  Future<void> setSpeakerphone(bool on) async {
    speakerphone = on;
    await engine.speaker(on);
    _notify();
  }

  Future<void> _report() async {
    if (!joined) return;
    try {
      await _rpc('call_beat', {
        'mic': micOn,
        'cam': camOn,
        'hand': hand,
        'save_data': saveData,
      });
    } on AuctionError catch (e) {
      problem = e.code;
    }
  }

  void _trackCamera(bool on) {
    final since = _cameraSince;
    if (since != null) cameraTime += now().difference(since);
    _cameraSince = on ? now() : null;
  }

  Duration get cameraOn =>
      cameraTime +
      (_cameraSince == null ? Duration.zero : now().difference(_cameraSince!));

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _beat?.cancel();
    _listen?.cancel();
    unawaited(_changes?.cancel());
    // Leaving the auction leaves the call.
    if (joined) {
      unawaited(_rpc('call_leave').then((_) {}, onError: (Object _) {}));
      unawaited(_release());
    }
    super.dispose();
  }
}
