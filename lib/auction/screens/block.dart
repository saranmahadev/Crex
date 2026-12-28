/// The player on the block, as both sides see it.
library;

import 'package:material_ui/material_ui.dart';

import '../../design/app_colors.dart';
import '../../design/auction_ui.dart';
import '../data/models.dart';
import '../data/room_controller.dart';
import '../money.dart';
import 'common.dart';

class PlayerCard extends StatelessWidget {
  const PlayerCard({
    super.key,
    required this.snapshot,
    required this.player,
    this.onTap,
  });

  final Snapshot snapshot;
  final Player player;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = player;
    final stats = [
      if (p.matches != null) '${p.matches} matches',
      if (p.runs != null) '${p.runs} runs',
      if (p.strikeRate != null) 'SR ${p.strikeRate}',
      if (p.wickets != null) '${p.wickets} wickets',
      if (p.economy != null) 'econ ${p.economy}',
    ];
    return CardBox(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Row(
            children: [
              Avatar(
                p.initials,
                size: 56,
                colour: AppColors.primary,
                photo: p.photoUrl,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.name, style: display(21)),
                    Text(
                      [p.roleName, ?p.batting, ?p.bowling].join(' · '),
                      style: muted,
                    ),
                  ],
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (snapshot.set(p.set) case final set?) Tag(set.name),
              for (final flag in p.flags) Tag(flag),
              if (p.previousTeam != null) Tag('Was ${p.previousTeam}'),
              Tag(
                'Base ${formatCp(snapshot.openLot?.basePrice ?? p.basePrice)}',
              ),
            ],
          ),
          if (stats.isNotEmpty) Text(stats.join(' · '), style: muted),
        ],
      ),
    );
  }
}

/// Current price, who leads and the clock or hammer call.
class PriceCard extends StatelessWidget {
  const PriceCard({
    super.key,
    required this.controller,
    required this.snapshot,
  });

  final RoomController controller;
  final Snapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final s = snapshot;
    final lot = s.openLot!;
    final leader = s.team(lot.leader)?.name;
    final leading = lot.leader != null && lot.leader == s.myTeamId;
    final price = CardBox(
      colour: AppColors.primary,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Text(
                  lot.price == null ? 'Base price' : 'Current bid',
                  style: const TextStyle(
                    color: AppColors.onDarkMuted,
                    fontSize: 13,
                  ),
                ),
                FittedBox(
                  child: CpAmount(
                    lot.price ?? lot.basePrice,
                    size: 34,
                    color: AppColors.accent,
                  ),
                ),
                Text(
                  !lot.hasLeader
                      ? 'No bids yet'
                      : leading
                      ? 'You lead'
                      : leader == null
                      ? 'Another team leads'
                      : '$leader leads',
                  style: const TextStyle(
                    color: AppColors.surface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          Countdown(
            controller: controller,
            deadline: lot.endsAt,
            builder: (context, left) {
              final hammer = s.rules.text('timer_mode') == 'hammer';
              final (String big, String small) = s.paused
                  ? (
                      lot.remainingMs == null
                          ? '||'
                          : '${(lot.remainingMs! / 1000).ceil()}',
                      'paused',
                    )
                  : lot.closed || left == Duration.zero
                  ? ('0', 'time up')
                  : left != null
                  ? ('${seconds(left)}', 'seconds')
                  : hammer
                  ? (
                      switch (lot.hammerCall) {
                        0 => '·',
                        1 => '1',
                        _ => '2',
                      },
                      switch (lot.hammerCall) {
                        0 => 'open',
                        1 => 'going once',
                        _ => 'going twice',
                      },
                    )
                  : ('·', 'waiting');
              final urgent = left != null && left.inSeconds < 5;
              return Semantics(
                label: '$big $small',
                excludeSemantics: true,
                child: Container(
                  width: 84,
                  height: 84,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: urgent
                          ? AppColors.warningContainer
                          : AppColors.accent,
                      width: 5,
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(big, style: display(26, AppColors.surface)),
                      Text(
                        small,
                        style: const TextStyle(
                          color: AppColors.onDarkMuted,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
    if (!lot.boosted) return price;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Callout.good(
          'BOOST',
          leading
              ? 'You jumped to ${formatCp(lot.price ?? 0)}'
              : '${leader ?? 'A team'} jumped to ${formatCp(lot.price ?? 0)}',
        ),
        price,
      ],
    );
  }
}

class BidList extends StatelessWidget {
  const BidList({super.key, required this.snapshot, required this.lot});

  final Snapshot snapshot;
  final Lot lot;

  @override
  Widget build(BuildContext context) => ListCard([
    for (final b in lot.bids.take(8))
      RowItem(
        title: snapshot.team(b.team)?.name ?? 'Hidden team',
        subtitle: b.byAuctioneer ? 'Entered by the auctioneer' : null,
        trailing: CpAmount(b.amount, size: 14),
      ),
  ]);
}

class BreakCard extends StatelessWidget {
  const BreakCard({super.key, required this.controller, required this.until});

  final RoomController controller;
  final DateTime until;

  @override
  Widget build(BuildContext context) => CardBox(
    colour: AppColors.primary,
    child: Countdown(
      controller: controller,
      deadline: until,
      builder: (context, left) {
        final s = seconds(left ?? Duration.zero);
        return SizedBox(
          width: double.infinity,
          child: Column(
            children: [
              const Text(
                'Break',
                style: TextStyle(
                  color: AppColors.onDarkMuted,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}',
                style: display(44, AppColors.accent),
              ),
            ],
          ),
        );
      },
    ),
  );
}
