import 'dart:typed_data';

/// Where auction data comes from. Screens use this, never Supabase.
abstract interface class AuctionRepository {
  /// Runs one server function. Fails with [AuctionError].
  Future<Object?> call(String function, [Map<String, Object?> args = const {}]);

  /// Fires whenever something in the room changes.
  Stream<void> changes(String room);

  /// Reactions people in the room send, as they arrive.
  Stream<Reaction> reactions(String room);

  /// Fires whenever one of the reader's alerts is added.
  Stream<void> alertChanges();

  /// Removes a room's player photos, before the room itself goes.
  Future<void> deletePhotos(String room);

  /// Stores a player photo and returns its address.
  Future<String> uploadPhoto(String room, Uint8List bytes, String extension);
}

/// One reaction from someone in the room.
class Reaction {
  const Reaction(this.emoji, this.name);
  final String emoji;
  final String name;
}

/// A refusal or failure, named by a short code.
class AuctionError implements Exception {
  const AuctionError(this.code);
  final String code;

  @override
  String toString() => 'AuctionError($code)';
}

const offline = 'offline';

const _messages = {
  offline: 'No connection. Check your internet and try again.',
  'not_allowed': 'You are not allowed to do that.',
  'bad_code': 'No open auction has this code. Check it with the auctioneer.',
  'rate_limited': 'Too many wrong codes. Wait ten minutes and try again.',
  'room_locked': 'The auctioneer has stopped new people joining.',
  'room_full': 'This auction has all its teams.',
  'room_closed': 'This auction is over.',
  'removed': 'You were removed from this auction.',
  'name_taken': 'Another team has that name.',
  'no_watchers': 'This auction does not allow watchers.',
  'bad_team': 'Choose a team that is ready.',
  'team_has_owner': 'That team already has an owner.',
  'bad_amount': 'Enter a valid amount.',
  'reason_required': 'Give a reason.',
  'below_commitment': 'The team is leading a bid and needs those points.',
  'bad_rules': 'Those settings do not work together. Check the numbers.',
  'player_incomplete': 'Name, role and base price are required.',
  'price_locked': 'The base price is locked while this player has bids.',
  'player_sold': 'Reverse the sale first.',
  'player_on_block': 'This player is on the block now.',
  'player_up': 'Finish the player on the block first.',
  'no_player_up': 'No player is on the block.',
  'stale_lot': 'The auction has moved on.',
  'no_players': 'There are no players waiting.',
  'not_enough_teams': 'Not enough teams are enabled to start.',
  'already_started': 'The auction has already started.',
  'between_players': 'Finish the player on the block, then change this.',
  'before_start_only': 'This can only be changed before the auction starts.',
  'not_live': 'The auction is not running.',
  'order_locked': 'The order is locked. Unlock it first.',
  'too_many_rows': 'A file can hold up to 1,000 players.',
  'retention_off': 'Retention is switched off.',
  'retention_limit': 'This team has no retentions left.',
  'over_purse': 'Not enough points.',
  'reserve': 'The rest of the purse is held to fill the minimum squad.',
  'squad_full': 'The squad is full.',
  'foreign_limit': 'The foreign player limit is reached.',
  'u19_limit': 'The U19 limit is reached.',
  'over_cap': 'That is above the price cap.',
  'frozen': 'The auctioneer has frozen your team.',
  'paused': 'The auction is paused.',
  'time_up': 'Time is up.',
  'leading': 'You already have the highest bid.',
  'stale_price': 'The price moved. Look at the new price and bid again.',
  'no_bids': 'There is no bid to act on.',
  'rtm_pending': 'Wait for the Right to Match decision.',
  'accel_off': 'The accelerated round is switched off.',
  'practising': 'End the practice first.',
  'bad_request': 'That cannot be done now.',
  'bad_step': 'Boost in whole steps of the bid ladder.',
  'reactions_off': 'Reactions are switched off.',
  'reactions_paused': 'The auctioneer has paused your reactions.',
  'too_fast': 'Wait a moment before reacting again.',
  'reauth': 'Enter your password again.',
  'live_auction': 'Finish your live auction first.',
};

String auctionMessage(String code) {
  if (code.startsWith('bad_row_')) {
    return 'Row ${code.substring(8)} of the players sent has a value that does not fit. Nothing was saved.';
  }
  return _messages[code] ?? 'Something went wrong. Try again.';
}
