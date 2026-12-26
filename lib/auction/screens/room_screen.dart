/// The root of one auction. What it shows follows who is reading and the state.
library;

import '../../account/app_lock.dart';
import '../../call/call_controller.dart';
import '../../call/call_repository.dart';
import '../../call/media.dart';
import '../../call/screens/call_banner.dart';
import '../../call/screens/call_screen.dart';
import '../../feedback/room_cues.dart';

import 'package:material_ui/material_ui.dart';

import '../../design/auction_ui.dart';
import '../data/auction_repository.dart';
import '../data/models.dart';
import '../data/room_controller.dart';
import 'common.dart';
import 'live_host.dart';
import 'live_team.dart';
import 'lobby.dart';
import 'results.dart';

class RoomScreen extends StatefulWidget {
  const RoomScreen({
    super.key,
    required this.auctions,
    required this.roomId,
    this.poll = const Duration(seconds: 15),
  });

  final AuctionRepository auctions;
  final String roomId;
  final Duration? poll;

  @override
  State<RoomScreen> createState() => _RoomScreenState();
}

class _RoomScreenState extends State<RoomScreen> {
  late final RoomController _room = RoomController(
    widget.auctions,
    widget.roomId,
    poll: widget.poll,
  )..start();

  late final RoomCues _cues = RoomCues(_room);

  /// Null where calls are not set up.
  late final CallController? _call = _openCall();

  CallController? _openCall() {
    final repo = CallRepository.instance, engine = MediaEngine.instance;
    if (repo == null || engine == null) return null;
    return CallController(repo, engine, widget.roomId)..start();
  }

  /// What the screens above this one were opened from.
  String? _stage;

  @override
  void initState() {
    super.initState();
    _cues; // Listens from the first load.
  }

  @override
  void dispose() {
    AppLock.instance.inLiveAuction = false;
    CallScreen.dock = null;
    _call?.dispose();
    _cues.dispose();
    _room.dispose();
    super.dispose();
  }

  /// When the reader's access or the auction's state changes, screens opened
  /// on top no longer apply.
  void _follow(Snapshot s) {
    final stage = '${s.auctioneer} ${s.myStatus} ${s.status}';
    if (_stage != null && _stage != stage) {
      final here = ModalRoute.of(context);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && here != null) {
          Navigator.of(context).popUntil((r) => r == here);
        }
      });
    }
    _stage = stage;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _room,
    builder: (context, _) {
      final s = _room.snapshot;
      if (s == null) {
        return AppPage(
          title: 'Auction',
          footer: [
            if (_room.problem != null)
              ActionButton('Try again', onPressed: _room.refresh),
          ],
          children: [
            if (_room.problem == null)
              const Center(child: CircularProgressIndicator())
            else
              Callout.bad('Not loaded', auctionMessage(_room.problem!)),
          ],
        );
      }
      _follow(s);
      AppLock.instance.inLiveAuction = s.admitted && s.status == 'live';
      final call = _call;
      if (!s.admitted) {
        if (call != null && call.joined) {
          WidgetsBinding.instance.addPostFrameCallback((_) => call.leave());
        }
        return _Shut(room: _room, snapshot: s);
      }
      call?.canStart = s.auctioneer;
      CallScreen.dock = s.canBid ? (_) => _BidDock(_room) : null;
      final page = switch (s.status) {
        'cancelled' => AppPage(
          title: s.name,
          children: const [
            EmptyState('!', 'Cancelled', 'This auction was cancelled.'),
          ],
        ),
        'finished' => ResultsScreen(controller: _room),
        'live' =>
          s.auctioneer
              ? ConsoleScreen(controller: _room)
              : TeamLiveScreen(controller: _room),
        _ =>
          s.auctioneer
              ? LobbyScreen(controller: _room)
              : TeamLobbyScreen(controller: _room),
      };
      if (call == null || !const {'lobby', 'live'}.contains(s.status)) {
        return page;
      }
      return CallHost(call: call, child: page);
    },
  );
}

/// The bid button on the call screen.
class _BidDock extends StatefulWidget {
  const _BidDock(this.room);
  final RoomController room;

  @override
  State<_BidDock> createState() => _BidDockState();
}

class _BidDockState extends State<_BidDock> {
  int? _armed;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.room,
    builder: (context, _) {
      final s = widget.room.snapshot;
      final lot = s?.openLot, player = s?.onBlock;
      if (s == null || lot == null || player == null || lot.status != 'open') {
        return const SizedBox.shrink();
      }
      final amount = lot.nextAmount;
      final ends = lot.endsAt;
      final why = s.paused
          ? 'Paused'
          : lot.closed ||
                (ends != null && widget.room.until(ends) == Duration.zero)
          ? 'Time is up'
          : lot.leader == s.myTeam?.id
          ? 'You are leading'
          : lot.blocked != null
          ? 'You cannot bid on this player'
          : null;
      final leader = s.team(lot.leader)?.name;
      return BidBar(
        player: player.name,
        detail:
            why ??
            (_armed == amount
                ? 'Tap again to bid'
                : leader == null
                ? 'No bids yet'
                : '$leader leads'),
        amount: why == null ? amount : null,
        onBid: widget.room.busy || widget.room.problem != null
            ? null
            : () {
                if (s.rules.on('confirm_bid') && _armed != amount) {
                  setState(() => _armed = amount);
                  return;
                }
                setState(() => _armed = null);
                act(context, widget.room, 'place_bid', {
                  'lot': lot.id,
                  'amount': amount,
                });
              },
      );
    },
  );
}

/// Waiting, declined, suspended or removed.
class _Shut extends StatelessWidget {
  const _Shut({required this.room, required this.snapshot});

  final RoomController room;
  final Snapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final (mark, title, message) = switch (snapshot.myStatus) {
      'waiting' => (
        '…',
        'Waiting for the auctioneer',
        'You will get in as soon as the auctioneer enables you.',
      ),
      'declined' => (
        '!',
        'Request declined',
        'The auctioneer did not enable you. Speak to them, then join again with the code.',
      ),
      'suspended' => (
        '!',
        'Access suspended',
        'The auctioneer has paused your access. Your squad and purse are kept.',
      ),
      _ => (
        '!',
        'You were removed',
        'You no longer have access to this auction.',
      ),
    };
    return AppPage(
      title: snapshot.name,
      subtitle: snapshot.myTeamName,
      footer: [
        ActionButton.plain(
          'Back to home',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ],
      children: [
        if (room.problem != null)
          Callout('Connection lost', auctionMessage(room.problem!)),
        EmptyState(mark, title, message),
      ],
    );
  }
}
