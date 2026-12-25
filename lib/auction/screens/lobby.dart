/// Before the auction: the auctioneer's lobby and the team's waiting room.
library;

import '../../feedback/sound_button.dart';

import 'package:material_ui/material_ui.dart';

import '../../design/app_colors.dart';
import '../../design/auction_ui.dart';
import '../../design/widgets.dart';
import '../data/models.dart';
import '../data/room_controller.dart';
import '../money.dart';
import 'common.dart';
import 'players.dart';
import 'rules.dart';

class LobbyScreen extends StatelessWidget {
  const LobbyScreen({super.key, required this.controller});

  final RoomController controller;

  Snapshot get s => controller.snapshot!;

  /// What would stop or spoil the start.
  List<String> get _warnings {
    final enabled = s.members
        .where((m) => !m.watcher && m.status == 'enabled')
        .length;
    final min = s.rules.number('min_teams');
    return [
      if (s.players.isEmpty) 'Add players before starting.',
      if (enabled < min) 'Enable at least $min teams.',
      ..._purseWarnings,
    ];
  }

  List<String> get _purseWarnings {
    final prices = s.rules.amounts('base_prices');
    final needed = prices.isEmpty
        ? 0
        : s.rules.number('squad_min') * prices.reduce((a, b) => a < b ? a : b);
    return [
      for (final t in s.teams)
        if ((t.purse ?? 0) < needed)
          '${t.name} cannot fill a squad of ${s.rules.number('squad_min')} with ${formatCp(t.purse ?? 0)}.',
    ];
  }

  @override
  Widget build(BuildContext context) {
    final waiting = s.members.where((m) => m.status == 'waiting').toList();
    final warnings = _warnings;
    return AppPage(
      title: s.name,
      trailing: const SoundButton(),
      subtitle:
          'Lobby · ${plural(s.teams.length, 'team')} · ${plural(s.players.length, 'player')}',
      footer: [
        if (warnings.isNotEmpty)
          Text(warnings.first, style: muted, textAlign: TextAlign.center),
        ButtonRow([
          ActionButton.plain(
            'Players',
            onPressed: () =>
                push(context, PlayerPoolScreen(controller: controller)),
          ),
          ActionButton.plain(
            'Rules',
            onPressed: () => push(context, RulesScreen(controller: controller)),
          ),
        ]),
        ActionButton(
          'Ready to start',
          onPressed: () => push(
            context,
            StartScreenView(controller: controller, lobby: this),
          ),
        ),
      ],
      children: [
        CardBox(
          colour: AppColors.primary,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                s.locked ? 'Joining is closed' : 'Joining code',
                style: const TextStyle(color: AppColors.onDarkMuted),
              ),
              SelectableText(
                s.code ?? '',
                style: display(30, AppColors.accent),
              ),
              Wrap(
                alignment: WrapAlignment.start,
                children: [
                  _codeAction(
                    'Copy',
                    () => copyText(context, s.code ?? '', 'Code copied'),
                  ),
                  _codeAction(
                    s.locked ? 'Open joining' : 'Close joining',
                    () => act(context, controller, 'set_room_access', {
                      'locked': !s.locked,
                    }),
                  ),
                  _codeAction(
                    'New code',
                    () => act(context, controller, 'set_room_access', {
                      'new_code': true,
                    }),
                  ),
                ],
              ),
            ],
          ),
        ),
        for (final warning in _purseWarnings)
          Callout('Purse too small', warning),
        if (controller.problem != null)
          Callout(
            'Connection lost',
            'Trying again. This list may be out of date.',
          ),
        if (waiting.isNotEmpty) ...[
          Row(
            children: [
              Expanded(child: Heading('Waiting (${waiting.length})')),
              TextButton(
                onPressed: () => act(context, controller, 'enable_all'),
                child: const Text('Enable all'),
              ),
            ],
          ),
          ListCard([
            for (final m in waiting)
              RowItem(
                lead: Avatar(initialsOf(m.name)),
                title: m.name,
                subtitle: m.watcher
                    ? 'Wants to watch ${m.teamName}'
                    : 'Team: ${m.teamName}',
                trailing: const Tag.warn('Waiting'),
                onTap: () => _memberSheet(context, m),
              ),
          ]),
        ],
        const Heading('Teams'),
        if (s.teams.isEmpty)
          const EmptyState(
            '0',
            'No teams yet',
            'Share the joining code. Each team asks to join and you enable it.',
          )
        else
          ListCard([
            for (final t in s.teams)
              RowItem(
                lead: Avatar(t.shortCode, colour: teamColour(t.colour)),
                title: t.name,
                subtitle: t.owner == null
                    ? 'No owner'
                    : '${t.owner} · ${t.online ? 'online' : 'offline'}',
                trailing: CpAmount(t.purse ?? 0),
                onTap: () => push(
                  context,
                  TeamAdminScreen(controller: controller, teamId: t.id),
                ),
              ),
          ]),
        ..._others(context),
        ActionButton.danger(
          'Cancel this auction',
          onPressed: () async {
            if (await confirm(
                  context,
                  'Cancel this auction?',
                  'Everyone loses access. This cannot be undone.',
                  'Cancel auction',
                  danger: true,
                ) &&
                context.mounted) {
              await act(context, controller, 'cancel_room');
            }
          },
        ),
      ],
    );
  }

  /// Watchers, and anyone suspended or declined.
  List<Widget> _others(BuildContext context) {
    final others = s.members
        .where(
          (m) => m.status != 'waiting' && (m.watcher || m.status != 'enabled'),
        )
        .toList();
    if (others.isEmpty) return const [];
    return [
      const Heading('Watchers and others'),
      ListCard([
        for (final m in others)
          RowItem(
            lead: Avatar(initialsOf(m.name)),
            title: m.name,
            subtitle: '${m.watcher ? 'Watching' : 'Owner of'} ${m.teamName}',
            trailing: m.status == 'enabled'
                ? const Tag('Watcher')
                : Tag.bad(m.status),
            onTap: () => _memberSheet(context, m),
          ),
      ]),
    ];
  }

  Widget _codeAction(String label, VoidCallback onTap) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      foregroundColor: AppColors.surface,
      padding: const EdgeInsets.only(right: 16),
    ),
    child: Text(label),
  );

  Future<void> _memberSheet(BuildContext context, Member m) =>
      memberSheet(context, controller, m);
}

/// Enable, decline, suspend or remove one person.
Future<void> memberSheet(
  BuildContext context,
  RoomController c,
  Member m,
) async {
  final s = c.snapshot!;
  final purse = moneyController(s.rules.number('purse'));
  // A team that has lost its owner keeps its squad and purse for the next one.
  final takeable = s.teams
      .where((t) => t.id != m.team && t.owner == null)
      .toList();
  String? takeOver;
  String? error;
  final funded = s.points.any((p) => p.team == m.team);
  await showSheet<void>(context, (sheet, setState) {
    Future<void> run(String function, Map<String, Object?> args) async {
      Navigator.pop(sheet);
      await act(context, c, function, args);
    }

    return [
      Text(m.name, style: display(21)),
      Text(m.watcher ? 'Watcher for ${m.teamName}' : m.teamName, style: muted),
      if (m.status == 'waiting') ...[
        if (!m.watcher && takeable.isNotEmpty) ...[
          const Heading('Give them an existing team'),
          Chips(
            options: {for (final t in takeable) t.id: t.name},
            selected: {?takeOver},
            onTap: (id) =>
                setState(() => takeOver = takeOver == id ? null : id),
          ),
        ],
        if (!m.watcher && takeOver == null && !funded)
          MoneyField(label: 'Opening purse', controller: purse, error: error),
        ActionButton(
          m.watcher ? 'Allow watching' : 'Enable team',
          onPressed: () {
            final amount = m.watcher || takeOver != null || funded
                ? null
                : parseCp(purse.text);
            if (!m.watcher && takeOver == null && !funded && amount == null) {
              setState(() => error = 'Enter an amount');
              return;
            }
            run('enable_member', {
              'member': m.id,
              'purse': amount,
              'take_over': takeOver,
            });
          },
        ),
        ActionButton.danger(
          'Decline',
          onPressed: () =>
              run('set_member_status', {'member': m.id, 'status': 'declined'}),
        ),
      ] else ...[
        if (m.status == 'enabled')
          ActionButton.plain(
            'Suspend',
            onPressed: () => run('set_member_status', {
              'member': m.id,
              'status': 'suspended',
            }),
          ),
        if (m.status == 'suspended')
          ActionButton(
            'Let them back in',
            onPressed: () =>
                run('set_member_status', {'member': m.id, 'status': 'enabled'}),
          ),
        ActionButton.danger(
          'Remove',
          onPressed: () =>
              run('set_member_status', {'member': m.id, 'status': 'removed'}),
        ),
      ],
      ActionButton.plain('Close', onPressed: () => Navigator.pop(sheet)),
    ];
  });
}

/// One team: owner, purse, points history and squad.
class TeamAdminScreen extends StatelessWidget {
  const TeamAdminScreen({
    super.key,
    required this.controller,
    required this.teamId,
  });

  final RoomController controller;
  final String teamId;

  @override
  Widget build(BuildContext context) => RoomView(
    controller,
    builder: (context, s) {
      final t = s.team(teamId);
      if (t == null) {
        return const AppPage(
          title: 'Team',
          children: [EmptyState('!', 'Gone', 'This team no longer exists.')],
        );
      }
      final owner = s.members.where((m) => m.id == t.ownerMember).firstOrNull;
      final history = s.points.where((p) => p.team == teamId).toList();
      return AppPage(
        title: t.name,
        subtitle: t.owner ?? 'No owner',
        trailing: CpAmount(t.purse ?? 0, size: 18, color: AppColors.accent),
        footer: [
          ActionButton(
            'Adjust points',
            onPressed: () => adjustPoints(context, controller, t),
          ),
          if (owner != null)
            ActionButton.plain(
              'Manage ${owner.name}',
              onPressed: () => memberSheet(context, controller, owner),
            ),
        ],
        children: [
          if (t.frozen)
            const Callout(
              'Frozen',
              'This team cannot bid until you release it.',
            ),
          StatRow([
            ('Squad', '${s.squad(t.id).length}'),
            ('Max bid', formatCp(t.maxBid ?? 0)),
            if (s.rules.on('rtm_on')) ('RTM cards', '${t.rtmLeft ?? 0}'),
          ]),
          if (s.squad(t.id).isNotEmpty) ...[
            const Heading('Squad'),
            ListCard([
              for (final p in s.squad(t.id))
                RowItem(
                  title: p.name,
                  subtitle: p.roleName,
                  trailing: CpAmount(p.price ?? 0),
                ),
            ]),
          ],
          const Heading('Points history'),
          ListCard([
            for (final p in history)
              RowItem(
                title: switch (p.kind) {
                  'grant' => 'Opening purse',
                  'adjust' => p.reason ?? 'Adjustment',
                  'refund' => 'Refund: ${p.reason ?? ''}',
                  'retention' => p.reason ?? 'Retention',
                  _ => 'Bought ${p.reason ?? ''}',
                },
                trailing: Text(
                  '${p.amount > 0 ? '+' : '−'}${formatCp(p.amount.abs())}',
                  style: display(14),
                ),
              ),
          ]),
        ],
      );
    },
  );
}

Future<void> adjustPoints(BuildContext context, RoomController c, Team t) {
  final amount = TextEditingController();
  final reason = TextEditingController();
  var add = true;
  String? amountError, reasonError;
  return showSheet<void>(
    context,
    (sheet, setState) => [
      Text('${t.name}: points', style: display(21)),
      Segments(
        options: const {true: 'Add', false: 'Deduct'},
        value: add,
        onChanged: (v) => setState(() => add = v),
      ),
      MoneyField(label: 'Amount', controller: amount, error: amountError),
      LabeledField(label: 'Reason', controller: reason, error: reasonError),
      ActionButton(
        'Save',
        onPressed: () async {
          final value = parseCp(amount.text);
          setState(() {
            amountError = value == null || value == 0
                ? 'Enter an amount'
                : null;
            reasonError = reason.text.trim().isEmpty ? 'Give a reason' : null;
          });
          if ((amountError ?? reasonError) != null) return;
          Navigator.pop(sheet);
          await act(context, c, 'adjust_points', {
            'team': t.id,
            'amount': add ? value : -value!,
            'reason': reason.text.trim(),
          });
        },
      ),
      ActionButton.plain('Cancel', onPressed: () => Navigator.pop(sheet)),
    ],
  );
}

/// Start the auction, or practise first.
class StartScreenView extends StatelessWidget {
  const StartScreenView({
    super.key,
    required this.controller,
    required this.lobby,
  });

  final RoomController controller;
  final LobbyScreen lobby;

  @override
  Widget build(BuildContext context) => RoomView(
    controller,
    builder: (context, s) {
      final warnings = lobby._warnings;
      return AppPage(
        title: 'Ready to start',
        subtitle: s.name,
        footer: [
          ActionButton(
            'Start auction',
            onPressed: () => act(context, controller, 'start_auction'),
          ),
          ActionButton.plain(
            'Practice run',
            onPressed: () => act(context, controller, 'start_practice'),
          ),
        ],
        children: [
          ListCard([
            RowItem(
              title: 'Teams enabled',
              trailing: Text(
                '${s.members.where((m) => !m.watcher && m.status == 'enabled').length}',
              ),
            ),
            RowItem(title: 'Players', trailing: Text('${s.players.length}')),
            RowItem(title: 'Sets', trailing: Text('${s.sets.length}')),
          ]),
          for (final w in warnings) Callout('Check this', w),
          const Text(
            'A practice run works like the real auction. Ending it puts every purse and player back.',
            style: muted,
          ),
        ],
      );
    },
  );
}

/// What a team or watcher sees before the start.
class TeamLobbyScreen extends StatelessWidget {
  const TeamLobbyScreen({super.key, required this.controller});

  final RoomController controller;

  @override
  Widget build(BuildContext context) {
    final s = controller.snapshot!;
    final mine = s.myTeam;
    final retained = mine == null ? const <Player>[] : s.squad(mine.id);
    return AppPage(
      title: mine?.name ?? s.name,
      subtitle: s.watcher ? 'Watching · ${s.name}' : s.name,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (mine?.purse != null)
            CpAmount(mine!.purse!, size: 18, color: AppColors.accent),
          const SoundButton(),
        ],
      ),
      footer: [
        ButtonRow([
          ActionButton.plain(
            'Rules',
            onPressed: () =>
                push(context, RulesViewScreen(controller: controller)),
          ),
          ActionButton(
            'Players',
            onPressed: () =>
                push(context, PlayerPoolScreen(controller: controller)),
          ),
        ]),
        if (s.canBid)
          ActionButton.plain(
            'My plan',
            onPressed: () =>
                push(context, WatchlistScreen(controller: controller)),
          ),
      ],
      children: [
        if (controller.problem != null)
          const Callout('Connection lost', 'Trying again.'),
        if (s.scheduledAt != null &&
            controller.until(s.scheduledAt!) > Duration.zero)
          Countdown(
            controller: controller,
            deadline: s.scheduledAt,
            builder: (_, left) {
              final t = seconds(left ?? Duration.zero);
              String two(int v) => v.toString().padLeft(2, '0');
              return Center(
                child: Text(
                  'Starts in ${t >= 86400 ? '${t ~/ 86400} d ' : ''}${two(t ~/ 3600 % 24)}:${two(t ~/ 60 % 60)}:${two(t % 60)}',
                  style: display(22),
                ),
              );
            },
          ),
        Callout(
          'Waiting for the start',
          s.scheduledAt == null
              ? 'The auctioneer starts the auction.'
              : 'Planned for ${dateText(s.scheduledAt!)}.',
          colour: AppColors.successContainer,
          ink: AppColors.primary,
        ),
        Heading(
          'Teams joined (${s.teams.length} of ${s.rules.number('max_teams')})',
        ),
        ListCard([
          for (final t in s.teams)
            RowItem(
              lead: Avatar(t.shortCode, colour: teamColour(t.colour)),
              title: t.name,
              subtitle: t.id == s.myTeamId
                  ? 'Your team'
                  : (t.online ? 'Online' : 'Offline'),
              trailing: t.purse == null ? null : CpAmount(t.purse!),
            ),
        ]),
        if (retained.isNotEmpty) ...[
          const Heading('Retained players'),
          ListCard([
            for (final p in retained)
              RowItem(
                title: p.name,
                subtitle: p.roleName,
                trailing: CpAmount(p.price ?? 0),
              ),
          ]),
        ],
        if (s.canBid && mine != null)
          ActionButton.plain(
            'Change team name or colour',
            onPressed: () => _identity(context, mine),
          ),
      ],
    );
  }

  Future<void> _identity(BuildContext context, Team t) {
    final name = TextEditingController(text: t.name);
    final short = TextEditingController(text: t.shortCode);
    var colour = t.colour;
    return showSheet<void>(
      context,
      (sheet, setState) => [
        Text('Your team', style: display(21)),
        LabeledField(label: 'Team name', controller: name),
        LabeledField(label: 'Short code', controller: short),
        Chips(
          options: const {
            '#B7F34A': 'Lime',
            '#3B82C4': 'Blue',
            '#E8893A': 'Orange',
            '#7A5CC0': 'Purple',
            '#C4453B': 'Red',
            '#1F9E89': 'Teal',
          },
          selected: {colour},
          onTap: (v) => setState(() => colour = v),
        ),
        ActionButton(
          'Save',
          onPressed: () async {
            Navigator.pop(sheet);
            await act(context, controller, 'set_team', {
              'team': t.id,
              'name': name.text,
              'short_code': short.text,
              'colour': colour,
            });
          },
        ),
      ],
    );
  }
}
