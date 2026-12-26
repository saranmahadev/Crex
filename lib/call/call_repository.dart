/// Where the call lives. Screens use this, never Supabase.
library;

import 'call_models.dart';

/// An offer, answer, candidate or restart request from one person.
class Signal {
  const Signal(this.call, this.from, this.kind, this.data);
  final String call, from, kind;
  final Json data;
}

abstract interface class CallRepository {
  /// Set at startup. Without it the app shows no calls.
  static CallRepository? instance;

  /// Runs one of the `call_*` database functions.
  Future<Object?> call(String function, Map<String, Object?> args);

  /// Fires when something about the room's call changed.
  Stream<void> changes(String room);

  /// Signals addressed to [me]. Completes once listening, so none are missed.
  Future<SignalSubscription> signals(String room, String me);
}

abstract interface class SignalSubscription {
  Stream<Signal> get stream;
  Future<void> close();
}
