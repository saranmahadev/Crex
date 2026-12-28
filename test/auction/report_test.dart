import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart' show ZipDecoder;
import 'package:crex/auction/data/models.dart';
import 'package:crex/auction/screens/common.dart';
import 'package:crex/auction/screens/rules.dart';
import 'package:crex/auction/sheet/auction_report.dart';
import 'package:crex/auction/sheet/xlsx_writer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import '../support/room_data.dart';
import 'pool_test.dart' show FakeFiles;
import 'room_test.dart' show open, repo, tap, only;

/// Sheet name to the text and numbers in it, row by row.
Map<String, List<List<String>>> read(Uint8List bytes) {
  final zip = ZipDecoder().decodeBytes(bytes);
  XmlDocument xml(String path) =>
      XmlDocument.parse(utf8.decode(zip.findFile(path)!.content as List<int>));
  // Every part must be well formed.
  for (final file in zip.files) {
    XmlDocument.parse(utf8.decode(file.content as List<int>));
  }
  return {
    for (final (i, sheet) in xml(
      'xl/workbook.xml',
    ).findAllElements('sheet').indexed)
      sheet.getAttribute('name')!: [
        for (final row in xml(
          'xl/worksheets/sheet${i + 1}.xml',
        ).findAllElements('row'))
          [for (final c in row.findElements('c')) c.innerText],
      ],
  };
}

final sample = Snapshot(
  room(
    status: 'finished',
    teams: [
      team('t1', 'Sethi Strikers', purse: 1150000000),
      team('t2', 'Rao/Royals: A very long team name indeed')..remove('purse'),
    ],
    players: [
      player(
        'p1',
        '=HYPERLINK("x")',
        status: 'sold',
        team: 't1',
        price: 50000000,
        acquired: 'bought',
      ),
      player('p2', 'Liam Hart', status: 'unsold'),
    ],
  ),
);

final data = ReportData({
  'events': [
    {
      'id': 1,
      'kind': 'sale',
      'message': 'Sold <to> "Sethi" & co',
      'override': false,
      'at': '2026-12-25T10:00:00Z',
    },
  ],
  'points': [
    {
      'at': '2026-12-25T10:00:00Z',
      'team': 't1',
      'amount': -50000000,
      'kind': 'sale',
      'reason': null,
    },
  ],
  'order': ['p1', 'p2'],
});

String flat(List<List<String>> rows) => rows.map((r) => r.join('|')).join('\n');

void main() {
  final files = FakeFiles();
  setUp(() => FileAccess.instance = files);

  test('XLSX-1 XLSX-2 the full report has every sheet and no bid history', () {
    final book = read(fullReport(sample, data, ruleRows(sample.rules)));
    expect(book.keys, [
      'Summary',
      'Sethi Strikers',
      'Rao Royals  A very long team na',
      'All players',
      'Sale order',
      'Unsold',
      'Points ledger',
      'Auction log',
      'Rules',
    ]);
    // The rules may name the setting; no sheet lists bids or counts them.
    final sheets = {...book}..remove('Rules');
    final all = sheets.values.map(flat).join('\n');
    expect(all, isNot(contains('Bid history')));
    expect(all, isNot(contains('Bids')));
    expect(flat(book['Sale order']!), contains('2|Liam Hart|Unsold'));
    expect(flat(book['Sethi Strikers']!), contains('50000000'));
    expect(flat(book['Auction log']!), contains('Sold <to> "Sethi" & co'));
    expect(flat(book['Rules']!), contains('Bid ladder'));
  });

  test('XLSX-3 names that look like formulas stay text', () {
    final zip = ZipDecoder().decodeBytes(fullReport(sample, data, const []));
    final xml = utf8.decode(
      zip.findFile('xl/worksheets/sheet4.xml')!.content as List<int>,
    );
    expect(xml, contains('=HYPERLINK(&quot;x&quot;)'));
    expect(xml, isNot(contains('<f>')));
  });

  test('XLSX-4 a team report leaves out what the team may not see', () {
    final book = read(
      teamReport(sample, data, sample.teams.first, withPlan: true),
    );
    expect(book.keys, [
      'Summary',
      'Sethi Strikers',
      'All teams',
      'Sold and unsold',
      'My private plan',
    ]);
    expect(flat(book['All teams']!), contains('hidden by the auctioneer'));
    expect(flat(book['Summary']!), contains('Hidden'));
  });

  test('XLSX-6 sheet names are unique and file names are safe', () {
    expect(sheetNames(['A/B', 'a b', '', 'a b']), [
      'A B',
      'a b (2)',
      'Sheet',
      'a b (3)',
    ]);
    expect(
      reportName('Club: Night 2!', 'Rao Royals'),
      'crex-club-night-2-rao-royals.xlsx',
    );
    expect(reportName('??'), 'crex-auction.xlsx');
  });

  testWidgets('XLSX-7 the auctioneer saves the report from the results', (
    tester,
  ) async {
    await open(tester, room(status: 'finished'));
    await tap(tester, 'Export Excel');
    repo.answers = {
      'auction_report': {'events': [], 'points': [], 'order': []},
    };
    await tap(tester, 'Export .xlsx');
    expect(only('auction_report'), {'room': 'r1'});
    expect(files.saved.single, endsWith('.xlsx'));
    // Left here so a person can open it.
    File('build/report-sample.xlsx')
      ..createSync(recursive: true)
      ..writeAsBytesSync(fullReport(sample, data, ruleRows(sample.rules)));
  });
}
