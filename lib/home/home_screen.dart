import '../feedback/sound_button.dart';

import 'package:material_ui/material_ui.dart';

import '../auction/data/auction_repository.dart';
import '../auction/data/models.dart';
import '../auction/screens/common.dart';
import '../auction/screens/entry_screens.dart';
import '../auction/screens/room_screen.dart';
import '../auth/auth_repository.dart';
import '../design/app_colors.dart';
import '../design/auction_ui.dart';

/// Signed-in home: the reader's auctions and how to start or join one.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.auth,
    required this.auctions,
    required this.user,
  });

  final AuthRepository auth;
  final AuctionRepository auctions;
  final AuthUser user;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<RoomSummary>? _rooms;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final result = await widget.auctions.call('my_rooms');
      if (!mounted) return;
      setState(() {
        _rooms = [
          for (final r in (result as List?) ?? const [])
            RoomSummary((r as Map).cast()),
        ];
        _problem = null;
      });
    } on AuctionError catch (e) {
      if (mounted) setState(() => _problem = e.code);
    }
  }

  Future<void> _open(String room) async {
    await push(context, RoomScreen(auctions: widget.auctions, roomId: room));
    await _load();
  }

  Future<void> _start(Widget screen) async {
    final room = await push<String>(context, screen);
    if (room != null && mounted) await _open(room);
  }

  String _describe(RoomSummary r) {
    final who = r.auctioneer
        ? 'You are the auctioneer'
        : r.role == 'watcher'
        ? 'Watching ${r.team ?? 'a team'}'
        : r.team ?? 'Your team';
    return '$who · ${r.teams} ${r.teams == 1 ? 'team' : 'teams'}';
  }

  Widget _state(RoomSummary r) {
    if (!r.auctioneer && r.memberStatus == 'waiting') {
      return const Tag.warn('Waiting');
    }
    if (!r.auctioneer && r.memberStatus != 'enabled') {
      return const Tag.bad('No access');
    }
    return switch (r.status) {
      'live' => const Tag.on('Live'),
      'finished' => const Tag('Finished'),
      _ => const Tag('Lobby'),
    };
  }

  @override
  Widget build(BuildContext context) => AppPage(
    title: widget.user.name,
    subtitle: widget.user.email,
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SoundButton(),
        Avatar(
          initialsOf(widget.user.name),
          size: 44,
          colour: AppColors.accent,
        ),
      ],
    ),
    body: RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: spaced([
          if (_problem != null) ...[
            Callout.bad('Auctions not loaded', auctionMessage(_problem!)),
            ActionButton.plain('Try again', onPressed: _load),
          ],
          if (_rooms == null && _problem == null)
            const Center(child: CircularProgressIndicator()),
          if (_rooms?.isEmpty ?? false)
            const EmptyState(
              '+',
              'No auctions yet',
              'Create one as auctioneer, or join with a code from a friend.',
            ),
          if (_rooms?.isNotEmpty ?? false) ...[
            const Heading('Your auctions'),
            ListCard([
              for (final r in _rooms!)
                RowItem(
                  title: r.name,
                  subtitle: _describe(r),
                  trailing: _state(r),
                  onTap: () => _open(r.id),
                ),
            ]),
          ],
        ]),
      ),
    ),
    footer: [
      ActionButton(
        'Create an auction',
        onPressed: () => _start(CreateRoomScreen(auctions: widget.auctions)),
      ),
      ActionButton.plain(
        'Join with a code',
        onPressed: () => _start(JoinScreen(auctions: widget.auctions)),
      ),
      ActionButton.danger('Log out', onPressed: widget.auth.signOut),
    ],
  );
}
