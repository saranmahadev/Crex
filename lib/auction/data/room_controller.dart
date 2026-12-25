import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'auction_repository.dart';
import 'models.dart';

/// Holds the latest snapshot of one room and sends changes to the server.
class RoomController extends ChangeNotifier {
  RoomController(
    this.repository,
    this.roomId, {
    this.poll = const Duration(seconds: 15),
  });

  final AuctionRepository repository;
  final String roomId;

  /// Also keeps "online" current and recovers if a notification is lost.
  final Duration? poll;

  Snapshot? snapshot;

  /// Set while the latest refresh failed.
  String? problem;

  /// An action is on its way to the server.
  bool busy = false;

  Duration _ahead = Duration.zero;
  StreamSubscription<void>? _changes;
  Timer? _timer;
  bool _loading = false, _again = false, _disposed = false;

  void start() {
    _changes = repository
        .changes(roomId)
        .listen((_) => refresh(), onError: (_) {});
    if (poll case final every?) {
      _timer = Timer.periodic(every, (_) => refresh());
    }
    refresh();
  }

  Future<void> refresh() async {
    // A change that arrives during a load is fetched straight after it.
    if (_loading) {
      _again = true;
      return;
    }
    _loading = true;
    try {
      do {
        _again = false;
        final result = await repository.call('room_snapshot', {'room': roomId});
        snapshot = Snapshot((result as Map).cast<String, dynamic>());
        _ahead = snapshot!.serverNow.difference(DateTime.now());
        problem = null;
        _notify();
      } while (_again && !_disposed);
    } on AuctionError catch (e) {
      problem = e.code;
      _notify();
    } finally {
      _loading = false;
    }
  }

  /// Time left until a server deadline, by the server's clock.
  Duration until(DateTime deadline) {
    final left = deadline.difference(DateTime.now().add(_ahead));
    return left.isNegative ? Duration.zero : left;
  }

  /// Runs a room function. Returns its result; fails with [AuctionError].
  Future<Object?> send(
    String function, [
    Map<String, Object?> args = const {},
  ]) async {
    if (busy) throw const AuctionError('busy');
    busy = true;
    _notify();
    try {
      return await repository.call(function, {'room': roomId, ...args});
    } finally {
      busy = false;
      _notify();
      unawaited(refresh());
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _changes?.cancel();
    super.dispose();
  }
}
