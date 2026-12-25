/// Squads, top buys, unsold players, the log and exports.
library;

import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../design/app_colors.dart';
import '../../design/auction_ui.dart';
import '../data/models.dart';
import '../data/room_controller.dart';
import '../money.dart';
import '../sheet/player_sheet.dart';
import 'common.dart';
import 'players.dart';

/// The text a person shares after the auction.
String summaryText(Snapshot s) {
  final out = StringBuffer('${s.name}: results\n');
  for (final t in s.teams) {
    final squad = s.squad(t.id);
    final spent = squad.fold(0, (sum, p) => sum + (p.price ?? 0));
    out.writeln(
      '\n${t.name} (${plural(squad.length, 'player')}, spent ${formatCp(spent)})',
    );
    for (final p in squad) {
      out.writeln('  ${p.name} - ${formatCp(p.price ?? 0)}');
    }
  }
  return out.toString();
}

/// A squad with what is left to fill, for the tab and the team screen.
List<Widget> squadView(
  BuildContext context,
  RoomController c,
  Snapshot s,
  String teamId,
) {
  final squad = s.squad(teamId)
    ..sort((a, b) => (b.price ?? 0).compareTo(a.price ?? 0));
  int count(String role) => squad.where((p) => p.role == role).length;
  final needed = <String>[
    if (squad.length < s.rules.number('squad_min'))
      '${s.rules.number('squad_min') - squad.length} more players',
    if (s.rules.on('role_min_on'))
      for (final (role, key) in const [
        ('batter', 'min_batter'),
        ('bowler', 'min_bowler'),
        ('allrounder', 'min_allrounder'),
        ('keeper', 'min_keeper'),
      ])
        if (count(role) < s.rules.number(key))
          '${s.rules.number(key) - count(role)} ${roles[role]!.toLowerCase()}',
    if (s.rules.on('u19_on') &&
        squad.where((p) => p.u19).length < s.rules.number('u19_min'))
      '${s.rules.number('u19_min') - squad.where((p) => p.u19).length} U19',
  ];
  return [
    StatRow([
      ('Batters', '${count('batter')}'),
      ('Bowlers', '${count('bowler')}'),
      ('All-round', '${count('allrounder')}'),
      ('Keepers', '${count('keeper')}'),
    ]),
    if (needed.isNotEmpty)
      Callout(
        'Still needed',
        needed.join(', '),
        colour: AppColors.surface,
        ink: AppColors.primary,
      ),
    if (squad.isEmpty)
      const EmptyState(
        '0',
        'No players yet',
        'Players bought or retained appear here.',
      )
    else
      ListCard([
        for (final p in squad)
          RowItem(
            lead: Avatar(p.initials, photo: p.photoUrl),
            title: p.name,
            subtitle: switch (p.acquired) {
              'retained' => 'Retained',
              'rtm' => 'Right to Match',
              'assigned' => 'Assigned',
              _ => 'Bought',
            },
            trailing: CpAmount(p.price ?? 0, size: 14),
            onTap: () => push(
              context,
              PlayerProfileScreen(controller: c, playerId: p.id),
            ),
          ),
      ]),
    if (teamId == s.myTeamId && s.points.isNotEmpty) ...[
      const Heading('Points history'),
      ListCard([
        for (final entry in s.points.where((e) => e.team == teamId))
          RowItem(
            title: entry.kind == 'grant'
                ? 'Opening purse'
                : entry.reason ?? entry.kind,
            subtitle: entry.kind == 'refund' ? 'Refund' : null,
            trailing: Text(
              '${entry.amount > 0 ? '+' : '−'}${formatCp(entry.amount.abs())}',
              style: display(14),
            ),
          ),
      ]),
    ],
  ];
}

class TeamSquadScreen extends StatelessWidget {
  const TeamSquadScreen({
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
      return AppPage(
        title: t?.name ?? 'Team',
        subtitle: plural(s.squad(teamId).length, 'player'),
        trailing: t?.purse == null
            ? null
            : CpAmount(t!.purse!, size: 18, color: AppColors.accent),
        children: squadView(context, controller, s, teamId),
      );
    },
  );
}

class EventList extends StatelessWidget {
  const EventList({super.key, required this.events});

  final List<AuctionEvent> events;

  @override
  Widget build(BuildContext context) => ListCard([
    for (final e in events)
      RowItem(
        title: e.message,
        subtitle: clockText(e.at),
        trailing: e.override ? const Tag.warn('Override') : null,
      ),
  ]);
}

enum _View { squads, buys, unsold, log }

class ResultsScreen extends StatefulWidget {
  const ResultsScreen({super.key, required this.controller});

  final RoomController controller;

  @override
  State<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends State<ResultsScreen> {
  _View _view = _View.squads;

  RoomController get c => widget.controller;

  Future<void> _export() async {
    final bytes = utf8.encode('\uFEFF${writeCsv(resultsTable(c.snapshot!))}');
    if (await FileAccess.instance.save('crex-results.csv', bytes) && mounted) {
      toast(context, 'Results exported');
    }
  }

  @override
  Widget build(BuildContext context) => RoomView(
    c,
    builder: (context, s) {
      final sold =
          s.players.where((p) => p.status == 'sold' && p.price != null).toList()
            ..sort((a, b) => b.price!.compareTo(a.price!));
      final unsold = s.players.where((p) => p.status == 'unsold').toList();
      final mine = s.myTeamId;
      return AppPage(
        title: s.name,
        subtitle: s.status == 'finished'
            ? 'Finished · ${plural(sold.length, 'player')} sold'
            : 'So far · ${sold.length} sold',
        tabs: Segments(
          options: const {
            _View.squads: 'Squads',
            _View.buys: 'Top buys',
            _View.unsold: 'Unsold',
            _View.log: 'Log',
          },
          value: _view,
          onChanged: (v) => setState(() => _view = v),
        ),
        footer: [
          ButtonRow([
            ActionButton.plain(
              'Copy summary',
              onPressed: () =>
                  copyText(context, summaryText(s), 'Summary copied'),
            ),
            ActionButton.plain('Export sheet', onPressed: _export),
          ]),
          if (mine != null)
            ActionButton(
              'My spend by role',
              onPressed: () =>
                  push(context, SpendScreen(controller: c, teamId: mine)),
            ),
          if (s.auctioneer && s.status == 'finished')
            ActionButton.plain(
              'Reopen auction',
              onPressed: () async {
                if (await confirm(
                      context,
                      'Reopen the auction?',
                      'Teams see the live screen again.',
                      'Reopen',
                    ) &&
                    context.mounted) {
                  await act(context, c, 'reopen_auction');
                }
              },
            ),
        ],
        children: switch (_view) {
          _View.squads => [
            if (s.teams.isEmpty)
              const EmptyState('0', 'No teams', 'No team took part.'),
            if (s.teams.isNotEmpty)
              ListCard([
                for (final t in s.teams)
                  RowItem(
                    lead: Avatar(t.shortCode, colour: teamColour(t.colour)),
                    title: t.name,
                    subtitle:
                        '${plural(s.squad(t.id).length, 'player')} · spent ${formatCp(s.squad(t.id).fold(0, (sum, p) => sum + (p.price ?? 0)))}',
                    trailing: t.purse == null
                        ? null
                        : CpAmount(t.purse!, size: 14),
                    onTap: () => push(
                      context,
                      TeamSquadScreen(controller: c, teamId: t.id),
                    ),
                  ),
              ]),
          ],
          _View.buys => [
            if (sold.isEmpty)
              const EmptyState(
                '0',
                'No sales yet',
                'Sold players appear here.',
              ),
            if (sold.isNotEmpty)
              ListCard([
                for (final p in sold.take(20))
                  RowItem(
                    lead: Avatar(p.initials, photo: p.photoUrl),
                    title: p.name,
                    subtitle: s.team(p.team)?.name,
                    trailing: CpAmount(p.price!, size: 14),
                  ),
              ]),
          ],
          _View.unsold => [
            if (unsold.isEmpty)
              const EmptyState(
                '0',
                'Nobody unsold',
                'Unsold players appear here.',
              ),
            for (final p in unsold)
              playerRow(
                s,
                p,
                onTap: () => push(
                  context,
                  PlayerProfileScreen(controller: c, playerId: p.id),
                ),
              ),
          ],
          _View.log => [EventList(events: s.events)],
        },
      );
    },
  );
}

class SpendScreen extends StatelessWidget {
  const SpendScreen({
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
      final squad = s.squad(teamId)
        ..sort((a, b) => (b.price ?? 0).compareTo(a.price ?? 0));
      final spent = squad.fold(0, (sum, p) => sum + (p.price ?? 0));
      return AppPage(
        title: 'Your auction',
        subtitle: '${s.team(teamId)?.name} · ${squad.length} players',
        children: [
          StatRow([
            ('Spent', formatCp(spent)),
            ('Left', formatCp(s.team(teamId)?.purse ?? 0)),
          ]),
          const Heading('Spend by role'),
          CardBox(
            child: Column(
              spacing: 14,
              children: [
                for (final MapEntry(key: role, value: label) in roles.entries)
                  _Bar(
                    label,
                    squad
                        .where((p) => p.role == role)
                        .fold(0, (sum, p) => sum + (p.price ?? 0)),
                    spent,
                  ),
              ],
            ),
          ),
          const Heading('Top buys'),
          ListCard([
            for (final p in squad.take(3))
              RowItem(
                title: p.name,
                subtitle: p.roleName,
                trailing: CpAmount(p.price ?? 0, size: 14),
              ),
          ]),
        ],
      );
    },
  );
}

class _Bar extends StatelessWidget {
  const _Bar(this.label, this.value, this.total);

  final String label;
  final int value;
  final int total;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 6,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          Text(formatCp(value), style: display(14)),
        ],
      ),
      LinearProgressIndicator(
        value: total == 0 ? 0 : value / total,
        minHeight: 10,
        borderRadius: BorderRadius.circular(5),
        backgroundColor: AppColors.background,
        color: AppColors.primary,
        semanticsLabel: '$label spend',
      ),
    ],
  );
}
