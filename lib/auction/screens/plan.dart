/// A team's private plan: targets, squad needs and budget.
library;

import 'package:material_ui/material_ui.dart';

import '../../design/app_colors.dart';
import '../../design/auction_ui.dart';
import '../../design/widgets.dart';
import '../data/models.dart';
import '../data/room_controller.dart';
import '../money.dart';
import 'common.dart';
import 'players.dart';

/// Players in the plan, whether or not they are still to be had.
List<Player> plannedPlayers(Snapshot s) =>
    s.players.where((p) => s.plans[p.id]?.planned ?? false).toList();

bool _stillOpen(Player p) => p.status != 'sold' && p.status != 'withdrawn';

/// The most a team still means to spend on its targets.
int heldForTargets(Snapshot s) =>
    plannedPlayers(s)
        .where(_stillOpen)
        .fold(0, (sum, p) => sum + (s.plans[p.id]!.target ?? 0));

/// Places left before the minimum squad.
int placesToMinimum(Snapshot s) {
  final squad = s.myTeamId == null ? 0 : s.squad(s.myTeamId!).length;
  return (s.rules.number('squad_min') - squad).clamp(0, 1000);
}

/// Points kept back to fill the places no target covers, at the lowest price.
int heldForSquad(Snapshot s) {
  final prices = s.rules.amounts('base_prices');
  if (prices.isEmpty) return 0;
  final covered = plannedPlayers(s).where(_stillOpen).length;
  final places = (placesToMinimum(s) - covered).clamp(0, 1000);
  return places * prices.reduce((a, b) => a < b ? a : b);
}

/// What is planned for one player, in a card.
class PlanSummary extends StatelessWidget {
  const PlanSummary({super.key, required this.snapshot, required this.plan});

  final Snapshot snapshot;
  final PlayerPlan plan;

  @override
  Widget build(BuildContext context) {
    final backup = snapshot.player(plan.backup);
    return ListCard([
      if (plan.priority != null)
        RowItem(
          title: 'Priority',
          trailing: Tag(priorityNames[plan.priority]!),
        ),
      if (plan.target != null)
        RowItem(title: 'The most to pay', trailing: CpAmount(plan.target!)),
      if (backup != null) RowItem(title: 'Backup', subtitle: backup.name),
      if (plan.note != null) RowItem(title: plan.note!),
      if (plan.priority == null &&
          plan.target == null &&
          backup == null &&
          plan.note == null)
        const RowItem(title: 'In your plan'),
    ]);
  }
}

enum _Part { targets, squad, budget }

class PlanScreen extends StatefulWidget {
  const PlanScreen({super.key, required this.controller});

  final RoomController controller;

  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends State<PlanScreen> {
  _Part _part = _Part.targets;

  RoomController get c => widget.controller;

  @override
  Widget build(BuildContext context) => RoomView(
    c,
    builder: (context, s) => AppPage(
      title: 'My plan',
      subtitle: 'Only your team sees this',
      trailing: s.myTeam?.purse == null
          ? null
          : CpAmount(s.myTeam!.purse!, size: 18, color: AppColors.accent),
      tabs: Segments(
        options: const {
          _Part.targets: 'Targets',
          _Part.squad: 'Squad',
          _Part.budget: 'Budget',
        },
        value: _part,
        onChanged: (p) => setState(() => _part = p),
      ),
      footer: [
        if (s.canBid && _part == _Part.targets)
          ActionButton('Add a player', onPressed: () => _add(s)),
        if (s.canBid && _part == _Part.squad)
          ActionButton.plain('Edit my numbers', onPressed: () => _numbers(s)),
      ],
      children: switch (_part) {
        _Part.targets => _targets(s),
        _Part.squad => _squad(s),
        _Part.budget => _budget(s),
      },
    ),
  );

  Future<void> _add(Snapshot s) async {
    final player = await askPlayer(
      context,
      s.players
          .where((p) => _stillOpen(p) && !(s.plans[p.id]?.planned ?? false))
          .toList(),
      'Add to your plan',
    );
    if (player != null && mounted) {
      await push(context, PlanPlayerScreen(controller: c, playerId: player.id));
    }
  }

  Future<void> _numbers(Snapshot s) async {
    final fields = {
      for (final role in roles.keys)
        role: TextEditingController(text: '${s.roleTargets[role] ?? 0}'),
    };
    final counts = await showSheet<Map<String, int>>(
      context,
      (sheet, _) => [
        Text('How many of each?', style: display(21)),
        for (final role in roles.keys)
          LabeledField(
            label: roles[role]!,
            controller: fields[role]!,
            keyboard: TextInputType.number,
          ),
        ActionButton(
          'Save',
          onPressed: () => Navigator.pop(sheet, {
            for (final role in roles.keys)
              role: (int.tryParse(fields[role]!.text.trim()) ?? 0).clamp(
                0,
                100,
              ),
          }),
        ),
      ],
    );
    if (counts != null && mounted) {
      await act(context, c, 'set_role_targets', counts);
    }
  }

  List<Widget> _targets(Snapshot s) {
    final planned = plannedPlayers(s);
    if (planned.isEmpty) {
      return const [
        EmptyState(
          '★',
          'No targets yet',
          'Add the players you want and the most you would pay.',
        ),
      ];
    }
    return [
      for (final MapEntry(key: priority, value: title)
          in priorityNames.entries) ...[
        if (planned.any(
          (p) => (s.plans[p.id]!.priority ?? 'want') == priority,
        )) ...[
          Heading(title),
          ListCard([
            for (final p in planned)
              if ((s.plans[p.id]!.priority ?? 'want') == priority)
                _target(s, p),
          ]),
        ],
      ],
    ];
  }

  Widget _target(Snapshot s, Player p) {
    final plan = s.plans[p.id]!;
    final missed = p.status == 'sold' && p.team != s.myTeamId;
    final backup = s.player(plan.backup);
    return RowItem(
      lead: Avatar(p.initials, photo: p.photoUrl),
      title: p.name,
      subtitle: missed
          ? 'Sold to ${s.team(p.team)?.name ?? 'another team'} for ${formatCp(p.price ?? 0)}'
          : [
              p.roleName,
              if (backup != null) 'backup: ${backup.name}',
              ?plan.note,
            ].join(' · '),
      trailing: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: 4,
        children: [
          if (plan.target != null) CpAmount(plan.target!, size: 14),
          if (missed)
            const Tag.bad('Missed')
          else if (p.team != null && p.team == s.myTeamId)
            const Tag.on('Yours')
          else
            statusTag(p),
        ],
      ),
      onTap: () =>
          push(context, PlayerProfileScreen(controller: c, playerId: p.id)),
    );
  }

  List<Widget> _squad(Snapshot s) {
    final squad = s.myTeamId == null ? <Player>[] : s.squad(s.myTeamId!);
    final waiting = plannedPlayers(s).where(_stillOpen);
    return [
      const Text(
        'Set how many of each role you want. The bars fill as you buy.',
        style: muted,
      ),
      CardBox(
        child: Column(
          spacing: 16,
          children: [
            for (final role in roles.keys)
              PlanBar(
                label: roles[role]!,
                have: squad.where((p) => p.role == role).length,
                of: s.roleTargets[role] ?? 0,
                note: () {
                  final n = waiting.where((p) => p.role == role).length;
                  return n == 0 ? null : '${plural(n, 'target')} still to come';
                }(),
              ),
          ],
        ),
      ),
      CardBox(
        child: Column(
          spacing: 16,
          children: [
            if (s.rules.on('foreign_on'))
              PlanBar(
                label: 'Foreign players',
                have: squad.where((p) => p.overseas).length,
                of: s.rules.number('foreign_max'),
              ),
            PlanBar(
              label: 'Squad size',
              have: squad.length,
              of: s.rules.number('squad_min'),
              note: 'Up to ${s.rules.number('squad_max')}',
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _budget(Snapshot s) {
    final purse = s.myTeam?.purse ?? 0;
    final targets = heldForTargets(s);
    final squad = heldForSquad(s);
    final free = purse - targets - squad;
    final places = placesToMinimum(s);
    Widget line(String label, int value, [double size = 18]) => Row(
      children: [
        Expanded(child: Text(label, style: muted)),
        CpAmount(value, size: size),
      ],
    );
    return [
      CardBox(
        child: Column(
          spacing: 10,
          children: [
            line('Purse now', purse, 22),
            line('Held for targets', targets),
            line('Held for minimum squad', squad),
            const Divider(height: 1),
            line('Free to spend', free < 0 ? 0 : free, 24),
          ],
        ),
      ),
      if (free < 0)
        const Callout.bad(
          'Over your purse',
          'Your targets add up to more than you have.',
        ),
      CardBox(
        child: Column(
          spacing: 14,
          children: [
            for (final MapEntry(key: priority, value: title)
                in priorityNames.entries)
              () {
                final amount = plannedPlayers(s)
                    .where(
                      (p) =>
                          _stillOpen(p) &&
                          (s.plans[p.id]!.priority ?? 'want') == priority,
                    )
                    .fold(0, (sum, p) => sum + (s.plans[p.id]!.target ?? 0));
                return PlanBar(
                  label: title,
                  value: purse == 0 ? 0 : amount / purse,
                  trailing: formatCp(amount),
                );
              }(),
          ],
        ),
      ),
      if (places > 0)
        Callout.good(
          'Per place',
          'About ${formatCp(purse ~/ places)} for each of the ${plural(places, 'place')} you still have to fill.',
        ),
    ];
  }
}

/// A labelled bar: either [have] out of [of], or a fraction with its own text.
class PlanBar extends StatelessWidget {
  const PlanBar({
    super.key,
    required this.label,
    this.have = 0,
    this.of = 0,
    this.value,
    this.trailing,
    this.note,
  });

  final String label;
  final int have;
  final int of;
  final double? value;
  final String? trailing;
  final String? note;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 5,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          Text(trailing ?? (of == 0 ? '$have' : '$have of $of'), style: muted),
        ],
      ),
      LinearProgressIndicator(
        value: (value ?? (of == 0 ? 0 : have / of)).clamp(0, 1).toDouble(),
        minHeight: 8,
        borderRadius: BorderRadius.circular(5),
        backgroundColor: AppColors.background,
        color: AppColors.primary,
        semanticsLabel: label,
      ),
      if (note != null) Text(note!, style: muted.copyWith(fontSize: 12)),
    ],
  );
}

/// Priority, price, backup and a note for one player.
class PlanPlayerScreen extends StatefulWidget {
  const PlanPlayerScreen({
    super.key,
    required this.controller,
    required this.playerId,
  });

  final RoomController controller;
  final String playerId;

  @override
  State<PlanPlayerScreen> createState() => _PlanPlayerScreenState();
}

class _PlanPlayerScreenState extends State<PlanPlayerScreen> {
  late final _plan = widget.controller.snapshot!.plans[widget.playerId];
  late String _priority = _plan?.priority ?? 'want';
  late String? _backup = _plan?.backup;
  late final _target = moneyController(_plan?.target);
  late final _note = TextEditingController(text: _plan?.note);

  RoomController get c => widget.controller;

  @override
  void dispose() {
    _target.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _send(Map<String, Object?> plan) async {
    if (await act(context, c, 'set_plan', {
          'player': widget.playerId,
          ...plan,
        }) &&
        mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _save() async {
    final text = _target.text.trim();
    final target = text.isEmpty ? null : parseCp(text);
    if (text.isNotEmpty && (target == null || target < 1)) {
      toast(context, 'Enter the most you would pay as an amount.');
      return;
    }
    await _send({
      'starred': true,
      'target': target,
      'note': _note.text,
      'priority': _priority,
      'backup': _backup,
    });
  }

  @override
  Widget build(BuildContext context) => RoomView(
    c,
    builder: (context, s) {
      final p = s.player(widget.playerId);
      if (p == null) {
        return const AppPage(
          title: 'My plan',
          children: [
            EmptyState('!', 'Removed', 'This player is no longer in the pool.'),
          ],
        );
      }
      final backup = s.player(_backup);
      return AppPage(
        title: p.name,
        subtitle: '${p.roleName} · base ${formatCp(p.basePrice)}',
        footer: [
          ActionButton('Save', onPressed: _save),
          if (_plan != null)
            ActionButton.danger(
              'Remove from plan',
              onPressed: () => _send({
                'starred': false,
                'target': null,
                'note': null,
                'priority': null,
                'backup': null,
              }),
            ),
        ],
        children: [
          const Heading('Priority'),
          Segments(
            options: priorityNames,
            value: _priority,
            onChanged: (v) => setState(() => _priority = v),
          ),
          MoneyField(label: 'The most I will pay', controller: _target),
          ListCard([
            RowItem(
              title: 'Backup if I miss out',
              subtitle: backup?.name ?? 'None chosen',
              trailing: backup == null
                  ? const Icon(Icons.chevron_right)
                  : IconButton(
                      tooltip: 'Clear backup',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => _backup = null),
                    ),
              onTap: () async {
                final chosen = await askPlayer(
                  context,
                  s.players
                      .where((x) => x.id != p.id && _stillOpen(x))
                      .toList(),
                  'Choose a backup',
                );
                if (chosen != null && mounted) {
                  setState(() => _backup = chosen.id);
                }
              },
            ),
          ]),
          LabeledField(label: 'Private note', controller: _note),
        ],
      );
    },
  );
}

/// How the price on the block compares with the plan, for the live screen.
List<Widget> planSupport(
  BuildContext context,
  RoomController c,
  Snapshot s,
  Player player,
  Lot lot,
) {
  final plan = s.plans[player.id];
  if (plan == null || !plan.planned) return const [];
  final target = plan.target;
  final purse = s.myTeam?.purse;
  final wanted = s.roleTargets[player.role] ?? 0;
  final have = s.myTeamId == null
      ? 0
      : s.squad(s.myTeamId!).where((p) => p.role == player.role).length;
  final past = target != null && lot.nextAmount > target;
  final backup = s.player(plan.backup);
  return [
    if (past)
      Callout(
        'Past your max of ${formatCp(target)}',
        'You can still bid. Only your team sees this.',
      )
    else
      CardBox(
        child: Column(
          spacing: 8,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              spacing: 8,
              children: [
                Tag.on(priorityNames[plan.priority ?? 'want']!),
                const Expanded(child: Text('Your plan', style: muted)),
                if (target != null)
                  Text('max ${formatCp(target)}', style: display(14)),
              ],
            ),
            if (target != null)
              LinearProgressIndicator(
                value: ((lot.price ?? 0) / target).clamp(0, 1).toDouble(),
                minHeight: 8,
                borderRadius: BorderRadius.circular(5),
                backgroundColor: AppColors.background,
                color: AppColors.primary,
                semanticsLabel: 'Price against your max',
              ),
            Text(
              [
                if (target != null)
                  '${formatCp(target - (lot.price ?? 0))} of room left',
                if (purse != null)
                  'you would keep ${formatCp(purse - lot.nextAmount)}',
                if (wanted > 0)
                  'fills ${roles[player.role]!.toLowerCase()} ${have + 1} of $wanted',
              ].join(' · '),
              style: muted,
            ),
          ],
        ),
      ),
    if (past && backup != null && _stillOpen(backup) && backup.id != player.id)
      ListCard([
        RowItem(
          lead: Avatar(backup.initials, photo: backup.photoUrl),
          title: 'Backup: ${backup.name}',
          subtitle: 'If you let this one go',
          trailing: s.plans[backup.id]?.target == null
              ? null
              : CpAmount(s.plans[backup.id]!.target!, size: 14),
          onTap: () => push(
            context,
            PlayerProfileScreen(controller: c, playerId: backup.id),
          ),
        ),
      ]),
  ];
}
