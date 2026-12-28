/// The auctioneer during the auction: the block, the controls and the lists.
library;

import '../../feedback/sound_button.dart';
import '../../feedback/cues.dart';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/app_colors.dart';
import '../../design/auction_ui.dart';
import '../../design/live_keys.dart';
import '../../platform/kind.dart';
import '../../design/widgets.dart';
import '../data/models.dart';
import '../data/room_controller.dart';
import '../money.dart';
import 'block.dart';
import 'common.dart';
import 'lobby.dart';
import 'players.dart';
import 'reactions.dart';
import 'results.dart';
import 'rules.dart';

class ConsoleScreen extends StatelessWidget {
  const ConsoleScreen({super.key, required this.controller});

  final RoomController controller;

  RoomController get c => controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      final s = c.snapshot!;
      final lot = s.openLot;
      final waiting = s.members.where((m) => m.status == 'waiting').length;
      return LiveKeys(
        keys: _keys(context, s),
        child: ReactionLayer(
          controller: c,
          child: AppPage(
            title: s.name,
            subtitle: [
              s.practice ? 'Practice run' : 'Auctioneer',
              if (s.accelerated) 'Accelerated round',
              if (s.paused) 'Paused',
            ].join(' · '),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SoundButton(),
                IconButton(
                  tooltip: 'Results so far',
                  color: AppColors.surface,
                  icon: const Icon(Icons.leaderboard_outlined),
                  onPressed: () => push(context, ResultsScreen(controller: c)),
                ),
              ],
            ),
            footer: [
              Countdown(
                controller: c,
                deadline: lot?.endsAt,
                builder: (context, left) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: spaced(_actions(context, s, left), 8),
                ),
              ),
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: ActionButton.plain(
                      'More controls',
                      onPressed: () =>
                          push(context, ControlsScreen(controller: c)),
                    ),
                  ),
                  if (mayReact(s)) ReactButton(controller: c, size: 48),
                ],
              ),
            ],
            children: [
              if (isDesktop)
                const Text(
                  'Space pause or resume · Enter put up or sold · U unsold',
                  style: muted,
                ),
              if (c.problem != null)
                const Callout(
                  'Connection lost',
                  'Trying again. What you see may be out of date.',
                ),
              if (s.practice)
                const Callout(
                  'Practice run',
                  'Nothing here counts. End it from More controls.',
                ),
              if (waiting > 0)
                CardBox(
                  colour: AppColors.warningContainer,
                  onTap: () => push(context, TeamsScreen(controller: c)),
                  child: Text(
                    '$waiting waiting to join. Tap to review.',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              if (s.breakEndsAt != null)
                BreakCard(controller: c, until: s.breakEndsAt!),
              if (lot != null) ...[
                PlayerCard(
                  snapshot: s,
                  player: s.onBlock!,
                  onTap: () => push(
                    context,
                    PlayerProfileScreen(controller: c, playerId: lot.player),
                  ),
                ),
                PriceCard(controller: c, snapshot: s),
                ..._rtm(context, s, lot),
                if (lot.bids.isNotEmpty) ...[
                  const Heading('Bids'),
                  BidList(snapshot: s, lot: lot),
                ],
              ] else
                ..._between(context, s),
            ],
          ),
        ),
      );
    },
  );

  /// Space pauses or resumes, Enter does the main thing, U is unsold.
  Map<LogicalKeyboardKey, VoidCallback> _keys(
    BuildContext context,
    Snapshot s,
  ) {
    final lot = s.openLot;
    final leader = s.team(lot?.leader);
    return {
      LogicalKeyboardKey.space: () =>
          act(context, c, s.paused ? 'resume_auction' : 'pause_auction'),
      if (!s.paused) ...{
        LogicalKeyboardKey.enter: () {
          if (lot == null) {
            if (s.queue.isNotEmpty) act(context, c, 'open_lot');
          } else if (leader != null &&
              (lot.status == 'open' || lot.status == 'rtm_done')) {
            _confirmSale(context, s, lot, leader);
          }
        },
        if (lot != null && lot.status == 'open')
          LogicalKeyboardKey.keyU: () => _unsold(context, lot),
      },
    };
  }

  /// The buttons for the moment: what the auctioneer most likely does next.
  List<Widget> _actions(BuildContext context, Snapshot s, Duration? left) {
    final lot = s.openLot;
    if (s.paused) {
      return [
        ActionButton(
          'Resume',
          onPressed: () => act(context, c, 'resume_auction'),
        ),
      ];
    }
    if (lot == null) {
      if (s.queue.isEmpty) {
        return [
          if (s.rules.on('accel_on') &&
              s.players.any((p) => p.status == 'unsold'))
            ActionButton(
              'Accelerated round',
              onPressed: () => push(context, AcceleratedScreen(controller: c)),
            ),
          if (!s.practice)
            ActionButton.dark(
              'Finish auction',
              onPressed: () => _finish(context),
            ),
        ];
      }
      return [
        ActionButton(
          'Put up ${s.queue.first.name}',
          onPressed: () => act(context, c, 'open_lot'),
        ),
        ActionButton.plain(
          'Pick another player',
          onPressed: () => _pick(context, s),
        ),
      ];
    }
    final timeUp = lot.closed || (lot.endsAt != null && left == Duration.zero);
    final leader = s.team(lot.leader);
    if (lot.status != 'open') {
      final done = lot.status == 'rtm_done' || timeUp;
      return [
        ActionButton(
          lot.status == 'rtm_done'
              ? 'Confirm sale to ${leader?.name}'
              : 'No answer: sell to ${leader?.name}',
          onPressed: done ? () => _confirmSale(context, s, lot, leader!) : null,
        ),
        ActionButton.danger(
          'Cancel Right to Match',
          onPressed: () => act(context, c, 'cancel_rtm', {'lot': lot.id}),
        ),
      ];
    }
    final hammer = s.rules.text('timer_mode') == 'hammer';
    final sell = leader == null
        ? null
        : ActionButton(
            'Sold to ${leader.name}',
            onPressed: () {
              Cues.instance.tap();
              _confirmSale(context, s, lot, leader);
            },
          );
    final unsold = ActionButton.plain(
      'Unsold',
      onPressed: () => _unsold(context, lot),
    );
    final hold = ActionButton.plain(
      'Hold',
      onPressed: () {
        Cues.instance.tap();
        act(context, c, 'hold_lot', {'lot': lot.id});
      },
    );
    if (timeUp) {
      return [
        ?sell,
        ButtonRow([
          unsold,
          hold,
          ActionButton.plain(
            '+15 s',
            onPressed: () =>
                act(context, c, 'add_time', {'lot': lot.id, 'seconds': 15}),
          ),
        ]),
      ];
    }
    if (hammer) {
      return [
        ?sell,
        ButtonRow([
          ActionButton.dark(
            lot.hammerCall == 0 ? 'Going once' : 'Going twice',
            onPressed: lot.hammerCall >= 2
                ? null
                : () => act(context, c, 'hammer_call', {'lot': lot.id}),
          ),
          unsold,
          hold,
        ]),
      ];
    }
    return [
      ButtonRow([
        ActionButton.dark(
          'Close bidding',
          onPressed: () => act(context, c, 'close_bidding', {'lot': lot.id}),
        ),
        ActionButton.plain(
          'Pause',
          onPressed: () => act(context, c, 'pause_auction'),
        ),
      ]),
    ];
  }

  Future<void> _unsold(BuildContext context, Lot lot) async {
    Cues.instance.tap();
    if (lot.hasLeader &&
        !await confirm(
          context,
          'Mark unsold?',
          'This player has a bid. It will not count.',
          'Mark unsold',
        )) {
      return;
    }
    if (context.mounted) await act(context, c, 'mark_unsold', {'lot': lot.id});
  }

  Future<void> _confirmSale(
    BuildContext context,
    Snapshot s,
    Lot lot,
    Team leader,
  ) async {
    final player = s.player(lot.player)!;
    final purse = leader.purse ?? 0;
    final ok = await showSheet<bool>(
      context,
      (sheet, _) => [
        Text('Sell ${player.name}?', style: display(21)),
        ListCard([
          RowItem(
            title: 'Buyer',
            trailing: Text(leader.name, style: display(15)),
          ),
          RowItem(title: 'Price', trailing: CpAmount(lot.price!)),
          RowItem(title: 'Purse after', trailing: CpAmount(purse - lot.price!)),
          RowItem(
            title: 'Squad after',
            trailing: Text(
              '${s.squad(leader.id).length + 1}',
              style: display(15),
            ),
          ),
        ]),
        ActionButton(
          'Confirm sold',
          onPressed: () {
            Cues.instance.tap();
            Navigator.pop(sheet, true);
          },
        ),
        ActionButton.plain(
          'Not yet',
          onPressed: () => Navigator.pop(sheet, false),
        ),
      ],
    );
    if ((ok ?? false) && context.mounted) {
      await act(context, c, 'confirm_sold', {'lot': lot.id});
    }
  }

  List<Widget> _rtm(BuildContext context, Snapshot s, Lot lot) {
    if (lot.status == 'open') return const [];
    final team = s.team(lot.rtmTeam)?.name ?? 'The previous team';
    return [
      Callout('Right to Match', switch (lot.status) {
        'rtm' => '$team is deciding whether to use a card.',
        'rtm_raise' => '${s.team(lot.leader)?.name} may raise once.',
        'rtm_match' => '$team decides whether to match.',
        _ => 'Decided. Confirm the sale.',
      }),
    ];
  }

  List<Widget> _between(BuildContext context, Snapshot s) {
    final last = s.events
        .where(
          (e) => const {'sold', 'unsold', 'held', 'withdrawn'}.contains(e.kind),
        )
        .firstOrNull;
    return [
      if (last != null) Callout.good('Last result', last.message),
      if (s.queue.isEmpty)
        const EmptyState(
          '✓',
          'No players waiting',
          'Recall someone, run an accelerated round or finish.',
        )
      else ...[
        const Heading('Coming up'),
        ListCard([
          for (final p in s.queue.take(5))
            RowItem(
              lead: Avatar(p.initials, photo: p.photoUrl),
              title: p.name,
              subtitle:
                  '${s.set(p.set)?.name ?? 'No set'} · ${formatCp(p.basePrice)}',
              onTap: () => push(
                context,
                PlayerProfileScreen(controller: c, playerId: p.id),
              ),
            ),
        ]),
      ],
    ];
  }

  Future<void> _pick(BuildContext context, Snapshot s) async {
    final player = await askPlayer(
      context,
      s.players
          .where(
            (p) => const {
              'waiting',
              'held',
              'unsold',
              'withdrawn',
            }.contains(p.status),
          )
          .toList(),
      'Put up a player',
    );
    if (player != null && context.mounted) {
      await act(context, c, 'open_lot', {'player': player.id});
    }
  }

  Future<void> _finish(BuildContext context) => finishAuction(context, c);
}

Future<void> finishAuction(BuildContext context, RoomController c) async {
  final s = c.snapshot!;
  final min = s.rules.number('squad_min');
  final short = s.teams
      .where((t) => s.squad(t.id).length < min)
      .map((t) => t.name)
      .toList();
  final message = [
    if (s.openLot != null) 'The player on the block goes unsold.',
    if (short.isNotEmpty)
      'Below the minimum squad of $min: ${short.join(', ')}.',
    'You can reopen the auction later.',
  ].join(' ');
  if (await confirm(
        context,
        'Finish the auction?',
        message,
        'Finish auction',
      ) &&
      context.mounted) {
    await act(context, c, 'end_auction');
  }
}

/// Recall, reverse, correct, assign or withdraw one player.
Future<void> playerActions(BuildContext context, RoomController c, Player p) {
  final s = c.snapshot!;
  final live = s.status == 'live';
  return showSheet<void>(context, (sheet, _) {
    Future<void> run(String function, Map<String, Object?> args) async {
      Navigator.pop(sheet);
      await act(context, c, function, args);
    }

    Future<void> priced(String function, String title, int initial) async {
      Navigator.pop(sheet);
      final team = await askTeam(context, c.snapshot!.teams, title);
      if (team == null || !context.mounted) return;
      final price = await askAmount(
        context,
        'Price for ${p.name}',
        initial: initial,
      );
      if (price != null && context.mounted) {
        await act(context, c, function, {
          'player': p.id,
          'team': team.id,
          'price': price,
        });
      }
    }

    final recallable =
        live &&
        const {'held', 'unsold', 'sold', 'withdrawn'}.contains(p.status);
    return [
      Text(p.name, style: display(21)),
      Text(
        p.status == 'sold'
            ? 'Sold to ${s.team(p.team)?.name} for ${formatCp(p.price ?? 0)}'
            : statusNames[p.status]!,
        style: muted,
      ),
      if (recallable) ...[
        if (p.status == 'sold')
          Callout(
            'Points go back first',
            '${s.team(p.team)?.name} gets ${formatCp(p.price ?? 0)} back before bidding restarts.',
          ),
        ActionButton(
          'Recall from the last bid',
          onPressed: () =>
              run('recall_player', {'player': p.id, 'from_last': true}),
        ),
        ActionButton.plain(
          'Recall at base price',
          onPressed: () =>
              run('recall_player', {'player': p.id, 'from_last': false}),
        ),
      ],
      if (p.status == 'sold') ...[
        ActionButton.plain(
          'Correct the team or price',
          onPressed: () =>
              priced('correct_sale', 'Who bought ${p.name}?', p.price ?? 0),
        ),
        ActionButton.danger(
          'Reverse the sale',
          onPressed: () => run('reverse_sale', {'player': p.id}),
        ),
      ] else if (p.status != 'on_block') ...[
        ActionButton.plain(
          'Assign to a team',
          onPressed: () =>
              priced('assign_player', 'Assign ${p.name} to', p.basePrice),
        ),
        if (p.status != 'withdrawn')
          ActionButton.plain(
            'Withdraw',
            onPressed: () => run('withdraw_player', {'player': p.id}),
          ),
        ActionButton.danger(
          'Delete from the pool',
          onPressed: () => run('delete_players', {
            'players': [p.id],
          }),
        ),
      ],
      ActionButton.plain('Close', onPressed: () => Navigator.pop(sheet)),
    ];
  });
}

class ControlsScreen extends StatelessWidget {
  const ControlsScreen({super.key, required this.controller});

  final RoomController controller;

  RoomController get c => controller;

  @override
  Widget build(BuildContext context) => RoomView(
    c,
    builder: (context, s) {
      final lot = s.openLot;
      Widget item(String title, String? note, VoidCallback? onTap) => RowItem(
        title: title,
        subtitle: note,
        onTap: onTap,
        trailing: Icon(
          Icons.chevron_right,
          color: onTap == null ? AppColors.outline : null,
        ),
      );
      VoidCallback? withLot(
        String function, [
        Map<String, Object?> extra = const {},
      ]) => lot == null
          ? null
          : () => act(context, c, function, {'lot': lot.id, ...extra});

      return AppPage(
        title: 'Controls',
        subtitle: 'Every override is logged for the room',
        children: [
          const Heading('This player'),
          ListCard([
            item(
              'Add 15 seconds',
              'Also reopens bidding after time ends',
              withLot('add_time', {'seconds': 15}),
            ),
            item(
              'Take off 10 seconds',
              null,
              withLot('add_time', {'seconds': -10}),
            ),
            item('Restart the clock', null, withLot('reset_clock')),
            item('Close bidding now', null, withLot('close_bidding')),
            item(
              'Undo the last bid',
              null,
              lot?.hasLeader ?? false ? withLot('undo_bid') : null,
            ),
            item(
              'Bid for a team',
              'If a team\'s phone has failed',
              lot == null ? null : () => _bidFor(context, s, lot),
            ),
            item(
              'Hold the player',
              'Come back to them later',
              withLot('hold_lot'),
            ),
            item(
              'Withdraw the player',
              null,
              lot == null
                  ? null
                  : () => act(context, c, 'withdraw_player', {
                      'player': lot.player,
                    }),
            ),
          ]),
          const Heading('The auction'),
          ListCard([
            item(
              s.paused ? 'Resume' : 'Pause',
              null,
              () => act(
                context,
                c,
                s.paused ? 'resume_auction' : 'pause_auction',
              ),
            ),
            item(
              'Take a break',
              'Everyone sees a countdown',
              () => _break(context),
            ),
            item(
              'Recall a player',
              'Held, unsold, sold or withdrawn',
              () => push(context, RecallScreen(controller: c)),
            ),
            item(
              'Sets',
              'Play one next, merge or rename',
              () => push(context, SetsScreen(controller: c)),
            ),
            item(
              'Running order',
              'Reorder or skip',
              () => push(context, QueueScreen(controller: c)),
            ),
            if (s.rules.on('accel_on'))
              item(
                'Accelerated round',
                null,
                () => push(context, AcceleratedScreen(controller: c)),
              ),
            item('Freeze a team', null, () => _freeze(context)),
            item(
              'Announce a message',
              'Shown on every phone',
              () => _announce(context),
            ),
            item(
              'Reactions',
              'Who can react',
              () => push(context, ReactionSettingsScreen(controller: c)),
            ),
          ]),
          const Heading('Manage'),
          ListCard([
            item(
              'Teams and requests',
              null,
              () => push(context, TeamsScreen(controller: c)),
            ),
            item(
              'Player pool',
              'Add, edit or delete',
              () => push(context, PlayerPoolScreen(controller: c)),
            ),
            item(
              'Rules',
              null,
              () => push(context, RulesScreen(controller: c)),
            ),
          ]),
          if (s.practice)
            ActionButton(
              'End practice and reset',
              onPressed: () => act(context, c, 'end_practice'),
            )
          else
            ActionButton.danger(
              'Finish auction',
              onPressed: () => finishAuction(context, c),
            ),
        ],
      );
    },
  );

  Future<void> _bidFor(BuildContext context, Snapshot s, Lot lot) async {
    final team = await askTeam(
      context,
      s.teams.where((t) => t.id != lot.leader).toList(),
      'Bid ${formatCp(lot.nextAmount)} for',
    );
    if (team != null && context.mounted) {
      await act(context, c, 'place_bid', {
        'lot': lot.id,
        'amount': lot.nextAmount,
        'team': team.id,
      });
    }
  }

  Future<void> _break(BuildContext context) => showSheet<void>(
    context,
    (sheet, _) => [
      Text('Break for', style: display(21)),
      ButtonRow([
        for (final minutes in const [5, 10, 20])
          ActionButton.plain(
            '$minutes min',
            onPressed: () async {
              Navigator.pop(sheet);
              await act(context, c, 'start_break', {'minutes': minutes});
            },
          ),
      ]),
    ],
  );

  Future<void> _freeze(BuildContext context) => showSheet<void>(
    context,
    (sheet, _) => [
      Text('Freeze a team', style: display(21)),
      const Text(
        'A frozen team cannot bid until you release it.',
        style: muted,
      ),
      ListenableBuilder(
        listenable: c,
        builder: (_, _) => ListCard([
          for (final t in c.snapshot!.teams)
            SwitchListTile(
              title: Text(t.name),
              value: t.frozen,
              onChanged: (v) =>
                  act(context, c, 'freeze_team', {'team': t.id, 'frozen': v}),
            ),
        ]),
      ),
      ActionButton.plain('Done', onPressed: () => Navigator.pop(sheet)),
    ],
  );

  Future<void> _announce(BuildContext context) {
    final message = TextEditingController();
    return showSheet<void>(
      context,
      (sheet, _) => [
        Text('Announce', style: display(21)),
        LabeledField(label: 'Message to everyone', controller: message),
        ActionButton(
          'Send',
          onPressed: () async {
            if (message.text.trim().isEmpty) return;
            Navigator.pop(sheet);
            await act(context, c, 'announce', {'message': message.text.trim()});
          },
        ),
      ],
    );
  }
}

/// Teams and join requests during the auction.
class TeamsScreen extends StatelessWidget {
  const TeamsScreen({super.key, required this.controller});

  final RoomController controller;

  @override
  Widget build(BuildContext context) => RoomView(
    controller,
    builder: (context, s) => AppPage(
      title: 'Teams',
      subtitle: 'Joining code ${s.code ?? ''}',
      children: [
        if (s.members.any((m) => m.status == 'waiting'))
          const Heading('Waiting'),
        if (s.members.any((m) => m.status == 'waiting'))
          ListCard([
            for (final m in s.members.where((m) => m.status == 'waiting'))
              RowItem(
                title: m.name,
                subtitle: m.watcher
                    ? 'Wants to watch ${m.teamName}'
                    : m.teamName,
                trailing: const Tag.warn('Review'),
                onTap: () => memberSheet(context, controller, m),
              ),
          ]),
        const Heading('Teams'),
        ListCard([
          for (final t in s.teams)
            RowItem(
              lead: Avatar(t.shortCode, colour: teamColour(t.colour)),
              title: t.name,
              subtitle:
                  '${s.squad(t.id).length} players${t.frozen ? ' · frozen' : ''}${t.status == 'suspended' ? ' · suspended' : ''}',
              trailing: CpAmount(t.purse ?? 0),
              onTap: () => push(
                context,
                TeamAdminScreen(controller: controller, teamId: t.id),
              ),
            ),
        ]),
        if (s.members.any(
          (m) => m.watcher || m.status == 'suspended' || m.status == 'declined',
        )) ...[
          const Heading('Watchers and others'),
          ListCard([
            for (final m in s.members.where(
              (m) => m.watcher
                  ? m.status != 'waiting'
                  : m.status == 'suspended' || m.status == 'declined',
            ))
              RowItem(
                title: m.name,
                subtitle:
                    '${m.watcher ? 'Watching' : 'Owner of'} ${m.teamName}',
                trailing: Tag(m.status),
                onTap: () => memberSheet(context, controller, m),
              ),
          ]),
        ],
      ],
    ),
  );
}

class RecallScreen extends StatelessWidget {
  const RecallScreen({super.key, required this.controller});

  final RoomController controller;

  @override
  Widget build(BuildContext context) => RoomView(
    controller,
    builder: (context, s) => AppPage(
      title: 'Recall a player',
      subtitle: 'Held, unsold, sold or withdrawn',
      body: PlayerList(
        snapshot: s,
        row: (p) =>
            const {'held', 'unsold', 'sold', 'withdrawn'}.contains(p.status)
            ? playerRow(
                s,
                p,
                onTap: () => playerActions(context, controller, p),
              )
            : const SizedBox.shrink(),
      ),
    ),
  );
}

/// Waiting players in the order they will come up.
class QueueScreen extends StatelessWidget {
  const QueueScreen({super.key, required this.controller});

  final RoomController controller;

  @override
  Widget build(BuildContext context) => RoomView(
    controller,
    builder: (context, s) {
      final queue = s.queue;
      // Reordering stays within a set; sets have their own order.
      void place(Player p, int to) {
        final ids = [for (final x in queue.where((x) => x.set == p.set)) x.id]
          ..remove(p.id);
        ids.insert(to.clamp(0, ids.length), p.id);
        act(context, controller, 'order_players', {'players': ids});
      }

      return AppPage(
        title: 'Running order',
        subtitle:
            '${queue.length} waiting${s.orderLocked ? ' · locked for shuffling' : ''}',
        body: queue.isEmpty
            ? const EmptyState(
                '0',
                'Nobody is waiting',
                'Every player has been up.',
              )
            : ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: queue.length,
                itemBuilder: (context, i) {
                  final p = queue[i];
                  final inSet = queue.where((x) => x.set == p.set).toList();
                  final at = inSet.indexWhere((x) => x.id == p.id);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: CardBox(
                      padding: 0,
                      child: RowItem(
                        lead: Avatar('${i + 1}', size: 34),
                        title: p.name,
                        subtitle: s.set(p.set)?.name ?? 'No set',
                        onTap: () => push(
                          context,
                          PlayerProfileScreen(
                            controller: controller,
                            playerId: p.id,
                          ),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Move ${p.name} up',
                              icon: const Icon(Icons.keyboard_arrow_up),
                              onPressed: at == 0
                                  ? null
                                  : () => place(p, at - 1),
                            ),
                            IconButton(
                              tooltip: 'Move ${p.name} down',
                              icon: const Icon(Icons.keyboard_arrow_down),
                              onPressed: at == inSet.length - 1
                                  ? null
                                  : () => place(p, at + 1),
                            ),
                            IconButton(
                              tooltip: 'Skip ${p.name}',
                              icon: const Icon(Icons.low_priority),
                              onPressed: at == inSet.length - 1
                                  ? null
                                  : () => place(p, inSet.length),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
      );
    },
  );
}

class AcceleratedScreen extends StatefulWidget {
  const AcceleratedScreen({super.key, required this.controller});

  final RoomController controller;

  @override
  State<AcceleratedScreen> createState() => _AcceleratedScreenState();
}

class _AcceleratedScreenState extends State<AcceleratedScreen> {
  /// Starts with what the teams suggested.
  late final Set<String> _chosen = {
    ...widget.controller.snapshot!.shortlist.keys,
  };

  @override
  Widget build(BuildContext context) => RoomView(
    widget.controller,
    builder: (context, s) {
      final unsold = s.players.where((p) => p.status == 'unsold').toList()
        ..sort(
          (a, b) => (s.shortlist[b.id] ?? 0).compareTo(s.shortlist[a.id] ?? 0),
        );
      final chosen = [
        for (final p in unsold)
          if (_chosen.contains(p.id)) p.id,
      ];
      return AppPage(
        title: 'Accelerated round',
        subtitle: 'Unsold players, shorter clocks',
        footer: [
          ActionButton(
            'Start with ${chosen.length} players',
            onPressed: chosen.isEmpty
                ? null
                : () async {
                    if (await act(
                          context,
                          widget.controller,
                          'start_accelerated',
                          {'players': chosen},
                        ) &&
                        context.mounted) {
                      Navigator.of(context).pop();
                    }
                  },
          ),
          if (unsold.isNotEmpty)
            ActionButton.plain(
              'Choose all',
              onPressed: () =>
                  setState(() => _chosen.addAll(unsold.map((p) => p.id))),
            ),
        ],
        children: [
          if (unsold.isEmpty)
            const EmptyState(
              '0',
              'No unsold players',
              'There is nobody to bring back.',
            ),
          if (unsold.isNotEmpty)
            ListCard([
              for (final p in unsold)
                CheckboxListTile(
                  title: Text(p.name),
                  subtitle: Text(
                    '${p.roleName} · ${s.shortlist[p.id] ?? 0} teams suggest',
                  ),
                  value: _chosen.contains(p.id),
                  onChanged: (v) => setState(
                    () => v! ? _chosen.add(p.id) : _chosen.remove(p.id),
                  ),
                ),
            ]),
        ],
      );
    },
  );
}
