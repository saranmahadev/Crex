/// Things that happened to you: the list, the unread count and the banner.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../auction/data/auction_repository.dart';
import '../design/app_colors.dart';
import '../design/auction_ui.dart';
import '../platform/local_store.dart';

class Alert {
  Alert(Map<String, dynamic> json)
    : id = (json['id'] as num).toInt(),
      room = json['room'] as String?,
      kind = json['kind'] as String,
      title = json['title'] as String,
      body = json['body'] as String,
      at = DateTime.parse(json['at'] as String),
      read = json['read'] as bool? ?? false;

  final int id;
  final String? room;
  final String kind, title, body;
  final DateTime at;
  final bool read;

  String get mark => switch (kind) {
    'request' => '+',
    'enabled' => '✓',
    'started' => '▶',
    'finished' => '★',
    _ => '!',
  };

  String age(DateTime now) {
    final d = now.difference(at);
    if (d.inMinutes < 1) return 'now';
    if (d.inHours < 1) return '${d.inMinutes} min';
    if (d.inDays < 1) return '${d.inHours} h';
    return '${d.inDays} d';
  }
}

/// Keeps one person's alerts current while the app is open.
class AlertsCenter extends ChangeNotifier {
  AlertsCenter(this.auctions, {this.onNew}) {
    _changes = auctions.alertChanges().listen((_) => refresh());
  }

  static const bannerKey = 'alert_banner';

  final AuctionRepository auctions;

  /// Called with the newest of the alerts that arrive while the app is open.
  final void Function(Alert)? onNew;

  late final StreamSubscription<void> _changes;
  List<Alert> items = const [];
  int? _seen;
  bool _gone = false;

  int get unread => items.where((a) => !a.read).length;

  Future<void> refresh() async {
    try {
      final result = await auctions.call('my_alerts');
      if (_gone) return;
      items = [
        for (final a in (result as List?) ?? const []) Alert((a as Map).cast()),
      ];
    } on AuctionError {
      return; // The last list stands.
    }
    final newest = items.isEmpty ? 0 : items.first.id;
    final arrived = _seen != null && newest > _seen!;
    _seen = newest;
    notifyListeners();
    if (arrived && await LocalStore.instance.read(bannerKey) != '0') {
      if (!_gone) onNew?.call(items.first);
    }
  }

  Future<void> markRead() async {
    if (unread == 0) return;
    try {
      await auctions.call('mark_alerts_read', {'upto': items.first.id});
    } on AuctionError {
      return;
    }
    await refresh();
  }

  @override
  void dispose() {
    _gone = true;
    _changes.cancel();
    super.dispose();
  }
}

class AlertsScreen extends StatelessWidget {
  const AlertsScreen({super.key, required this.center, required this.onOpen});

  final AlertsCenter center;
  final void Function(Alert) onOpen;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: center,
    builder: (context, _) {
      final now = DateTime.now();
      return AppPage(
        title: 'Alerts',
        subtitle: center.unread == 0 ? null : '${center.unread} new',
        footer: [
          if (center.unread > 0)
            ActionButton.plain('Mark all as read', onPressed: center.markRead),
        ],
        children: [
          if (center.items.isEmpty)
            const EmptyState(
              '0',
              'Nothing yet',
              'Join requests, approvals and results show up here.',
            )
          else
            ListCard([
              for (final a in center.items)
                RowItem(
                  lead: Avatar(
                    a.mark,
                    colour: a.read ? AppColors.background : AppColors.accent,
                  ),
                  title: a.title,
                  subtitle: a.body,
                  trailing: Text(
                    a.read ? a.age(now) : '${a.age(now)} •',
                    style: muted.copyWith(fontSize: 12),
                  ),
                  onTap: a.room == null ? null : () => onOpen(a),
                ),
            ]),
        ],
      );
    },
  );
}

/// Drops in over whatever screen is showing, and leaves by itself.
class AlertBanner {
  OverlayEntry? _entry;
  Timer? _timer;

  void show(BuildContext context, Alert alert, VoidCallback onTap) {
    hide();
    final entry = OverlayEntry(
      builder: (context) => Positioned(
        left: 12,
        right: 12,
        top: MediaQuery.paddingOf(context).top + 8,
        child: Semantics(
          liveRegion: true,
          child: Material(
            color: AppColors.surface,
            elevation: 8,
            borderRadius: BorderRadius.circular(18),
            child: RowItem(
              lead: Avatar(alert.mark, colour: AppColors.accent),
              title: alert.title,
              subtitle: '${alert.body} · tap to open',
              onTap: () {
                hide();
                onTap();
              },
            ),
          ),
        ),
      ),
    );
    _entry = entry;
    Overlay.of(context, rootOverlay: true).insert(entry);
    _timer = Timer(const Duration(seconds: 5), hide);
  }

  void hide() {
    _timer?.cancel();
    _entry?.remove();
    _entry?.dispose();
    _entry = null;
  }
}
