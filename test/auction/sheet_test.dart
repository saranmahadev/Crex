import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crex/auction/data/models.dart';
import 'package:crex/auction/data/supabase_auction_repository.dart';
import 'package:crex/auction/money.dart';
import 'package:crex/auction/sheet/player_sheet.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/room_data.dart';

Uint8List csv(String text) => utf8.encode(text);

void main() {
  test('amounts read and write in lakh and crore', () {
    expect(formatCp(125000000), '12.5 Cr');
    expect(formatCp(3000000), '30 L');
    expect(parseCp('2 Cr'), 20000000);
    expect(parseCp('30l'), 3000000);
    expect(parseCp('1,50,000'), 150000);
    for (final bad in ['', 'two', '-5', '1.5', '0.000000001 Cr']) {
      expect(parseCp(bad), isNull, reason: bad);
    }
  });

  test('IMP-1 the bundled template has the columns the app reads', () {
    final table = readXlsx(
      File('assets/crex-players-template.xlsx').readAsBytesSync(),
    );
    expect(table.first, sheetColumns);
  });

  test('IMP-2 IMP-3 an .xlsx file is read, with errors named by row', () {
    final rows = readPlayerSheet(
      File('test/fixtures/players.xlsx').readAsBytesSync(),
      'players.xlsx',
    );
    expect(rows.map((r) => r.number), [2, 3, 4]);
    expect(rows[0].error, isNull);
    expect(rows[0].toServer(), containsPair('base_price', 20000000));
    expect(rows[0].toServer(), containsPair('strike_rate', 141.6));
    expect(rows[1].toServer(), containsPair('overseas', true));
    expect(rows[1].toServer(), containsPair('economy', 7.9));
    expect(rows[2].error, 'Role "Spiner" is not a role');
  });

  test('IMP-2 a .csv file with quotes and any column order is read', () {
    final rows = readPlayerSheet(
      csv('\uFEFFRole,Base price,Name\r\nbatter,"2,000,000","Rao, K"\r\n\r\n'),
      'a.CSV',
    );
    expect(rows.single.name, 'Rao, K');
    expect(rows.single.toServer()['base_price'], 2000000);
  });

  test('IMP-3 a file without the template columns is refused', () {
    expect(
      () => readPlayerSheet(csv('a,b\n1,2'), 'a.csv'),
      throwsA(isA<SheetError>()),
    );
    expect(
      () => readPlayerSheet(csv('not a zip'), 'a.xlsx'),
      throwsA(isA<SheetError>()),
    );
  });

  test('IMP-8 more than 1,000 players are refused', () {
    final text =
        'Name,Role,Base price\n${List.generate(1001, (i) => 'P$i,batter,30 L').join('\n')}';
    expect(
      () => readPlayerSheet(csv(text), 'a.csv'),
      throwsA(isA<SheetError>()),
    );
  });

  test('IMP-4 rows match by Player ID, then name', () {
    final pool = Snapshot(room()).players;
    Player? match(Map<String, String> cells) =>
        matchFor(SheetRow(2, cells), pool);
    expect(match({'Player ID': 'p2', 'Name': 'Renamed'})?.id, 'p2');
    expect(match({'Name': 'arjun verma'})?.id, 'p1');
    expect(match({'Name': 'Nobody'}), isNull);
  });

  test('IMP-6 an exported pool imports back, and formulas stay text', () {
    final snapshot = Snapshot(
      room(players: [player('p1', '=HYPERLINK("x")', overseas: true)]),
    );
    final text = writeCsv(poolTable(snapshot));
    expect(text, contains("\"'=HYPERLINK(\"\"x\"\")\""));
    final rows = readPlayerSheet(csv(text), 'pool.csv');
    expect(rows.single.cells['Player ID'], 'p1');
    expect(rows.single.toServer(), containsPair('overseas', true));
    expect(rows.single.toServer(), containsPair('set', 'Marquee'));
  });

  test('RESULT-7 results export lists every squad and the unsold', () {
    final snapshot = Snapshot(
      room(
        players: [
          player(
            'p1',
            'Arjun',
            status: 'sold',
            team: 't1',
            price: 50000000,
            acquired: 'bought',
          ),
          player('p2', 'Liam', status: 'unsold'),
        ],
      ),
    );
    expect(resultsTable(snapshot).skip(1), [
      ['Sethi Strikers', 'Arjun', 'Batter', '50000000', 'bought'],
      ['', 'Liam', 'Batter', '', 'unsold'],
    ]);
  });

  test('POOL-3 pasted lines become rows', () {
    final rows = rowsFromPaste(
      'Arjun, Batter, 2 Cr\n\nLiam\tBowler\t1.5 Cr\nBad line',
    );
    expect(rows.map((r) => r.error), [isNull, isNull, 'Role is empty']);
  });

  test('server refusals keep their code, permission failures are one code', () {
    expect(errorCode('P0001', 'stale_price'), 'stale_price');
    expect(
      errorCode('42501', 'permission denied for function x'),
      'not_allowed',
    );
    expect(errorCode('23505', 'duplicate key value violates'), 'unknown');
  });
}
