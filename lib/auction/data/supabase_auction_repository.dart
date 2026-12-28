import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auction_repository.dart';

class SupabaseAuctionRepository implements AuctionRepository {
  SupabaseAuctionRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<Object?> call(
    String function, [
    Map<String, Object?> args = const {},
  ]) async {
    try {
      final result = await _client
          .rpc<Object?>(function, params: args)
          .timeout(const Duration(seconds: 15));
      // join_room returns its refusals so the attempt is recorded.
      if (result case {'error': final String code}) throw AuctionError(code);
      return result;
    } on PostgrestException catch (e) {
      throw AuctionError(errorCode(e.code, e.message));
    } on AuctionError {
      rethrow;
    } on TimeoutException {
      throw const AuctionError(offline);
    } on SocketException {
      throw const AuctionError(offline);
    } catch (e) {
      throw AuctionError(
        '$e'.contains('ClientException') ? offline : 'unknown',
      );
    }
  }

  @override
  Stream<void> changes(String room) {
    late final StreamController<void> controller;
    RealtimeChannel? channel;
    controller = StreamController<void>(
      onListen: () {
        channel = _client
            .channel('room:$room')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'room_pulse',
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'room_id',
                value: room,
              ),
              callback: (_) => controller.add(null),
            )
            .subscribe((status, _) {
              // Anything missed while disconnected is fetched again.
              if (status == RealtimeSubscribeStatus.subscribed) {
                controller.add(null);
              }
            });
      },
      onCancel: () async {
        if (channel case final open?) await _client.removeChannel(open);
      },
    );
    return controller.stream;
  }

  @override
  Stream<Reaction> reactions(String room) {
    late final StreamController<Reaction> controller;
    RealtimeChannel? channel;
    controller = StreamController<Reaction>(
      onListen: () async {
        // A private channel: only people let into the room are sent these.
        await _client.realtime.setAuth(
          _client.auth.currentSession?.accessToken,
        );
        if (controller.isClosed || !controller.hasListener) return;
        channel = _client
            .channel(
              'react:$room',
              opts: const RealtimeChannelConfig(private: true),
            )
            .onBroadcast(
              event: 'react',
              callback: (message) {
                final inner = message['payload'];
                final m = inner is Map ? inner : message;
                final emoji = m['emoji'];
                if (emoji is! String) return;
                controller.add(Reaction(emoji, '${m['name'] ?? ''}'));
              },
            )
            .subscribe();
      },
      onCancel: () async {
        if (channel case final open?) await _client.removeChannel(open);
      },
    );
    return controller.stream;
  }

  @override
  Stream<void> alertChanges() {
    late final StreamController<void> controller;
    RealtimeChannel? channel;
    controller = StreamController<void>(
      onListen: () {
        // Row security sends each person only their own alerts.
        channel = _client
            .channel('alerts')
            .onPostgresChanges(
              event: PostgresChangeEvent.insert,
              schema: 'public',
              table: 'alerts',
              callback: (_) => controller.add(null),
            )
            .subscribe((status, _) {
              if (status == RealtimeSubscribeStatus.subscribed) {
                controller.add(null);
              }
            });
      },
      onCancel: () async {
        if (channel case final open?) await _client.removeChannel(open);
      },
    );
    return controller.stream;
  }

  @override
  Future<void> deletePhotos(String room) async {
    try {
      final bucket = _client.storage.from('player-photos');
      final files = await bucket.list(path: room);
      if (files.isNotEmpty) {
        await bucket.remove([for (final f in files) '$room/${f.name}']);
      }
    } catch (_) {
      throw const AuctionError('unknown');
    }
  }

  @override
  Future<String> uploadPhoto(
    String room,
    Uint8List bytes,
    String extension,
  ) async {
    final path = '$room/${DateTime.now().microsecondsSinceEpoch}.$extension';
    final type = extension == 'jpg' ? 'jpeg' : extension;
    try {
      final bucket = _client.storage.from('player-photos');
      await bucket.uploadBinary(
        path,
        bytes,
        fileOptions: FileOptions(contentType: 'image/$type'),
      );
      return bucket.getPublicUrl(path);
    } catch (_) {
      throw const AuctionError('unknown');
    }
  }
}

/// The server raises its short code as the message; permission failures
/// arrive as SQLSTATE 42501.
String errorCode(String? sqlState, String message) {
  if (sqlState == '42501') return 'not_allowed';
  return RegExp(r'^[a-z0-9_]+$').hasMatch(message) ? message : 'unknown';
}
