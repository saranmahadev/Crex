/// The player pool: browsing for everyone, managing for the auctioneer.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../design/app_colors.dart';
import '../../design/auction_ui.dart';
import '../../design/widgets.dart';
import '../data/auction_repository.dart';
import '../data/models.dart';
import '../data/room_controller.dart';
import '../money.dart';
import '../sheet/player_sheet.dart';
import 'common.dart';
import 'import.dart';
import 'live_host.dart';
import 'results.dart';

/// Filters by name, role, flag, set and status.
List<Player> filterPlayers(Snapshot s, String query, String filter) {
  final q = query.trim().toLowerCase();
  return s.players.where((p) {
    final matches =
        q.isEmpty ||
        [
          p.name,
          p.roleName,
          s.set(p.set)?.name ?? '',
          p.previousTeam ?? '',
        ].any((v) => v.toLowerCase().contains(q));
    final kept = switch (filter) {
      'all' => true,
      'starred' => s.plans[p.id]?.starred ?? false,
      'marquee' => p.marquee,
      'foreign' => p.overseas,
      'u19' => p.u19,
      _ => p.status == filter,
    };
    return matches && kept;
  }).toList();
}

const statusNames = {
  'waiting': 'Waiting',
  'on_block': 'On block',
  'held': 'Held',
  'sold': 'Sold',
  'unsold': 'Unsold',
  'withdrawn': 'Withdrawn',
};

Widget statusTag(Player p) => switch (p.status) {
  'on_block' => const Tag.on('On block'),
  'held' => const Tag.warn('Held'),
  _ => Tag(statusNames[p.status] ?? p.status),
};

/// Search and filter above a list of players.
class PlayerList extends StatefulWidget {
  const PlayerList({
    super.key,
    required this.snapshot,
    required this.row,
    this.header = const [],
  });

  final Snapshot snapshot;
  final Widget Function(Player) row;
  final List<Widget> header;

  @override
  State<PlayerList> createState() => _PlayerListState();
}

class _PlayerListState extends State<PlayerList> {
  String _query = '';
  String _filter = 'all';

  @override
  Widget build(BuildContext context) {
    final s = widget.snapshot;
    final shown = filterPlayers(s, _query, _filter);
    final head = spaced([
      ...widget.header,
      TextField(
        key: const Key('search'),
        onChanged: (v) => setState(() => _query = v),
        decoration: const InputDecoration(
          hintText: 'Search name, role or set',
          prefixIcon: Icon(Icons.search),
        ),
      ),
      Chips(
        options: {
          'all': 'All ${s.players.length}',
          if (s.canBid || s.watcher) 'starred': 'Starred',
          'waiting': 'Waiting',
          'sold': 'Sold',
          'unsold': 'Unsold',
          'marquee': 'Marquee',
          'foreign': 'Foreign',
          'u19': 'U19',
        },
        selected: {_filter},
        onTap: (v) => setState(() => _filter = v),
      ),
      if (shown.isEmpty)
        EmptyState(
          '0',
          s.players.isEmpty ? 'No players yet' : 'Nothing matches',
          s.players.isEmpty
              ? 'Players appear here once the auctioneer adds them.'
              : 'Try another search or filter.',
        ),
    ]);
    // Built as it scrolls: a pool can hold a thousand players.
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: head.length + 1 + shown.length,
      itemBuilder: (context, i) {
        if (i < head.length) return head[i];
        if (i == head.length) return const SizedBox(height: 10);
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: widget.row(shown[i - head.length - 1]),
        );
      },
    );
  }
}

Widget playerRow(
  Snapshot s,
  Player p, {
  VoidCallback? onTap,
  Widget? trailing,
}) => CardBox(
  padding: 0,
  child: RowItem(
    lead: Avatar(p.initials, photo: p.photoUrl),
    title: p.name,
    subtitle:
        '${p.roleName} · ${p.status == 'sold' ? '${s.team(p.team)?.name ?? 'Sold'} · ${formatCp(p.price ?? 0)}' : formatCp(p.basePrice)}',
    trailing: trailing ?? statusTag(p),
    onTap: onTap,
  ),
);

class PlayerPoolScreen extends StatefulWidget {
  const PlayerPoolScreen({super.key, required this.controller});

  final RoomController controller;

  @override
  State<PlayerPoolScreen> createState() => _PlayerPoolScreenState();
}

class _PlayerPoolScreenState extends State<PlayerPoolScreen> {
  /// Ids chosen for a bulk action; null when not selecting.
  Set<String>? _selected;

  RoomController get c => widget.controller;

  @override
  Widget build(BuildContext context) => RoomView(
    c,
    builder: (context, s) {
      final host = s.auctioneer;
      final chosen = _selected;
      return AppPage(
        title: chosen == null ? 'Player pool' : '${chosen.length} selected',
        subtitle:
            '${plural(s.players.length, 'player')} · ${plural(s.sets.length, 'set')}',
        trailing: host && s.players.isNotEmpty
            ? TextButton(
                style: TextButton.styleFrom(foregroundColor: AppColors.surface),
                onPressed: () =>
                    setState(() => _selected = chosen == null ? {} : null),
                child: Text(chosen == null ? 'Select' : 'Done'),
              )
            : null,
        footer: !host
            ? const []
            : chosen != null
            ? [
                ButtonRow([
                  ActionButton.plain(
                    'Move to set',
                    onPressed: chosen.isEmpty ? null : () => _moveToSet(s),
                  ),
                  ActionButton.plain(
                    'Base price',
                    onPressed: chosen.isEmpty ? null : _bulkPrice,
                  ),
                ]),
                ButtonRow([
                  ActionButton.plain(
                    'Flags',
                    onPressed: chosen.isEmpty ? null : _bulkFlags,
                  ),
                  ActionButton.danger(
                    'Delete ${chosen.length}',
                    onPressed: chosen.isEmpty ? null : _delete,
                  ),
                ]),
              ]
            : [
                ButtonRow([
                  ActionButton.plain(
                    'Import sheet',
                    onPressed: () =>
                        push(context, ImportStartScreen(controller: c)),
                  ),
                  ActionButton.plain(
                    'Sets and order',
                    onPressed: () => push(context, SetsScreen(controller: c)),
                  ),
                ]),
                ButtonRow([
                  if (s.status == 'lobby' && s.rules.on('retention_on'))
                    ActionButton.plain(
                      'Retentions',
                      onPressed: () =>
                          push(context, RetentionScreen(controller: c)),
                    ),
                  ActionButton(
                    'Add player',
                    onPressed: () =>
                        push(context, PlayerFormScreen(controller: c)),
                  ),
                ]),
              ],
        body: PlayerList(
          snapshot: s,
          header: [
            if (host && s.players.isEmpty)
              const Callout.good(
                'Add your players',
                'Import a sheet for a long list, or add them one at a time.',
              ),
          ],
          row: (p) => playerRow(
            s,
            p,
            onTap: chosen == null
                ? () => push(
                    context,
                    PlayerProfileScreen(controller: c, playerId: p.id),
                  )
                : () => setState(
                    () => chosen.contains(p.id)
                        ? chosen.remove(p.id)
                        : chosen.add(p.id),
                  ),
            trailing: chosen == null
                ? null
                : Checkbox(
                    value: chosen.contains(p.id),
                    onChanged: (v) => setState(
                      () => v! ? chosen.add(p.id) : chosen.remove(p.id),
                    ),
                  ),
          ),
        ),
      );
    },
  );

  Future<void> _after(Future<bool> done) async {
    if (await done && mounted) setState(() => _selected = null);
  }

  Future<void> _moveToSet(Snapshot s) async {
    final ids = _selected!.toList();
    final set = await showSheet<String>(
      context,
      (sheet, _) => [
        Text('Move to set', style: display(21)),
        ListCard([
          for (final x in s.sets)
            RowItem(title: x.name, onTap: () => Navigator.pop(sheet, x.id)),
        ]),
        if (s.sets.isEmpty)
          const Text('Create a set first, under Sets and order.'),
      ],
    );
    if (set != null && mounted) {
      await _after(
        act(context, c, 'order_players', {'players': ids, 'set_id': set}),
      );
    }
  }

  Future<void> _bulkPrice() async {
    final ids = _selected!.toList();
    final price = await askAmount(
      context,
      'Base price for ${ids.length}',
      action: 'Apply',
    );
    if (price != null && mounted) {
      await _after(
        act(context, c, 'bulk_edit_players', {
          'players': ids,
          'change': {'base_price': price},
        }),
      );
    }
  }

  Future<void> _bulkFlags() async {
    final ids = _selected!.toList();
    const names = {
      'marquee': 'Marquee',
      'capped': 'Capped',
      'u19': 'U19',
      'overseas': 'Foreign',
    };
    var key = 'marquee';
    var on = true;
    final ok = await showSheet<bool>(
      context,
      (sheet, setState) => [
        Text('Set a flag on ${ids.length}', style: display(21)),
        Segments(
          options: names,
          value: key,
          onChanged: (v) => setState(() => key = v),
        ),
        Segments(
          options: const {true: 'Yes', false: 'No'},
          value: on,
          onChanged: (v) => setState(() => on = v),
        ),
        ActionButton('Apply', onPressed: () => Navigator.pop(sheet, true)),
      ],
    );
    if ((ok ?? false) && mounted) {
      await _after(
        act(context, c, 'bulk_edit_players', {
          'players': ids,
          'change': {key: on},
        }),
      );
    }
  }

  Future<void> _delete() async {
    final ids = _selected!.toList();
    if (await confirm(
          context,
          'Delete ${ids.length} players?',
          'They leave the pool and every watchlist. This cannot be undone.',
          'Delete',
          danger: true,
        ) &&
        mounted) {
      await _after(act(context, c, 'delete_players', {'players': ids}));
    }
  }
}

/// Add a player, or edit one.
class PlayerFormScreen extends StatefulWidget {
  const PlayerFormScreen({super.key, required this.controller, this.player});

  final RoomController controller;
  final Player? player;

  @override
  State<PlayerFormScreen> createState() => _PlayerFormScreenState();
}

class _PlayerFormScreenState extends State<PlayerFormScreen> {
  late final Player? p = widget.player;
  late final _name = TextEditingController(text: p?.name);
  late final _price = moneyController(p?.basePrice);
  late final _batting = TextEditingController(text: p?.batting);
  late final _bowling = TextEditingController(text: p?.bowling);
  late final _previous = TextEditingController(text: p?.previousTeam);
  late final _matches = TextEditingController(text: p?.matches?.toString());
  late final _runs = TextEditingController(text: p?.runs?.toString());
  late final _strike = TextEditingController(text: p?.strikeRate?.toString());
  late final _wickets = TextEditingController(text: p?.wickets?.toString());
  late final _economy = TextEditingController(text: p?.economy?.toString());
  late String _role = p?.role ?? 'batter';
  late final Set<String> _flags = {
    if (p?.marquee ?? false) 'marquee',
    if (p?.capped ?? false) 'capped',
    if (p?.u19 ?? false) 'u19',
    if (p?.overseas ?? false) 'overseas',
  };
  late String? _photo = p?.photoUrl;
  String? _nameError, _priceError;
  bool _busy = false;

  RoomController get c => widget.controller;

  /// The server refuses a new base price while the player has bids.
  bool get _locked {
    final lot = c.snapshot?.openLot;
    return p != null && lot?.player == p!.id && lot?.price != null;
  }

  @override
  void dispose() {
    for (final t in [
      _name,
      _price,
      _batting,
      _bowling,
      _previous,
      _matches,
      _runs,
      _strike,
      _wickets,
      _economy,
    ]) {
      t.dispose();
    }
    super.dispose();
  }

  Future<void> _addPhoto() async {
    final file = await FileAccess.instance.pick(['jpg', 'jpeg', 'png', 'webp']);
    if (file == null || !mounted) return;
    if (file.bytes.length > 2 * 1024 * 1024) {
      toast(context, 'Choose a photo under 2 MB.');
      return;
    }
    setState(() => _busy = true);
    try {
      final extension = file.name.split('.').last.toLowerCase();
      final url = await c.repository.uploadPhoto(
        c.roomId,
        file.bytes,
        extension == 'jpeg' ? 'jpg' : extension,
      );
      if (mounted) setState(() => _photo = url);
    } on AuctionError {
      if (mounted) toast(context, 'The photo could not be uploaded.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    final price = parseCp(_price.text);
    setState(() {
      _nameError = _name.text.trim().isEmpty ? 'Enter a name' : null;
      _priceError = price == null || price < 1 ? 'Enter an amount' : null;
    });
    if ((_nameError ?? _priceError) != null) return;
    final numbers = <String, num?>{};
    for (final (key, field, whole) in [
      ('matches', _matches, true),
      ('runs', _runs, true),
      ('strike_rate', _strike, false),
      ('wickets', _wickets, true),
      ('economy', _economy, false),
    ]) {
      final text = field.text.trim().replaceAll(',', '');
      final value = whole ? int.tryParse(text) : double.tryParse(text);
      if (text.isNotEmpty && (value == null || value < 0)) {
        toast(context, 'Check the stats: only numbers are allowed.');
        return;
      }
      numbers[key] = value;
    }
    final saved = await act(context, c, 'save_player', {
      'player': p?.id,
      'data': {
        'name': _name.text.trim(),
        'role': _role,
        if (!_locked) 'base_price': price,
        'batting': _batting.text.trim(),
        'bowling': _bowling.text.trim(),
        'previous_team': _previous.text.trim(),
        for (final flag in const ['marquee', 'capped', 'u19', 'overseas'])
          flag: _flags.contains(flag),
        ...numbers,
        'photo_url': _photo,
      },
    });
    if (saved && mounted) Navigator.of(context).pop();
  }

  Widget _pair(Widget a, Widget b) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: a),
      const SizedBox(width: 10),
      Expanded(child: b),
    ],
  );

  Widget _field(
    String key,
    String label,
    TextEditingController t, {
    bool number = false,
    String? error,
  }) => TextField(
    key: Key(key),
    controller: t,
    keyboardType: number
        ? const TextInputType.numberWithOptions(decimal: true)
        : null,
    decoration: InputDecoration(labelText: label, errorText: error),
  );

  @override
  Widget build(BuildContext context) => AppPage(
    title: p == null ? 'Add player' : 'Edit player',
    subtitle: p == null
        ? 'Name, role and base price are required'
        : 'Changes are logged',
    footer: [ActionButton('Save player', onPressed: _busy ? null : _save)],
    children: [
      if (_locked)
        const Callout(
          'Base price is locked',
          'This player has bids. Other fields can be changed.',
        ),
      Row(
        children: [
          Avatar(
            initialsOf(_name.text.isEmpty ? '+' : _name.text),
            size: 56,
            photo: _photo,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ActionButton.plain(
              _photo == null ? 'Add photo' : 'Change photo',
              onPressed: _busy ? null : _addPhoto,
            ),
          ),
          if (_photo != null)
            IconButton(
              tooltip: 'Remove photo',
              icon: const Icon(Icons.close),
              onPressed: () => setState(() => _photo = null),
            ),
        ],
      ),
      _field('name', 'Name', _name, error: _nameError),
      Segments(
        options: const {
          'batter': 'Batter',
          'bowler': 'Bowler',
          'allrounder': 'All-round',
          'keeper': 'Keeper',
        },
        value: _role,
        onChanged: (v) => setState(() => _role = v),
      ),
      if (!_locked) _field('price', 'Base price', _price, error: _priceError),
      _pair(
        _field('batting', 'Batting style', _batting),
        _field('bowling', 'Bowling style', _bowling),
      ),
      Chips(
        options: const {
          'marquee': 'Marquee',
          'capped': 'Capped',
          'u19': 'U19',
          'overseas': 'Foreign',
        },
        selected: _flags,
        onTap: (v) => setState(
          () => _flags.contains(v) ? _flags.remove(v) : _flags.add(v),
        ),
      ),
      _field('previous', 'Previous team', _previous),
      _pair(
        _field('matches', 'Matches', _matches, number: true),
        _field('runs', 'Runs', _runs, number: true),
      ),
      _pair(
        _field('strike', 'Strike rate', _strike, number: true),
        _field('wickets', 'Wickets', _wickets, number: true),
      ),
      _field('economy', 'Economy', _economy, number: true),
    ],
  );
}

/// Details, stats and status. Teams keep their private plan here.
class PlayerProfileScreen extends StatelessWidget {
  const PlayerProfileScreen({
    super.key,
    required this.controller,
    required this.playerId,
  });

  final RoomController controller;
  final String playerId;

  @override
  Widget build(BuildContext context) => RoomView(
    controller,
    builder: (context, s) {
      final p = s.player(playerId);
      if (p == null) {
        return const AppPage(
          title: 'Player',
          children: [
            EmptyState('!', 'Removed', 'This player is no longer in the pool.'),
          ],
        );
      }
      final plan = s.plans[p.id];
      return AppPage(
        title: p.name,
        subtitle: [p.roleName, ?p.batting, ?p.bowling].join(' · '),
        footer: s.auctioneer
            ? [
                ButtonRow([
                  ActionButton.plain(
                    'Edit',
                    onPressed: () => push(
                      context,
                      PlayerFormScreen(controller: controller, player: p),
                    ),
                  ),
                  ActionButton.plain(
                    'Actions',
                    onPressed: () => playerActions(context, controller, p),
                  ),
                ]),
              ]
            : const [],
        children: [
          if (p.photoUrl != null)
            Center(child: Avatar(p.initials, size: 120, photo: p.photoUrl)),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [for (final f in p.flags) Tag(f), statusTag(p)],
          ),
          StatRow([
            ('Base price', formatCp(p.basePrice)),
            if (p.price != null) ('Price', formatCp(p.price!)),
            ('Set', s.set(p.set)?.name ?? '-'),
          ]),
          StatRow([
            ('Matches', '${p.matches ?? '-'}'),
            ('Runs', '${p.runs ?? '-'}'),
            ('Strike rate', '${p.strikeRate ?? '-'}'),
          ]),
          StatRow([
            ('Wickets', '${p.wickets ?? '-'}'),
            ('Economy', '${p.economy ?? '-'}'),
          ]),
          if (p.status == 'sold')
            Text('With ${s.team(p.team)?.name ?? 'a team'}', style: muted),
          if (p.previousTeam != null)
            Text('Previous team: ${p.previousTeam}', style: muted),
          if (s.events.any((e) => e.message.startsWith(p.name))) ...[
            const Heading('History'),
            EventList(
              events: s.events
                  .where((e) => e.message.startsWith(p.name))
                  .toList(),
            ),
          ],
          if (s.canBid) ...[
            const Heading('Private to your team'),
            _PlanEditor(controller: controller, player: p.id, plan: plan),
          ] else if (s.watcher && plan != null) ...[
            const Heading('Your team\'s plan'),
            ListCard([
              if (plan.target != null)
                RowItem(
                  title: 'Target price',
                  trailing: CpAmount(plan.target!),
                ),
              if (plan.note != null) RowItem(title: plan.note!),
              if (plan.starred) const RowItem(title: 'Starred'),
            ]),
          ],
        ],
      );
    },
  );
}

class _PlanEditor extends StatefulWidget {
  const _PlanEditor({
    required this.controller,
    required this.player,
    required this.plan,
  });

  final RoomController controller;
  final String player;
  final PlayerPlan? plan;

  @override
  State<_PlanEditor> createState() => _PlanEditorState();
}

class _PlanEditorState extends State<_PlanEditor> {
  late final _target = moneyController(widget.plan?.target);
  late final _note = TextEditingController(text: widget.plan?.note);
  late bool _starred = widget.plan?.starred ?? false;

  @override
  void dispose() {
    _target.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final target = _target.text.trim().isEmpty ? null : parseCp(_target.text);
    if (_target.text.trim().isNotEmpty && (target == null || target < 1)) {
      toast(context, 'Enter the target as an amount.');
      return;
    }
    if (await act(context, widget.controller, 'set_plan', {
          'player': widget.player,
          'starred': _starred,
          'target': target,
          'note': _note.text,
        }) &&
        mounted) {
      toast(context, 'Saved');
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: spaced([
      CardBox(
        padding: 0,
        child: SwitchListTile(
          title: const Text('Star this player'),
          subtitle: const Text(
            'You get an alert when they come up.',
            style: muted,
          ),
          value: _starred,
          onChanged: (v) {
            setState(() => _starred = v);
            unawaited(_save());
          },
        ),
      ),
      MoneyField(label: 'Target price', controller: _target),
      LabeledField(label: 'Note', controller: _note),
      ActionButton('Save plan', onPressed: _save),
    ]),
  );
}

/// The team's starred players and what they add up to.
class WatchlistScreen extends StatelessWidget {
  const WatchlistScreen({super.key, required this.controller});

  final RoomController controller;

  @override
  Widget build(BuildContext context) => RoomView(
    controller,
    builder: (context, s) {
      final planned = s.players
          .where((p) => s.plans[p.id]?.starred ?? s.plans[p.id]?.target != null)
          .toList();
      final live = planned.where((p) => p.status != 'sold').toList();
      final targets = live.fold(
        0,
        (sum, p) => sum + (s.plans[p.id]?.target ?? 0),
      );
      final purse = s.myTeam?.purse ?? 0;
      final squad = s.myTeamId == null ? 0 : s.squad(s.myTeamId!).length;
      final places = (s.rules.number('squad_min') - squad).clamp(0, 1000);
      return AppPage(
        title: 'My plan',
        subtitle: 'Only your team sees this',
        children: [
          CardBox(
            colour: AppColors.primary,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Left after all targets',
                  style: TextStyle(color: AppColors.onDarkMuted),
                ),
                Text(
                  formatCp(purse - targets),
                  style: display(34, AppColors.accent),
                ),
                Text(
                  '${formatCp(purse)} purse minus ${formatCp(targets)} of targets',
                  style: const TextStyle(
                    color: AppColors.surface,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          StatRow([
            ('Still to watch', '${live.length}'),
            ('Places to minimum', '$places'),
          ]),
          if (targets > purse)
            const Callout.bad(
              'Over your purse',
              'Your targets add up to more than you have.',
            ),
          if (planned.isEmpty)
            const EmptyState(
              '★',
              'No starred players yet',
              'Open a player and star them or set a target price.',
            ),
          if (planned.isNotEmpty)
            ListCard([
              for (final p in planned)
                RowItem(
                  lead: Avatar(p.initials, photo: p.photoUrl),
                  title: p.name,
                  subtitle: [
                    p.roleName,
                    statusNames[p.status]!,
                    ?s.plans[p.id]?.note,
                  ].join(' · '),
                  trailing: p.status == 'sold' && p.team != s.myTeamId
                      ? const Tag.bad('Missed')
                      : s.plans[p.id]?.target == null
                      ? null
                      : CpAmount(s.plans[p.id]!.target!, size: 14),
                  onTap: () => push(
                    context,
                    PlayerProfileScreen(controller: controller, playerId: p.id),
                  ),
                ),
            ]),
        ],
      );
    },
  );
}

/// Sets, their order, and the players in them.
class SetsScreen extends StatelessWidget {
  const SetsScreen({super.key, required this.controller});

  final RoomController controller;

  Future<void> _name(BuildContext context, {AuctionSet? set}) {
    final name = TextEditingController(text: set?.name);
    return showSheet<void>(
      context,
      (sheet, _) => [
        Text(set == null ? 'New set' : 'Rename set', style: display(21)),
        LabeledField(label: 'Set name', controller: name),
        ActionButton(
          'Save',
          onPressed: () async {
            if (name.text.trim().isEmpty) return;
            Navigator.pop(sheet);
            await act(context, controller, 'save_set', {
              'set_id': set?.id,
              'name': name.text.trim(),
            });
          },
        ),
        if (set != null && !controller.snapshot!.orderLocked) ...[
          ActionButton.plain(
            'Play this set next',
            onPressed: () async {
              Navigator.pop(sheet);
              await act(context, controller, 'order_sets', {
                'sets': [
                  set.id,
                  for (final other in controller.snapshot!.sets)
                    if (other.id != set.id) other.id,
                ],
              });
            },
          ),
          if (controller.snapshot!.sets.length > 1)
            ActionButton.plain(
              'Merge into another set',
              onPressed: () async {
                Navigator.pop(sheet);
                await _merge(context, set);
              },
            ),
        ],
        if (set != null)
          ActionButton.danger(
            'Delete set',
            onPressed: () async {
              Navigator.pop(sheet);
              await act(context, controller, 'delete_set', {'set_id': set.id});
            },
          ),
      ],
    );
  }

  Future<void> _merge(BuildContext context, AuctionSet from) async {
    final into = await showSheet<AuctionSet>(
      context,
      (sheet, _) => [
        Text('Merge ${from.name} into', style: display(21)),
        ListCard([
          for (final other in controller.snapshot!.sets)
            if (other.id != from.id)
              RowItem(
                title: other.name,
                onTap: () => Navigator.pop(sheet, other),
              ),
        ]),
      ],
    );
    if (into == null || !context.mounted) return;
    final players = controller.snapshot!.players;
    final merged = [
      for (final id in [into.id, from.id])
        for (final p in players)
          if (p.set == id) p.id,
    ];
    if (await act(context, controller, 'order_players', {
          'players': merged,
          'set_id': into.id,
        }) &&
        context.mounted) {
      await act(context, controller, 'delete_set', {'set_id': from.id});
    }
  }

  @override
  Widget build(BuildContext context) => RoomView(
    controller,
    builder: (context, s) {
      final locked = s.orderLocked;
      final lobby = s.status == 'lobby';
      final unassigned = s.players.where((p) => p.set == null).length;
      void move(int i, int by) {
        final ids = [for (final x in s.sets) x.id];
        final id = ids.removeAt(i);
        ids.insert(i + by, id);
        act(context, controller, 'order_sets', {'sets': ids});
      }

      return AppPage(
        title: 'Sets and order',
        subtitle: locked ? 'Order locked' : plural(s.sets.length, 'set'),
        footer: [
          ButtonRow([
            ActionButton.plain(
              'Shuffle players',
              onPressed: locked
                  ? null
                  : () =>
                        act(context, controller, 'shuffle', {'mode': 'within'}),
            ),
            if (lobby)
              ActionButton.plain(
                'Shuffle sets',
                onPressed: locked
                    ? null
                    : () =>
                          act(context, controller, 'shuffle', {'mode': 'sets'}),
              ),
          ]),
          if (lobby)
            ButtonRow([
              ActionButton.plain(
                'Shuffle all',
                onPressed: locked
                    ? null
                    : () async {
                        if (await confirm(
                              context,
                              'Shuffle the whole pool?',
                              'Sets are replaced by one mixed pool.',
                              'Shuffle all',
                            ) &&
                            context.mounted) {
                          await act(context, controller, 'shuffle', {
                            'mode': 'all',
                          });
                        }
                      },
              ),
              ActionButton.plain(
                'Build sets',
                onPressed: locked
                    ? null
                    : () async {
                        if (s.sets.isEmpty ||
                            await confirm(
                              context,
                              'Rebuild the sets?',
                              'Your current sets are replaced by role and flag.',
                              'Build sets',
                            )) {
                          if (context.mounted) {
                            await act(context, controller, 'build_sets');
                          }
                        }
                      },
              ),
            ]),
          ActionButton(
            locked ? 'Unlock order' : 'Lock order',
            onPressed: () =>
                act(context, controller, 'lock_order', {'locked': !locked}),
          ),
        ],
        children: [
          if (s.sets.isEmpty)
            const EmptyState(
              '0',
              'No sets yet',
              'Build sets from roles and flags, or add your own.',
            ),
          if (s.sets.isNotEmpty)
            ListCard([
              for (var i = 0; i < s.sets.length; i++)
                RowItem(
                  lead: Avatar('${i + 1}', size: 34),
                  title: s.sets[i].name,
                  subtitle: plural(
                    s.players.where((p) => p.set == s.sets[i].id).length,
                    'player',
                  ),
                  trailing: locked
                      ? null
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Move ${s.sets[i].name} up',
                              icon: const Icon(Icons.keyboard_arrow_up),
                              onPressed: i == 0 ? null : () => move(i, -1),
                            ),
                            IconButton(
                              tooltip: 'Move ${s.sets[i].name} down',
                              icon: const Icon(Icons.keyboard_arrow_down),
                              onPressed: i == s.sets.length - 1
                                  ? null
                                  : () => move(i, 1),
                            ),
                          ],
                        ),
                  onTap: () => _name(context, set: s.sets[i]),
                ),
            ]),
          if (unassigned > 0)
            Text(
              '$unassigned players are in no set. They come last.',
              style: muted,
            ),
          ActionButton.plain('New set', onPressed: () => _name(context)),
          ActionButton.plain(
            'Running order',
            onPressed: () => push(context, QueueScreen(controller: controller)),
          ),
        ],
      );
    },
  );
}

/// A short list typed or pasted: name, role, base price on each line.
class PasteScreen extends StatefulWidget {
  const PasteScreen({super.key, required this.controller});

  final RoomController controller;

  @override
  State<PasteScreen> createState() => _PasteScreenState();
}

class _PasteScreenState extends State<PasteScreen> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rows = rowsFromPaste(_text.text);
    final bad = rows.where((r) => r.error != null).toList();
    final good = rows.where((r) => r.error == null).toList();
    return AppPage(
      title: 'Paste a list',
      subtitle: 'One player on each line',
      footer: [
        ActionButton(
          'Add ${good.length} players',
          onPressed: good.isEmpty
              ? null
              : () async {
                  if (await act(context, widget.controller, 'import_players', {
                        'rows': [for (final r in good) r.toServer()],
                      }) &&
                      context.mounted) {
                    Navigator.of(context).pop();
                  }
                },
        ),
      ],
      children: [
        const Text('Name, role, base price', style: muted),
        TextField(
          key: const Key('paste'),
          controller: _text,
          minLines: 6,
          maxLines: 12,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            hintText: 'Arjun Verma, Batter, 2 Cr\nLiam Hart, Bowler, 1.5 Cr',
          ),
        ),
        for (final r in bad.take(20)) Callout.bad('Line ${r.number}', r.error!),
      ],
    );
  }
}

/// Players kept by a team before the auction, and what they cost.
class RetentionScreen extends StatelessWidget {
  const RetentionScreen({super.key, required this.controller});

  final RoomController controller;

  Future<void> _retain(BuildContext context, Snapshot s) async {
    final team = await askTeam(context, s.teams, 'Which team keeps a player?');
    if (team == null || !context.mounted) return;
    final player = await askPlayer(
      context,
      s.players.where((p) => p.status == 'waiting').toList(),
      'Retain for ${team.name}',
    );
    if (player == null || !context.mounted) return;
    final kept = s.squad(team.id).where((p) => p.acquired == 'retained').length;
    final costs = s.rules.amounts('retention_costs');
    final suggested = !player.capped
        ? s.rules.number('retention_uncapped')
        : kept < costs.length
        ? costs[kept]
        : player.basePrice;
    final cost = await askAmount(
      context,
      'Cost to keep ${player.name}',
      initial: suggested,
      action: 'Retain',
    );
    if (cost != null && context.mounted) {
      await act(context, controller, 'retain_player', {
        'player': player.id,
        'team': team.id,
        'cost': cost,
      });
    }
  }

  @override
  Widget build(BuildContext context) => RoomView(
    controller,
    builder: (context, s) {
      final retained = s.players
          .where((p) => p.acquired == 'retained')
          .toList();
      return AppPage(
        title: 'Retentions',
        subtitle: 'Cost comes out of the purse',
        footer: [
          ActionButton(
            'Add a retention',
            onPressed: s.teams.isEmpty ? null : () => _retain(context, s),
          ),
        ],
        children: [
          if (s.teams.isEmpty)
            const Callout('No teams yet', 'Enable a team first.'),
          if (retained.isEmpty)
            const EmptyState(
              '0',
              'Nothing retained',
              'Retained players skip the auction.',
            )
          else
            ListCard([
              for (final p in retained)
                RowItem(
                  title: p.name,
                  subtitle:
                      '${s.team(p.team)?.name} · ${formatCp(p.price ?? 0)}',
                  trailing: IconButton(
                    tooltip: 'Release ${p.name}',
                    icon: const Icon(Icons.undo),
                    onPressed: () => act(context, controller, 'reverse_sale', {
                      'player': p.id,
                    }),
                  ),
                ),
            ]),
        ],
      );
    },
  );
}

/// Asks for one player, with search.
Future<Player?> askPlayer(
  BuildContext context,
  List<Player> players,
  String title,
) {
  var query = '';
  return showSheet<Player>(context, (sheet, setState) {
    final shown = players
        .where((p) => p.name.toLowerCase().contains(query.toLowerCase()))
        .take(30)
        .toList();
    return [
      Text(title, style: display(21)),
      TextField(
        onChanged: (v) => setState(() => query = v),
        decoration: const InputDecoration(
          hintText: 'Search by name',
          prefixIcon: Icon(Icons.search),
        ),
      ),
      if (shown.isEmpty)
        const Text('No player is available.', style: muted)
      else
        ListCard([
          for (final p in shown)
            RowItem(
              title: p.name,
              subtitle: '${p.roleName} · ${formatCp(p.basePrice)}',
              onTap: () => Navigator.pop(sheet, p),
            ),
        ]),
    ];
  });
}
