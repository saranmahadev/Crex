import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../account/profile_screen.dart';
import '../alerts/alerts.dart';
import '../alerts/reminders.dart';
import '../auction/data/auction_repository.dart';
import '../auction/data/models.dart';
import '../auction/screens/common.dart';
import '../auction/screens/entry_screens.dart';
import '../auction/screens/room_screen.dart';
import '../auth/auth_repository.dart';
import '../design/app_colors.dart';
import '../platform/kind.dart';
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

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  List<RoomSummary>? _rooms;
  String? _problem;
  final _banner = AlertBanner();
  late final AlertsCenter _alerts;
  late final StreamSubscription<String> _reminderTaps;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _alerts = AlertsCenter(widget.auctions, onNew: _arrived)..refresh();
    _reminderTaps = Reminders.instance.notifier.opened.listen(_open);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _reminderTaps.cancel();
    _banner.hide();
    _alerts.dispose();
    super.dispose();
  }

  // A start time may have moved while the app was away.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _load();
      _alerts.refresh();
    }
  }

  void _arrived(Alert alert) {
    if (!mounted) return;
    _load();
    _banner.show(context, alert, () {
      if (alert.room case final room?) _open(room);
    });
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
      await _remind();
    } on AuctionError catch (e) {
      if (mounted) setState(() => _problem = e.code);
    }
  }

  Future<void> _remind() => Reminders.instance.sync([
    for (final r in _rooms!)
      // Signing out clears them, so nothing may be set again after it.
      if (widget.auth.currentUser != null &&
          r.status == 'lobby' &&
          (r.auctioneer || r.memberStatus == 'enabled') &&
          r.scheduledAt != null)
        (room: r.id, name: r.name, at: r.scheduledAt!),
  ]);

  /// Asked once, when it first means something.
  Future<void> _askToRemind() async {
    final reminders = Reminders.instance;
    // A computer does not schedule reminders.
    if (isDesktop || await reminders.asked || !mounted) return;
    final allow = await showSheet<bool>(
      context,
      (sheet, _) => [
        Text('Remind you before it starts?', style: display(21)),
        const Text(
          'Crex can remind you 1 hour and 10 minutes before an auction, even when it is closed.',
          style: muted,
        ),
        ActionButton(
          'Allow reminders',
          onPressed: () => Navigator.pop(sheet, true),
        ),
        ActionButton.plain(
          'Not now',
          onPressed: () => Navigator.pop(sheet, false),
        ),
      ],
    );
    await reminders.answer(allow ?? false);
  }

  Future<void> _open(String room) async {
    if (!mounted) return;
    await push(context, RoomScreen(auctions: widget.auctions, roomId: room));
    await _load();
  }

  Future<void> _start(Widget screen) async {
    final room = await push<String>(context, screen);
    if (room == null || !mounted) return;
    await _askToRemind();
    await _open(room);
  }

  Future<void> _openAlerts() async {
    await push<void>(
      context,
      AlertsScreen(center: _alerts, onOpen: (alert) => _open(alert.room!)),
    );
    await _alerts.markRead();
  }

  Future<void> _openProfile() async {
    await push<void>(
      context,
      ProfileScreen(
        auth: widget.auth,
        auctions: widget.auctions,
        rooms: _rooms ?? const [],
      ),
    );
    // Reminders may have been switched on or off.
    if (mounted && _rooms != null) await _remind();
  }

  String _describe(RoomSummary r) {
    if (r.orphaned) return '${r.team ?? 'Your team'} · run by a deleted user';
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
        ListenableBuilder(
          listenable: _alerts,
          builder: (context, _) => IconButton(
            tooltip: 'Alerts',
            color: AppColors.surface,
            onPressed: _openAlerts,
            icon: Badge(
              isLabelVisible: _alerts.unread > 0,
              label: Text('${_alerts.unread}'),
              backgroundColor: AppColors.accent,
              textColor: AppColors.primary,
              child: const Icon(Icons.notifications_outlined),
            ),
          ),
        ),
        Tooltip(
          message: 'Profile and settings',
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: _openProfile,
            child: Avatar(
              initialsOf(widget.user.name),
              size: 44,
              colour: AppColors.accent,
            ),
          ),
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
    ],
  );
}
