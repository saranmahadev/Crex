/// Sending and showing the Crex reactions.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../design/app_colors.dart';
import '../../design/auction_ui.dart';
import '../../feedback/cues.dart';
import '../data/auction_repository.dart';
import '../data/models.dart';
import '../data/room_controller.dart';
import '../reaction_list.dart';
import 'common.dart';

/// Whether the reader may send a reaction now.
bool mayReact(Snapshot s) {
  if (!s.reactionsOn) return false;
  if (s.auctioneer) return true;
  if (s.watcher) return s.watcherReactions;
  return !(s.myTeam?.quiet ?? false);
}

String _name(String id) =>
    reactionList.where((r) => r.$1 == id).firstOrNull?.$2 ?? id;

Widget _face(String id, double size) => Image.asset(
  reactionAsset(id),
  width: size,
  height: size,
  semanticLabel: _name(id),
  errorBuilder: (_, _, _) => SizedBox.square(dimension: size),
);

/// The button that opens the tray. Nothing when the reader may not react.
class ReactButton extends StatelessWidget {
  const ReactButton({super.key, required this.controller, this.size = 56});

  final RoomController controller;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (!mayReact(controller.snapshot!)) return const SizedBox.shrink();
    return SquareButton(
      label: 'Send a reaction',
      size: size,
      onPressed: () => showReactions(context, controller),
      child: _face('laugh', size * .6),
    );
  }
}

/// The last few reactions sent from this phone, newest first.
final _recent = <String>[];

Future<void> showReactions(BuildContext context, RoomController c) async {
  const groups = {
    'Faces': 'Faces',
    'Banter': 'Banter',
    'Auction': 'Auction',
    'Cricket': 'Cricket',
  };
  var group = 'Faces';
  final chosen = await showSheet<String>(context, (sheet, setState) {
    Widget cell(String id, {bool named = true}) => InkWell(
      onTap: () => Navigator.pop(sheet, id),
      borderRadius: BorderRadius.circular(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _face(id, named ? 52 : 40),
          if (named)
            Text(
              _name(id),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: muted.copyWith(fontSize: 11),
            ),
        ],
      ),
    );
    return [
      Row(
        children: [
          Expanded(child: Text('React', style: display(20))),
          const Text('The room sees it', style: muted),
        ],
      ),
      if (_recent.isNotEmpty)
        Row(
          spacing: 10,
          children: [for (final id in _recent) cell(id, named: false)],
        ),
      Segments(
        options: groups,
        value: group,
        onChanged: (g) => setState(() => group = g),
      ),
      SizedBox(
        height: 240,
        child: GridView.count(
          crossAxisCount: 4,
          childAspectRatio: .95,
          children: [
            for (final (id, _, g) in reactionList)
              if (g == group) cell(id),
          ],
        ),
      ),
    ];
  });
  if (chosen == null || !context.mounted) return;
  _recent
    ..remove(chosen)
    ..insert(0, chosen);
  if (_recent.length > 5) _recent.removeLast();
  try {
    // Not through the controller: a reaction must never hold up a bid.
    await c.repository.call('react', {'room': c.roomId, 'emoji': chosen});
  } on AuctionError catch (e) {
    if (context.mounted) toast(context, auctionMessage(e.code));
  }
}

/// Floats incoming reactions over the live screen without taking touches.
class ReactionLayer extends StatefulWidget {
  const ReactionLayer({
    super.key,
    required this.controller,
    required this.child,
  });

  final RoomController controller;
  final Widget child;

  @override
  State<ReactionLayer> createState() => _ReactionLayerState();
}

class _ReactionLayerState extends State<ReactionLayer> {
  static const _most = 6;

  StreamSubscription<Reaction>? _sub;
  final _shown = <(int, Reaction, Timer)>[];
  int _count = 0;

  @override
  void initState() {
    super.initState();
    _sub = widget.controller.repository
        .reactions(widget.controller.roomId)
        .listen(_add, onError: (_) {});
  }

  void _add(Reaction r) {
    if (!mounted || !(widget.controller.snapshot?.reactionsOn ?? false)) return;
    final id = _count++;
    setState(() {
      _shown.add((
        id,
        r,
        Timer(const Duration(seconds: 3), () {
          if (mounted) setState(() => _shown.removeWhere((e) => e.$1 == id));
        }),
      ));
      if (_shown.length > _most) _shown.removeAt(0).$3.cancel();
    });
    if (widget.controller.snapshot!.reactionSounds) {
      Cues.instance.play(Cue.react);
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    for (final e in _shown) {
      e.$3.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      widget.child,
      for (final (id, r, _) in _shown)
        Positioned(
          key: ValueKey(id),
          // Spread across the right half, above the buttons.
          right: 12.0 + (id % 3) * 68,
          bottom: 190.0 + (id % 4) * 56,
          child: IgnorePointer(
            // Above the page, so it needs its own theme text style.
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _face(r.emoji, 56),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: const ShapeDecoration(
                      color: AppColors.primary,
                      shape: StadiumBorder(),
                    ),
                    child: Text(
                      r.name,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.surface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
    ],
  );
}

/// The auctioneer's switches.
class ReactionSettingsScreen extends StatelessWidget {
  const ReactionSettingsScreen({super.key, required this.controller});

  final RoomController controller;

  @override
  Widget build(BuildContext context) => RoomView(
    controller,
    builder: (context, s) {
      Widget toggle(
        String title,
        bool value,
        ValueChanged<bool>? change, [
        String? help,
      ]) => SwitchListTile(
        title: Text(title),
        subtitle: help == null ? null : Text(help, style: muted),
        value: value,
        onChanged: change,
      );
      void save({bool? on, bool? watchers, bool? sounds}) =>
          act(context, controller, 'set_reactions', {
            'reactions': on ?? s.reactionsOn,
            'watchers': watchers ?? s.watcherReactions,
            'sounds': sounds ?? s.reactionSounds,
          });
      return AppPage(
        title: 'Reactions',
        subtitle: 'You decide who can react',
        children: [
          CardBox(
            padding: 0,
            child: Column(
              children: [
                toggle(
                  'Reactions in this auction',
                  s.reactionsOn,
                  (v) => save(on: v),
                ),
                toggle(
                  'Watchers can react',
                  s.watcherReactions,
                  s.reactionsOn ? (v) => save(watchers: v) : null,
                ),
                toggle(
                  'Reaction sounds',
                  s.reactionSounds,
                  s.reactionsOn ? (v) => save(sounds: v) : null,
                  'Off keeps the room quiet.',
                ),
              ],
            ),
          ),
          if (s.teams.isNotEmpty) ...[
            const Heading('Teams'),
            CardBox(
              padding: 0,
              child: Column(
                children: [
                  for (final t in s.teams)
                    toggle(
                      t.name,
                      !t.quiet,
                      s.reactionsOn
                          ? (v) => act(context, controller, 'quiet_team', {
                              'team': t.id,
                              'quiet': !v,
                            })
                          : null,
                      t.quiet ? 'Paused by you' : null,
                    ),
                ],
              ),
            ),
          ],
          const Text(
            'Each phone can send one reaction every 3 seconds.',
            style: muted,
          ),
        ],
      );
    },
  );
}
