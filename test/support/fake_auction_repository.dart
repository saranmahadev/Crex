import 'dart:async';
import 'dart:typed_data';

import 'package:crex/auction/data/auction_repository.dart';

/// Answers from fixed data and records what was asked.
class FakeAuctionRepository implements AuctionRepository {
  FakeAuctionRepository({this.snapshot, this.answers = const {}});

  Map<String, dynamic>? snapshot;
  Map<String, Object?> answers;
  final calls = <(String, Map<String, Object?>)>[];

  /// Refusals by function name.
  final failures = <String, String>{};
  final _changes = StreamController<void>.broadcast();

  /// The arguments of each call to a function, without reads.
  List<Map<String, Object?>> sent(String function) => [
    for (final (f, args) in calls)
      if (f == function) args,
  ];

  void change(Map<String, dynamic> next) {
    snapshot = next;
    _changes.add(null);
  }

  final alerts = StreamController<void>.broadcast();
  final deletedPhotos = <String>[];

  final reacting = StreamController<Reaction>.broadcast();

  @override
  Stream<Reaction> reactions(String room) => reacting.stream;

  @override
  Stream<void> alertChanges() => alerts.stream;

  @override
  Future<void> deletePhotos(String room) async => deletedPhotos.add(room);

  @override
  Future<Object?> call(
    String function, [
    Map<String, Object?> args = const {},
  ]) async {
    calls.add((function, args));
    if (failures[function] case final code?) throw AuctionError(code);
    if (function == 'room_snapshot') return snapshot;
    return answers[function];
  }

  @override
  Stream<void> changes(String room) => _changes.stream;

  @override
  Future<String> uploadPhoto(
    String room,
    Uint8List bytes,
    String extension,
  ) async => 'https://example.com/p.jpg';
}
