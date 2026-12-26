import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../auction/data/auction_repository.dart';
import 'call_repository.dart';

class SupabaseCallRepository implements CallRepository {
  SupabaseCallRepository(this._client, this._auctions);

  final SupabaseClient _client;

  /// Its calls already map database errors.
  final AuctionRepository _auctions;

  static const _private = RealtimeChannelConfig(private: true);

  @override
  Future<Object?> call(String function, Map<String, Object?> args) =>
      _auctions.call(function, args);

  @override
  Stream<void> changes(String room) {
    late final StreamController<void> controller;
    RealtimeChannel? channel;
    controller = StreamController<void>(
      onListen: () async {
        await _client.realtime.setAuth(
          _client.auth.currentSession?.accessToken,
        );
        channel = _client
            .channel('call:$room', opts: _private)
            .onBroadcast(
              event: 'changed',
              callback: (_) => controller.add(null),
            )
            .subscribe((status, _) {
              if (status == RealtimeSubscribeStatus.subscribed) {
                controller.add(null);
              }
            });
      },
      onCancel: () async {
        final c = channel;
        if (c != null) await _client.removeChannel(c);
      },
    );
    return controller.stream;
  }

  @override
  Future<SignalSubscription> signals(String room, String me) async {
    final controller = StreamController<Signal>();
    final ready = Completer<void>();
    await _client.realtime.setAuth(_client.auth.currentSession?.accessToken);
    final channel = _client
        .channel('signal:$room:$me', opts: _private)
        .onBroadcast(
          event: 'signal',
          callback: (message) {
            final inner = message['payload'];
            final m = inner is Map ? inner.cast<String, Object?>() : message;
            final data = m['data'];
            if (data is! Map) return;
            controller.add(
              Signal(
                m['call'] as String? ?? '',
                m['from'] as String? ?? '',
                m['kind'] as String? ?? '',
                data.cast<String, Object?>(),
              ),
            );
          },
        )
        .subscribe((status, error) {
          if (ready.isCompleted) return;
          if (status == RealtimeSubscribeStatus.subscribed) ready.complete();
          if (status == RealtimeSubscribeStatus.channelError) {
            ready.completeError(const AuctionError(offline));
          }
        });
    try {
      await ready.future.timeout(const Duration(seconds: 10));
    } catch (_) {
      await _client.removeChannel(channel);
      throw const AuctionError(offline);
    }
    return _Subscription(controller, () => _client.removeChannel(channel));
  }
}

class _Subscription implements SignalSubscription {
  _Subscription(this._controller, this._remove);
  final StreamController<Signal> _controller;
  final Future<Object?> Function() _remove;

  @override
  Stream<Signal> get stream => _controller.stream;

  @override
  Future<void> close() async {
    await _remove();
    unawaited(_controller.close());
  }
}
