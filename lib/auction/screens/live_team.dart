/// A team or watcher during the auction. The bid bar stays put; tabs change.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/app_colors.dart';
import '../../design/auction_ui.dart';
import '../data/models.dart';
import '../data/room_controller.dart';
import '../money.dart';
import 'block.dart';
import 'common.dart';
import 'players.dart';
import 'results.dart';
import 'rules.dart';

enum _Tab { now, squad, teams, players, feed }

class TeamLiveScreen extends StatefulWidget {
  const TeamLiveScreen({super.key, required this.controller});

  final RoomController controller;

  @override
  State<TeamLiveScreen> createState() => _TeamLiveScreenState();
}

class _TeamLiveScreenState extends State<TeamLiveScreen> {
  _Tab _tab = _Tab.now;

  /// The amount tapped once, when bids need two taps.
  int? _armed;
  String? _wasLeading;
  Set<String>? _squad;
  String? _seenLot;
  int? _buzzed;

  /// The newest result already announced.
  int? _result;

  RoomController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    c.addListener(_alerts);
    _alerts();
  }

  @override
  void dispose() {
    c.removeListener(_alerts);
    super.dispose();
  }

  /// Outbid, a starred player coming up, and a player won.
  void _alerts() {
    final s = c.snapshot;
    if (s == null || s.myTeamId == null) return;
    final lot = s.openLot;
    final buzz = s.rules.on('alert');
    if (_wasLeading != null &&
        lot?.id == _wasLeading &&
        lot?.leader != s.myTeamId) {
      if (buzz) _alarm();
      _later('You were outbid');
    }
    _wasLeading = lot?.leader == s.myTeamId ? lot?.id : null;
    if (lot != null && lot.id != _seenLot) {
      _armed = null;
      if (_seenLot != null && (s.plans[lot.player]?.starred ?? false)) {
        if (buzz) _alarm();
        _later('A player you starred is up');
      }
      _seenLot = lot.id;
    }
    final result = s.events
        .where((e) => const {'sold', 'unsold', 'held'}.contains(e.kind))
        .firstOrNull;
    if (_result != null && result != null && result.id > _result!) {
      _later(result.message);
    }
    _result = result?.id ?? 0;
    final squad = s.squad(s.myTeamId!).map((p) => p.id).toSet();
    final won = _squad == null ? null : squad.difference(_squad!).firstOrNull;
    _squad = squad;
    if (won != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_celebrate(c.snapshot!.player(won)!));
      });
    }
  }

  void _alarm() {
    unawaited(HapticFeedback.heavyImpact());
    unawaited(Chime.instance.play());
  }

  void _later(String message) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) toast(context, message);
      });

  Future<void> _celebrate(Player p) => showSheet<void>(
    context,
    (sheet, _) => [
      const Center(child: Tag.on('YOURS')),
      Text(p.name, style: display(28), textAlign: TextAlign.center),
      Center(child: CpAmount(p.price ?? 0, size: 34)),
      ActionButton('Done', onPressed: () => Navigator.pop(sheet)),
    ],
  );

  void _tick(int left) {
    if (left <= 5 &&
        left != _buzzed &&
        c.snapshot!.rules.on('alert') &&
        c.snapshot!.canBid) {
      _buzzed = left;
      unawaited(HapticFeedback.selectionClick());
    }
  }

  Future<void> _bid(Lot lot, int amount) async {
    if (c.snapshot!.rules.on('confirm_bid') && _armed != amount) {
      setState(() => _armed = amount);
      return;
    }
    setState(() => _armed = null);
    await act(context, c, 'place_bid', {'lot': lot.id, 'amount': amount});
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      final s = c.snapshot!;
      final team = s.myTeam;
      return AppPage(
        title: team?.name ?? s.name,
        subtitle: s.watcher ? 'Watching · ${s.name}' : s.name,
        trailing: team?.purse == null
            ? null
            : CpAmount(team!.purse!, size: 18, color: AppColors.accent),
        tabs: Segments(
          options: const {
            _Tab.now: 'Now',
            _Tab.squad: 'Squad',
            _Tab.teams: 'Teams',
            _Tab.players: 'Players',
            _Tab.feed: 'Feed',
          },
          value: _tab,
          onChanged: (t) => setState(() => _tab = t),
        ),
        footer: team == null ? const [] : _bidBar(s, team),
        body: switch (_tab) {
          _Tab.now => _list(_now(s)),
          _Tab.squad => _list([
            _mini(s),
            ...squadView(context, c, s, s.myTeamId!),
          ]),
          _Tab.teams => _list([_mini(s), _teams(s)]),
          _Tab.players => PlayerList(
            snapshot: s,
            header: [
              _mini(s),
              ButtonRow([
                if (s.canBid)
                  ActionButton.plain(
                    'My plan',
                    onPressed: () =>
                        push(context, WatchlistScreen(controller: c)),
                  ),
                if (s.rules.text('upcoming') != 'none')
                  ActionButton.plain(
                    'Coming up',
                    onPressed: () =>
                        push(context, ComingUpScreen(controller: c)),
                  ),
                ActionButton.plain(
                  'Rules',
                  onPressed: () =>
                      push(context, RulesViewScreen(controller: c)),
                ),
              ]),
            ],
            row: (p) => playerRow(
              s,
              p,
              trailing: s.plans[p.id]?.starred ?? false
                  ? const Icon(Icons.star, semanticLabel: 'Starred')
                  : null,
              onTap: () => push(
                context,
                PlayerProfileScreen(controller: c, playerId: p.id),
              ),
            ),
          ),
          _Tab.feed => _list([_mini(s), ..._feed(s)]),
        },
      );
    },
  );

  Widget _list(List<Widget> children) =>
      ListView(padding: const EdgeInsets.all(16), children: spaced(children));

  /// The block in one line, so other tabs never lose sight of it.
  Widget _mini(Snapshot s) {
    final lot = s.openLot;
    if (lot == null) return const SizedBox.shrink();
    return CardBox(
      colour: AppColors.primary,
      padding: 12,
      onTap: () => setState(() => _tab = _Tab.now),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${s.onBlock?.name} · ${formatCp(lot.price ?? lot.basePrice)}',
              style: const TextStyle(
                color: AppColors.surface,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Countdown(
            controller: c,
            deadline: lot.endsAt,
            builder: (_, left) => Text(
              left == null ? '' : '${seconds(left)} s',
              style: display(20, AppColors.surface),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _now(Snapshot s) {
    final lot = s.openLot;
    final player = s.onBlock;
    final mine = s.myTeam;
    final frozen = mine?.frozen ?? false;
    final announcement = s.events
        .where((e) => e.kind == 'announce')
        .firstOrNull;
    final common = [
      if (c.problem != null)
        const Callout(
          'Connection lost',
          'Reconnecting. The price below may be out of date.',
        ),
      if (s.practice) const Callout('Practice run', 'Nothing here counts.'),
      if (frozen)
        const Callout.bad(
          'Your team is frozen',
          'You cannot bid until the auctioneer releases you.',
        ),
      if (s.paused && s.breakEndsAt == null)
        const Callout('Paused', 'The auctioneer has paused the auction.'),
      if (announcement != null &&
          s.serverNow.difference(announcement.at).inMinutes < 3)
        Callout.good('From the auctioneer', announcement.message),
      if (s.breakEndsAt != null)
        BreakCard(controller: c, until: s.breakEndsAt!),
      if (s.watcher)
        const Text(
          'You are watching. Only your team owner can bid.',
          style: muted,
        ),
    ];
    if (lot == null || player == null) {
      final last = s.events
          .where(
            (e) =>
                const {'sold', 'unsold', 'held', 'withdrawn'}.contains(e.kind),
          )
          .firstOrNull;
      return [
        ...common,
        if (last != null) Callout.good('Last result', last.message),
        const EmptyState(
          '…',
          'Next player soon',
          'The auctioneer puts up the next player.',
        ),
        if (s.queue.isNotEmpty) ...[
          const Heading('Coming up'),
          ListCard([
            for (final p in s.queue.take(5))
              RowItem(
                lead: Avatar(p.initials, photo: p.photoUrl),
                title: p.name,
                subtitle: '${p.roleName} · ${formatCp(p.basePrice)}',
                onTap: () => push(
                  context,
                  PlayerProfileScreen(controller: c, playerId: p.id),
                ),
              ),
          ]),
        ],
        ..._shortlistPrompt(s),
      ];
    }
    final target = s.plans[player.id]?.target;
    return [
      ...common,
      ..._rtmPrompt(s, lot),
      PlayerCard(
        snapshot: s,
        player: player,
        onTap: () => push(
          context,
          PlayerProfileScreen(controller: c, playerId: player.id),
        ),
      ),
      PriceCard(controller: c, snapshot: s, onTick: _tick),
      if (target != null && lot.nextAmount > target)
        Callout(
          'Past your target of ${formatCp(target)}',
          'You can still bid. Only your team sees this.',
        )
      else if (target != null)
        Text('Your target: ${formatCp(target)}', style: muted),
      if (lot.bids.isNotEmpty) ...[
        const Heading('Bids'),
        BidList(snapshot: s, lot: lot),
      ],
      if (s.queue.isNotEmpty) Text('Next: ${s.queue.first.name}', style: muted),
    ];
  }

  List<Widget> _shortlistPrompt(Snapshot s) {
    if (!s.canBid ||
        !s.rules.on('accel_on') ||
        s.rules.text('accel_picker') != 'teams') {
      return const [];
    }
    if (!s.players.any((p) => p.status == 'unsold')) return const [];
    return [
      ActionButton.plain(
        'Suggest unsold players',
        onPressed: () => push(context, ShortlistScreen(controller: c)),
      ),
    ];
  }

  List<Widget> _rtmPrompt(Snapshot s, Lot lot) {
    if (lot.status == 'open') return const [];
    final mine = s.myTeamId;
    final matcher = s.team(lot.rtmTeam)?.name ?? 'The previous team';
    final price = formatCp(lot.price ?? 0);
    Widget prompt(String title, String message, List<Widget> buttons) =>
        CardBox(
          colour: AppColors.warningContainer,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: spaced([
              Text(title, style: display(19, AppColors.warning)),
              Text(message, style: const TextStyle(color: AppColors.warning)),
              Countdown(
                controller: c,
                deadline: lot.endsAt,
                builder: (_, left) => left == null
                    ? const SizedBox.shrink()
                    : Text(
                        '${seconds(left)} seconds left',
                        style: display(16, AppColors.warning),
                      ),
              ),
              ...buttons,
            ]),
          ),
        );
    final canAct = s.canBid && !s.paused;
    if (lot.status == 'rtm' && canAct && lot.rtmTeam == mine) {
      return [
        prompt(
          'Right to Match',
          'You can keep this player by matching $price. Use one of ${s.myTeam?.rtmLeft ?? 0} cards?',
          [
            ActionButton(
              'Use a card',
              onPressed: () => act(context, c, 'rtm_decide', {
                'lot': lot.id,
                'use_card': true,
              }),
            ),
            ActionButton.plain(
              'Let them go',
              onPressed: () => act(context, c, 'rtm_decide', {
                'lot': lot.id,
                'use_card': false,
              }),
            ),
          ],
        ),
      ];
    }
    if (lot.status == 'rtm_raise' && canAct && lot.leader == mine) {
      return [
        prompt(
          '$matcher wants to match',
          'You lead at $price. You may raise once.',
          [
            ActionButton(
              'Raise the price',
              onPressed: () async {
                final amount = await askAmount(
                  context,
                  'Your final price',
                  initial: lot.nextAmount,
                  action: 'Raise',
                );
                if (amount != null && mounted) {
                  await act(context, c, 'rtm_raise', {
                    'lot': lot.id,
                    'amount': amount,
                  });
                }
              },
            ),
            ActionButton.plain(
              'Keep $price',
              onPressed: () =>
                  act(context, c, 'rtm_raise', {'lot': lot.id, 'amount': null}),
            ),
          ],
        ),
      ];
    }
    if (lot.status == 'rtm_match' && canAct && lot.rtmTeam == mine) {
      return [
        prompt(
          'Match $price?',
          'Take the player at this price, or let them go.',
          [
            ActionButton(
              'Match and take',
              onPressed: () =>
                  act(context, c, 'rtm_match', {'lot': lot.id, 'take': true}),
            ),
            ActionButton.plain(
              'Pass',
              onPressed: () =>
                  act(context, c, 'rtm_match', {'lot': lot.id, 'take': false}),
            ),
          ],
        ),
      ];
    }
    return [
      Callout('Right to Match', switch (lot.status) {
        'rtm' => '$matcher is deciding.',
        'rtm_raise' => 'The highest bidder may raise once.',
        'rtm_match' => '$matcher decides whether to match.',
        _ => 'Decided. Waiting for the auctioneer.',
      }),
    ];
  }

  /// Purse limits and the one button that bids.
  List<Widget> _bidBar(Snapshot s, Team team) {
    final squad = s.squad(team.id);
    final facts = Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: 12,
      children: [
        Text(
          'Max bid ${team.maxBid == null ? '-' : formatCp(team.maxBid!)}',
          style: display(14),
        ),
        Text(
          [
            '${squad.length} / ${s.rules.number('squad_max')} squad',
            if (s.rules.on('foreign_on'))
              '${squad.where((p) => p.overseas).length} / ${s.rules.number('foreign_max')} foreign',
          ].join(' · '),
          style: muted.copyWith(fontSize: 12),
        ),
      ],
    );
    final lot = s.openLot;
    if (!s.canBid || lot == null || lot.status != 'open') return [facts];
    final leading = lot.leader == team.id;
    final amount = lot.nextAmount;
    return [
      facts,
      Countdown(
        controller: c,
        deadline: lot.endsAt,
        builder: (_, left) {
          final reason = s.paused
              ? 'Paused'
              : lot.closed || left == Duration.zero
              ? 'Time is up'
              : leading
              ? 'You are leading'
              : switch (lot.blocked) {
                  null => null,
                  'frozen' => 'Your team is frozen',
                  'over_purse' => 'Not enough points',
                  'reserve' => 'Held for your minimum squad',
                  'squad_full' => 'Your squad is full',
                  'foreign_limit' => 'Foreign player limit reached',
                  'u19_limit' => 'U19 limit reached',
                  'over_cap' => 'Above the price cap',
                  _ => 'You cannot bid on this player',
                };
          final offline = c.problem != null;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              ActionButton(
                reason ??
                    '${_armed == amount ? 'Tap again to bid' : 'Bid'} ${formatCp(amount)}',
                onPressed: reason != null || offline || c.busy
                    ? null
                    : () => _bid(lot, amount),
              ),
              if (reason == null && !offline && s.rules.on('jump_bids'))
                ActionButton.plain(
                  'Bid more',
                  onPressed: () async {
                    final jump = await askAmount(
                      context,
                      'Your bid',
                      initial: amount,
                      action: 'Bid',
                    );
                    if (jump != null && mounted) {
                      await act(context, c, 'place_bid', {
                        'lot': lot.id,
                        'amount': jump,
                      });
                    }
                  },
                ),
            ],
          );
        },
      ),
    ];
  }

  Widget _teams(Snapshot s) => ListCard([
    for (final t in s.teams)
      RowItem(
        lead: Avatar(t.shortCode, colour: teamColour(t.colour)),
        title: t.id == s.myTeamId ? '${t.name} (you)' : t.name,
        subtitle: t.purse == null
            ? 'Hidden by the auctioneer'
            : [
                '${s.squad(t.id).length} of ${s.rules.number('squad_max')}',
                if (s.rules.on('rtm_on')) '${t.rtmLeft ?? 0} RTM cards',
              ].join(' · '),
        trailing: t.purse == null ? null : CpAmount(t.purse!, size: 14),
        onTap: t.purse == null
            ? null
            : () => push(context, TeamSquadScreen(controller: c, teamId: t.id)),
      ),
  ]);

  List<Widget> _feed(Snapshot s) => [
    if (s.events.isEmpty)
      const EmptyState(
        '0',
        'Nothing yet',
        'Sales and announcements appear here.',
      )
    else
      EventList(events: s.events),
  ];
}

/// Players a team wants to see again.
class ShortlistScreen extends StatefulWidget {
  const ShortlistScreen({super.key, required this.controller});

  final RoomController controller;

  @override
  State<ShortlistScreen> createState() => _ShortlistScreenState();
}

class _ShortlistScreenState extends State<ShortlistScreen> {
  late final Set<String> _chosen = {
    ...widget.controller.snapshot!.shortlist.keys,
  };

  @override
  Widget build(BuildContext context) => RoomView(
    widget.controller,
    builder: (context, s) {
      final unsold = s.players.where((p) => p.status == 'unsold').toList();
      return AppPage(
        title: 'Suggest players',
        subtitle: 'For the accelerated round',
        footer: [
          ActionButton(
            'Send to the auctioneer',
            onPressed: () async {
              if (await act(context, widget.controller, 'set_shortlist', {
                    'players': _chosen.toList(),
                  }) &&
                  context.mounted) {
                Navigator.of(context).pop();
              }
            },
          ),
        ],
        children: [
          if (unsold.isEmpty)
            const EmptyState(
              '0',
              'No unsold players',
              'There is nothing to suggest.',
            ),
          if (unsold.isNotEmpty)
            ListCard([
              for (final p in unsold)
                CheckboxListTile(
                  title: Text(p.name),
                  subtitle: Text('${p.roleName} · ${formatCp(p.basePrice)}'),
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

/// The players still to come, as far as the auctioneer lets teams see.
class ComingUpScreen extends StatelessWidget {
  const ComingUpScreen({super.key, required this.controller});

  final RoomController controller;

  @override
  Widget build(BuildContext context) => RoomView(
    controller,
    builder: (context, s) => AppPage(
      title: 'Coming up',
      subtitle: s.rules.text('upcoming') == 'set'
          ? 'The current set'
          : 'In running order',
      children: [
        if (s.queue.isEmpty)
          const EmptyState(
            '0',
            'Nothing to show',
            'No player is waiting in this set.',
          ),
        if (s.queue.isNotEmpty)
          ListCard([
            for (var i = 0; i < s.queue.length; i++)
              RowItem(
                lead: Avatar('${i + 1}', size: 34),
                title: s.queue[i].name,
                subtitle:
                    '${s.queue[i].roleName} · ${formatCp(s.queue[i].basePrice)}',
                trailing: s.plans[s.queue[i].id]?.starred ?? false
                    ? const Icon(Icons.star, semanticLabel: 'Starred')
                    : null,
                onTap: () => push(
                  context,
                  PlayerProfileScreen(
                    controller: controller,
                    playerId: s.queue[i].id,
                  ),
                ),
              ),
          ]),
      ],
    ),
  );
}
