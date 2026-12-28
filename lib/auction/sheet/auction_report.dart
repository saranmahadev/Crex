/// Lays an auction out as a workbook.
library;

import 'dart:typed_data';

import '../data/models.dart';
import 'xlsx_writer.dart';

/// What the server adds to the snapshot: the whole log, the points and the
/// order players came up.
class ReportData {
  ReportData(Json json)
    : events = _rows(json['events']).map(AuctionEvent.new).toList(),
      points = _rows(json['points']),
      order = [for (final id in (json['order'] as List?) ?? const []) '$id'];

  static List<Json> _rows(Object? v) => [
    for (final e in (v as List?) ?? const [])
      (e as Map).cast<String, dynamic>(),
  ];

  final List<AuctionEvent> events;
  final List<Json> points;
  final List<String> order;
}

const _how = {
  'retained': 'Retained',
  'rtm': 'Right to Match',
  'assigned': 'Assigned',
};

int _spent(List<Player> squad) =>
    squad.fold(0, (sum, p) => sum + (p.price ?? 0));

Cell _cp(int? v, [bool bold = false]) =>
    Cell(v, bold ? CellStyle.boldPoints : CellStyle.points);

class _Report {
  _Report(this.s, this.data, this.now);

  final Snapshot s;
  final ReportData data;
  final DateTime now;

  /// Players in the order they came up, then any never auctioned.
  late final Map<String, int> _place = {
    for (var i = 0; i < data.order.length; i++) data.order[i]: i + 1,
  };

  List<Player> squad(Team t) =>
      s.squad(t.id)
        ..sort((a, b) => (_place[a.id] ?? 0).compareTo(_place[b.id] ?? 0));

  String teamName(Player p) => s.team(p.team)?.name ?? '';
  String setName(Player p) => s.set(p.set)?.name ?? '';
  List<Player> get sold => s.players.where((p) => p.status == 'sold').toList();

  Sheet titled(String name, String title, List<double> widths) {
    final sheet = Sheet(name, widths: widths);
    final line = '${s.name} · all amounts in Crex Points';
    // Filled across so the heading reads as one band.
    sheet.add([
      title,
      for (var i = 1; i < widths.length; i++) '',
    ], CellStyle.title);
    sheet.add([
      line,
      for (var i = 1; i < widths.length; i++) '',
    ], CellStyle.subtitle);
    sheet.blank();
    return sheet;
  }

  Sheet flat(
    String name,
    List<String> header,
    List<List<Object?>> rows,
    List<double> widths,
  ) {
    final sheet = titled(name, name, widths);
    sheet.add(header, CellStyle.header);
    sheet.frozen = sheet.filterRow = sheet.rows.length;
    for (final r in rows) {
      sheet.add(r);
    }
    return sheet;
  }

  Sheet summary() {
    final sheet = titled('Summary', 'Auction summary', const [
      26, 22, 12, 10, 18, 18, 18, 18, //
    ]);
    final all = sold;
    final unsold = s.players.where((p) => p.status == 'unsold').length;
    final spent = _spent(all);
    final top = [...all]
      ..sort((a, b) => (b.price ?? 0).compareTo(a.price ?? 0));
    sheet.add(['Figure', 'Value'], CellStyle.header);
    sheet.add(['Made on', Cell(now, CellStyle.time)]);
    sheet.add(['Players in the pool', s.players.length]);
    sheet.add(['Sold', all.length]);
    sheet.add(['Unsold', unsold]);
    sheet.add(['Total spent', _cp(spent)]);
    sheet.add(['Average price', _cp(all.isEmpty ? 0 : spent ~/ all.length)]);
    sheet.blank();
    sheet.add(['Teams'], CellStyle.bold);
    sheet.add([
      'Team',
      'Owner',
      'Players',
      'Foreign',
      'Purse',
      'Spent',
      'Left',
      'Top buy',
    ], CellStyle.header);
    for (final t in s.teams) {
      final mine = s.squad(t.id);
      // A hidden purse stays hidden, with everything that would give it away.
      final open = t.purse != null;
      sheet.add([
        t.name,
        t.owner ?? '',
        open ? mine.length : 'Hidden',
        open ? mine.where((p) => p.overseas).length : null,
        _cp(open ? t.purse! + _spent(mine) : null),
        _cp(open ? _spent(mine) : null),
        _cp(t.purse),
        _cp(
          open && mine.isNotEmpty
              ? mine.map((p) => p.price ?? 0).reduce((a, b) => a > b ? a : b)
              : null,
        ),
      ]);
    }
    sheet.blank();
    sheet.add(['Spend by role'], CellStyle.bold);
    sheet.add([
      'Role',
      'Sold',
      'Spent',
      'Average',
      'Highest',
    ], CellStyle.header);
    for (final MapEntry(key: role, value: label) in roles.entries) {
      final of = all.where((p) => p.role == role).toList();
      sheet.add([
        label,
        of.length,
        _cp(_spent(of)),
        _cp(of.isEmpty ? 0 : _spent(of) ~/ of.length),
        _cp(of.fold<int>(0, (m, p) => (p.price ?? 0) > m ? p.price! : m)),
      ]);
    }
    sheet.blank();
    sheet.add(['Ten highest buys'], CellStyle.bold);
    sheet.add(['Player', 'Role', 'Team', 'Base', 'Price'], CellStyle.header);
    for (final p in top.take(10)) {
      sheet.add([
        p.name,
        p.roleName,
        teamName(p),
        _cp(p.basePrice),
        _cp(p.price),
      ]);
    }
    return sheet;
  }

  Sheet team(Team t, [String? name]) {
    final sheet = titled(name ?? t.name, t.name, const [
      8, 26, 16, 18, 10, 18, 18, 16, //
    ]);
    final mine = squad(t);
    if (t.purse != null) {
      sheet.add([
        'Owner',
        'Purse',
        'Spent',
        'Left',
        'Players',
      ], CellStyle.header);
      sheet.add([
        t.owner ?? '',
        _cp(t.purse! + _spent(mine)),
        _cp(_spent(mine)),
        _cp(t.purse),
        mine.length,
      ]);
      sheet.blank();
    }
    sheet.add([
      'No.',
      'Player',
      'Role',
      'Set',
      'Foreign',
      'Base',
      'Price',
      'How',
    ], CellStyle.header);
    sheet.frozen = sheet.rows.length;
    for (final (i, p) in mine.indexed) {
      sheet.add([
        i + 1,
        p.name,
        p.roleName,
        setName(p),
        p.overseas ? 'Yes' : '',
        _cp(p.basePrice),
        _cp(p.price),
        _how[p.acquired] ?? 'Bought',
      ]);
    }
    sheet.add([
      '',
      'Total',
      '',
      '',
      '',
      '',
      _cp(_spent(mine), true),
    ], CellStyle.bold);
    return sheet;
  }

  Sheet allPlayers() => flat(
    'All players',
    [
      'Player',
      'Role',
      'Set',
      'Base',
      'Status',
      'Team',
      'Price',
      'Foreign',
      'Capped',
      'U19',
      'Matches',
      'Runs',
      'Strike rate',
      'Wickets',
      'Economy',
    ],
    [
      for (final p in s.players)
        [
          p.name,
          p.roleName,
          setName(p),
          _cp(p.basePrice),
          p.status == 'on_block'
              ? 'On block'
              : '${p.status[0].toUpperCase()}${p.status.substring(1)}',
          teamName(p),
          _cp(p.price),
          p.overseas ? 'Yes' : '',
          p.capped ? 'Yes' : '',
          p.u19 ? 'Yes' : '',
          p.matches,
          p.runs,
          p.strikeRate,
          p.wickets,
          p.economy,
        ],
    ],
    const [26, 14, 18, 16, 12, 22, 16, 9, 9, 7, 10, 8, 12, 9, 10],
  );

  Sheet saleOrder() => flat(
    'Sale order',
    ['Lot', 'Player', 'Result', 'Team', 'Price'],
    [
      for (final (i, id) in data.order.indexed)
        if (s.player(id) case final p?)
          [
            i + 1,
            p.name,
            p.status == 'sold' ? 'Sold' : 'Unsold',
            teamName(p),
            _cp(p.price),
          ],
    ],
    const [8, 26, 12, 22, 16],
  );

  Sheet unsold() => flat(
    'Unsold',
    ['Player', 'Role', 'Set', 'Base'],
    [
      for (final p in s.players.where((p) => p.status == 'unsold'))
        [p.name, p.roleName, setName(p), _cp(p.basePrice)],
    ],
    const [26, 14, 18, 16],
  );

  Sheet soldAndUnsold() => flat(
    'Sold and unsold',
    ['Player', 'Role', 'Result', 'Team', 'Price'],
    [
      for (final p in s.players.where(
        (p) => p.status == 'sold' || p.status == 'unsold',
      ))
        [
          p.name,
          p.roleName,
          p.status == 'sold' ? 'Sold' : 'Unsold',
          teamName(p),
          _cp(p.price),
        ],
    ],
    const [26, 14, 12, 22, 16],
  );

  Sheet allTeams() {
    final sheet = titled('All teams', 'All teams', const [24, 26, 16, 16, 16]);
    for (final t in s.teams) {
      final mine = squad(t);
      if (t.purse == null) continue;
      sheet.add([t.name, '', '', '', ''], CellStyle.header);
      for (final p in mine) {
        sheet.add(['', p.name, p.roleName, _cp(p.basePrice), _cp(p.price)]);
      }
      sheet.add([
        '',
        'Total spent',
        '',
        '',
        _cp(_spent(mine), true),
      ], CellStyle.bold);
      sheet.add(['', 'Left', '', '', _cp(t.purse, true)], CellStyle.bold);
      sheet.blank();
    }
    if (s.teams.any((t) => t.purse == null)) {
      sheet.add(['Other teams are hidden by the auctioneer.']);
    }
    return sheet;
  }

  Sheet points() => flat(
    'Points ledger',
    ['Time', 'Team', 'Change', 'Kind', 'Reason'],
    [
      for (final e in data.points)
        [
          Cell(DateTime.parse('${e['at']}'), CellStyle.time),
          s.team(e['team'] as String?)?.name ?? '',
          _cp((e['amount'] as num).toInt()),
          '${e['kind']}',
          '${e['reason'] ?? ''}',
        ],
    ],
    const [18, 24, 18, 12, 40],
  );

  Sheet log() => flat(
    'Auction log',
    ['Time', 'What happened', 'By the auctioneer'],
    [
      for (final e in data.events)
        [Cell(e.at, CellStyle.time), e.message, e.override ? 'Yes' : ''],
    ],
    const [18, 80, 18],
  );

  Sheet rulesSheet(List<(String, String, String)> rows) => flat(
    'Rules',
    ['Group', 'Rule', 'Value'],
    [
      for (final (group, rule, value) in rows) [group, rule, value],
    ],
    const [22, 44, 24],
  );

  Sheet plan() => flat(
    'My private plan',
    ['Player', 'Role', 'Priority', 'Most to pay', 'Backup', 'Note'],
    [
      for (final p in s.players)
        if (s.plans[p.id] case final plan?)
          [
            p.name,
            p.roleName,
            priorityNames[plan.priority] ?? '',
            _cp(plan.target),
            s.player(plan.backup)?.name ?? '',
            plan.note ?? '',
          ],
    ],
    const [26, 14, 12, 16, 26, 40],
  );
}

/// The auctioneer's full report.
Uint8List fullReport(
  Snapshot s,
  ReportData data,
  List<(String, String, String)> rules, {
  DateTime? now,
}) {
  final r = _Report(s, data, now ?? DateTime.now());
  return writeXlsx([
    r.summary(),
    for (final t in s.teams) r.team(t),
    r.allPlayers(),
    r.saleOrder(),
    r.unsold(),
    r.points(),
    r.log(),
    r.rulesSheet(rules),
  ]);
}

/// One team's report, holding only what that team may see.
Uint8List teamReport(
  Snapshot s,
  ReportData data,
  Team team, {
  bool withPlan = false,
  DateTime? now,
}) {
  final r = _Report(s, data, now ?? DateTime.now());
  return writeXlsx([
    r.summary(),
    r.team(team, team.id == s.myTeamId ? 'My team' : null),
    r.allTeams(),
    r.soldAndUnsold(),
    if (withPlan) r.plan(),
  ]);
}

/// A file name made from the auction's name.
String reportName(String auction, [String? team]) {
  String clean(String t) => t
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  final parts = [
    clean(auction),
    if (team != null) clean(team),
  ].where((p) => p.isNotEmpty);
  return 'crex-${parts.isEmpty ? 'auction' : parts.join('-')}.xlsx';
}
