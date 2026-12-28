/// Bidding above the next step.
library;

import 'package:material_ui/material_ui.dart';

import '../../design/auction_ui.dart';
import '../data/models.dart';
import '../data/room_controller.dart';
import '../money.dart';
import 'common.dart';

/// The smallest boost at or above [amount]: a whole number of steps up.
int boostAmount(Lot lot, int amount) {
  if (amount <= lot.nextAmount) return lot.nextAmount;
  final steps = (amount - lot.nextAmount + lot.step - 1) ~/ lot.step;
  return lot.nextAmount + steps * lot.step;
}

/// Why [amount] cannot be bid, or null.
String? boostProblem(Lot lot, Team team, int amount) {
  if (amount < lot.nextAmount) {
    return 'At least ${formatCp(lot.nextAmount)}';
  }
  if ((amount - lot.nextAmount) % lot.step != 0) {
    return 'Go up in steps of ${formatCp(lot.step)}';
  }
  if (team.maxBid != null && amount > team.maxBid!) {
    return 'The most you can bid is ${formatCp(team.maxBid!)}';
  }
  return null;
}

/// Asks for a bigger bid, then asks again before it is sent.
Future<void> showBoost(
  BuildContext context,
  RoomController c, {
  int? planned,
}) async {
  final opened = c.snapshot!.openLot;
  if (opened == null) return;
  var amount = boostAmount(opened, opened.nextAmount + 2 * opened.step);
  final typed = TextEditingController();
  final chosen = await showSheet<int>(context, (sheet, setState) {
    return [
      ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          final s = c.snapshot!;
          final lot = s.openLot;
          final team = s.myTeam;
          if (lot == null || lot.id != opened.id || team == null) {
            return const Text('This player is no longer on the block.');
          }
          // The price may have moved while the sheet was open.
          if (amount < lot.nextAmount) amount = lot.nextAmount;
          final problem = boostProblem(lot, team, amount);
          void set(int value) => setState(() {
            amount = value;
            typed.clear();
          });
          Widget fact(String label, int value) => Row(
            children: [
              Expanded(child: Text(label, style: muted)),
              CpAmount(value, size: 14),
            ],
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              Text('Boost your bid', style: display(22)),
              Row(
                children: [
                  SquareButton(
                    label: 'One step less',
                    size: 56,
                    onPressed: amount - lot.step < lot.nextAmount
                        ? null
                        : () => set(amount - lot.step),
                    child: const Icon(Icons.remove),
                  ),
                  Expanded(
                    child: Center(
                      child: FittedBox(child: CpAmount(amount, size: 36)),
                    ),
                  ),
                  SquareButton(
                    label: 'One step more',
                    size: 56,
                    onPressed: () => set(amount + lot.step),
                    child: const Icon(Icons.add),
                  ),
                ],
              ),
              Chips<int>(
                options: {
                  for (final more in const [
                    5000000,
                    crore,
                    2 * crore,
                    5 * crore,
                  ])
                    more: '+${formatCp(more)}',
                },
                selected: const {},
                onTap: (more) => set(boostAmount(lot, lot.nextAmount + more)),
              ),
              TextField(
                key: const Key('boost'),
                controller: typed,
                decoration: const InputDecoration(
                  labelText: 'Or type an amount',
                  hintText: 'For example 8 Cr',
                ),
                onChanged: (v) {
                  final value = parseCp(v);
                  if (value != null) setState(() => amount = value);
                },
              ),
              fact('Smallest allowed', lot.nextAmount),
              if (team.maxBid != null) fact('Most you can bid', team.maxBid!),
              if (team.purse != null)
                fact('Purse if you win', team.purse! - amount),
              if (problem != null)
                Text(problem, style: muted, textAlign: TextAlign.center),
              ActionButton(
                'Boost to ${formatCp(amount)}',
                onPressed: problem != null
                    ? null
                    : () => Navigator.pop(sheet, amount),
              ),
              ActionButton.plain(
                'Cancel',
                onPressed: () => Navigator.pop(sheet),
              ),
            ],
          );
        },
      ),
    ];
  });
  if (chosen == null || !context.mounted) return;
  // A boost always takes a second tap.
  final sure = await showSheet<bool>(
    context,
    (sheet, _) => [
      Text('Boost to ${formatCp(chosen)}?', style: display(24)),
      Text(
        'That is ${formatCp(chosen - opened.nextAmount)} more than the smallest bid. A bid cannot be taken back.',
        style: muted,
      ),
      if (planned != null && chosen > planned)
        Callout('Past your max of ${formatCp(planned)}', 'This is your plan.'),
      ActionButton(
        'Yes, bid ${formatCp(chosen)}',
        onPressed: () => Navigator.pop(sheet, true),
      ),
      ActionButton.plain('Go back', onPressed: () => Navigator.pop(sheet)),
    ],
  );
  if (sure == true && context.mounted) {
    await act(context, c, 'place_bid', {'lot': opened.id, 'amount': chosen});
  }
}
