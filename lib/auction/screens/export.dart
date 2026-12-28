/// Saving the auction as an Excel file.
library;

import 'package:material_ui/material_ui.dart';

import '../../design/auction_ui.dart';
import '../data/auction_repository.dart';
import '../data/models.dart';
import '../data/room_controller.dart';
import '../sheet/auction_report.dart';
import 'common.dart';
import 'rules.dart';

class ExportScreen extends StatefulWidget {
  const ExportScreen({super.key, required this.controller});

  final RoomController controller;

  @override
  State<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends State<ExportScreen> {
  bool _oneTeam = false;
  bool _withPlan = false;
  bool _busy = false;

  RoomController get c => widget.controller;

  Future<void> _export(Snapshot s) async {
    Team? team;
    if (!s.auctioneer) {
      team = s.myTeam;
    } else if (_oneTeam) {
      team = await askTeam(context, s.teams, 'Which team?');
      if (team == null) return;
    }
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      final json = await c.repository.call('auction_report', {
        'room': c.roomId,
      });
      final data = ReportData((json as Map).cast<String, dynamic>());
      final latest = c.snapshot!;
      final bytes = team == null
          ? fullReport(latest, data, ruleRows(latest.rules))
          : teamReport(latest, data, team, withPlan: _withPlan);
      final name = reportName(latest.name, team?.name);
      if (await FileAccess.instance.save(name, bytes) && mounted) {
        toast(context, 'Report saved');
      }
    } on AuctionError catch (e) {
      if (mounted) toast(context, auctionMessage(e.code));
    } catch (_) {
      if (mounted) toast(context, 'The file could not be saved.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => RoomView(
    c,
    builder: (context, s) {
      final host = s.auctioneer;
      final sheets = host && !_oneTeam
          ? const [
              ('Summary', 'Totals, teams, roles, top buys'),
              ('One sheet per team', 'Squad, prices and purse'),
              ('All players', 'Every player and result'),
              ('Sale order and unsold', 'Lot by lot'),
              ('Points ledger and log', 'Every change and override'),
              ('Rules', 'The settings used'),
            ]
          : [
              ('Summary', 'The auction at a glance'),
              (host ? 'The team' : 'My team', 'Squad, prices and purse'),
              ('All teams', host ? 'Every squad' : 'What the auctioneer shows'),
              ('Sold and unsold', 'Results'),
            ];
      return AppPage(
        title: 'Export',
        subtitle: host ? s.name : (s.myTeam?.name ?? s.name),
        footer: [
          ActionButton(
            _busy ? 'Preparing…' : 'Export .xlsx',
            onPressed: _busy || (!host && s.myTeam == null)
                ? null
                : () => _export(s),
          ),
        ],
        children: [
          if (host)
            Segments(
              options: const {false: 'Full report', true: 'One team'},
              value: _oneTeam,
              onChanged: (v) => setState(() => _oneTeam = v),
            ),
          const Heading('One Excel file, these sheets'),
          ListCard([
            for (final (title, detail) in sheets)
              RowItem(title: title, subtitle: detail),
          ]),
          if (!host && s.canBid)
            CardBox(
              padding: 0,
              child: SwitchListTile(
                title: const Text('Include my private plan'),
                subtitle: const Text(
                  'Targets and notes. Share with care.',
                  style: muted,
                ),
                value: _withPlan,
                onChanged: (v) => setState(() => _withPlan = v),
              ),
            ),
        ],
      );
    },
  );
}
