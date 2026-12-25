/// Reads and writes the player sheet, as .xlsx or .csv.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../data/models.dart';
import '../money.dart';

const sheetColumns = [
  'Player ID',
  'Name',
  'Role',
  'Base price',
  'Batting style',
  'Bowling style',
  'Set',
  'Marquee', 'Capped', 'U19', 'Foreign', 'Previous team', 'Matches', 'Runs',
  'Strike rate', 'Wickets', 'Economy', //
];

const maxSheetRows = 1000;

/// Why a whole file was refused.
class SheetError implements Exception {
  const SheetError(this.message);
  final String message;
}

/// One data row, with what is wrong with it.
class SheetRow {
  SheetRow(this.number, this.cells);

  /// As numbered in the file, counting the header as row 1.
  final int number;
  final Map<String, String> cells;

  String get name => cells['Name']?.trim() ?? '';

  String? get error {
    String cell(String c) => cells[c]?.trim() ?? '';
    if (name.isEmpty) return 'Name is empty';
    if (name.length > 60) return 'Name is longer than 60 characters';
    if (cell('Role').isEmpty) return 'Role is empty';
    if (parseRole(cell('Role')) == null) {
      return 'Role "${cell('Role')}" is not a role';
    }
    if (cell('Base price').isEmpty) return 'Base price is empty';
    if ((parseCp(cell('Base price')) ?? 0) < 1) {
      return 'Base price "${cell('Base price')}" is not an amount';
    }
    for (final c in const ['Marquee', 'Capped', 'U19', 'Foreign']) {
      if (cell(c).isNotEmpty && parseYes(cell(c)) == null) {
        return '$c must be Yes or No';
      }
    }
    for (final c in const ['Matches', 'Runs', 'Wickets']) {
      final n = int.tryParse(cell(c).replaceAll(',', ''));
      if (cell(c).isNotEmpty && (n == null || n < 0 || n > 1000000)) {
        return '$c must be a whole number';
      }
    }
    for (final (c, max) in const [
      ('Strike rate', 9999.0),
      ('Economy', 999.0),
    ]) {
      final n = double.tryParse(cell(c));
      if (cell(c).isNotEmpty && (n == null || n < 0 || n > max)) {
        return '$c must be a number';
      }
    }
    return null;
  }

  /// The fields to send to the server. An empty cell leaves the field alone.
  Json toServer() {
    String cell(String c) => cells[c]?.trim() ?? '';
    final out = <String, dynamic>{
      'name': name,
      'role': parseRole(cell('Role')),
      'base_price': parseCp(cell('Base price')),
    };
    void text(String column, String key) {
      if (cell(column).isNotEmpty) out[key] = cell(column);
    }

    text('Batting style', 'batting');
    text('Bowling style', 'bowling');
    text('Set', 'set');
    text('Previous team', 'previous_team');
    for (final (c, key) in const [
      ('Marquee', 'marquee'),
      ('Capped', 'capped'),
      ('U19', 'u19'),
      ('Foreign', 'overseas'),
    ]) {
      if (cell(c).isNotEmpty) out[key] = parseYes(cell(c));
    }
    for (final (c, key) in const [
      ('Matches', 'matches'),
      ('Runs', 'runs'),
      ('Wickets', 'wickets'),
    ]) {
      if (cell(c).isNotEmpty) out[key] = int.parse(cell(c).replaceAll(',', ''));
    }
    for (final (c, key) in const [
      ('Strike rate', 'strike_rate'),
      ('Economy', 'economy'),
    ]) {
      if (cell(c).isNotEmpty) out[key] = double.parse(cell(c));
    }
    return out;
  }
}

String? parseRole(String text) =>
    switch (text.toLowerCase().replaceAll(RegExp(r'[\s\-_]'), '')) {
      'batter' || 'batsman' || 'bat' => 'batter',
      'bowler' || 'bowl' => 'bowler',
      'allrounder' || 'allround' => 'allrounder',
      'wicketkeeper' || 'keeper' || 'wk' => 'keeper',
      _ => null,
    };

bool? parseYes(String text) => switch (text.trim().toLowerCase()) {
  'yes' || 'y' || 'true' || '1' => true,
  'no' || 'n' || 'false' || '0' => false,
  _ => null,
};

/// Reads a file into rows. Fails with [SheetError].
List<SheetRow> readPlayerSheet(Uint8List bytes, String fileName) {
  final List<List<String>> table;
  try {
    table = fileName.toLowerCase().endsWith('.csv')
        ? parseCsv(utf8.decode(bytes, allowMalformed: true))
        : readXlsx(bytes);
  } on SheetError {
    rethrow;
  } catch (_) {
    throw const SheetError('This file could not be read. Use .xlsx or .csv.');
  }
  return rowsFromTable(table);
}

List<SheetRow> rowsFromTable(List<List<String>> table) {
  if (table.isEmpty) throw const SheetError('The file is empty.');
  final header = [
    for (final h in table.first)
      h.replaceAll('\uFEFF', '').trim().toLowerCase(),
  ];
  final columns = <String, int>{
    for (final c in sheetColumns)
      if (header.contains(c.toLowerCase())) c: header.indexOf(c.toLowerCase()),
  };
  if (!['Name', 'Role', 'Base price'].every(columns.containsKey)) {
    throw const SheetError(
      'The column names differ from the template. Download the template and paste your players into it.',
    );
  }
  final rows = <SheetRow>[];
  for (var i = 1; i < table.length; i++) {
    if (table[i].every((c) => c.trim().isEmpty)) continue;
    rows.add(
      SheetRow(i + 1, {
        for (final MapEntry(:key, :value) in columns.entries)
          key: value < table[i].length ? table[i][value] : '',
      }),
    );
  }
  if (rows.isEmpty) throw const SheetError('The file has no players.');
  if (rows.length > maxSheetRows) {
    throw const SheetError('A file can hold up to 1,000 players.');
  }
  return rows;
}

List<List<String>> parseCsv(String text) {
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (quoted) {
      if (c != '"') {
        cell.write(c);
      } else if (i + 1 < text.length && text[i + 1] == '"') {
        cell.write('"');
        i++;
      } else {
        quoted = false;
      }
    } else if (c == '"' && cell.isEmpty) {
      quoted = true;
    } else if (c == ',') {
      row.add(cell.toString());
      cell.clear();
    } else if (c == '\n') {
      row.add(cell.toString());
      cell.clear();
      rows.add(row);
      row = [];
    } else if (c != '\r') {
      cell.write(c);
    }
  }
  if (cell.isNotEmpty || row.isNotEmpty) rows.add(row..add(cell.toString()));
  return rows;
}

/// A cell that starts like a formula is quoted so a spreadsheet shows it as text.
String _csvCell(String value) {
  final safe = RegExp(r'^[=+\-@\t\r]').hasMatch(value) ? "'$value" : value;
  return RegExp('[",\r\n]').hasMatch(safe)
      ? '"${safe.replaceAll('"', '""')}"'
      : safe;
}

String writeCsv(List<List<String>> table) =>
    '${table.map((r) => r.map(_csvCell).join(',')).join('\r\n')}\r\n';

/// The cells of the first worksheet, as text.
List<List<String>> readXlsx(Uint8List bytes) {
  final zip = ZipDecoder().decodeBytes(bytes);
  XmlDocument? open(String path) {
    final file = zip.findFile(path);
    if (file == null) return null;
    // A sheet of 1,000 players is far smaller than this.
    if (file.size > 20 * 1024 * 1024) {
      throw const SheetError('This file is too large.');
    }
    return XmlDocument.parse(utf8.decode(file.content as List<int>));
  }

  final shared = <String>[
    for (final si
        in open('xl/sharedStrings.xml')?.findAllElements('si') ??
            const <XmlElement>[])
      si.findAllElements('t').map((t) => t.innerText).join(),
  ];
  final sheet = open('xl/worksheets/sheet1.xml');
  if (sheet == null) throw const SheetError('The file has no sheet.');
  final table = <List<String>>[];
  for (final row in sheet.findAllElements('row')) {
    final number =
        int.tryParse(row.getAttribute('r') ?? '') ?? table.length + 1;
    if (number > 5000) break;
    while (table.length < number) {
      table.add([]);
    }
    final cells = table[number - 1];
    for (final c in row.findElements('c')) {
      final letters = RegExp(r'^[A-Z]{1,2}')
          .stringMatch(c.getAttribute('r') ?? '');
      final column = letters == null
          ? cells.length
          : letters.codeUnits.fold(0, (n, u) => n * 26 + u - 64) - 1;
      while (cells.length <= column) {
        cells.add('');
      }
      final value = c.getElement('v')?.innerText ?? '';
      cells[column] = switch (c.getAttribute('t')) {
        's' => shared[int.parse(value)],
        'inlineStr' => c.findAllElements('t').map((t) => t.innerText).join(),
        'b' => value == '1' ? 'Yes' : 'No',
        _ => _tidyNumber(value),
      };
    }
  }
  return table;
}

/// Excel stores 141.6 as 141.59999999999999.
String _tidyNumber(String value) {
  final n = num.tryParse(value);
  if (n == null) return value;
  if (n == n.roundToDouble()) return n.round().toString();
  return num.parse(n.toStringAsFixed(6)).toString();
}

/// The pool in the template's layout, so it can be edited and imported again.
List<List<String>> poolTable(Snapshot s) => [
  sheetColumns,
  for (final p in s.players)
    [
      p.id,
      p.name,
      p.roleName,
      '${p.basePrice}',
      p.batting ?? '',
      p.bowling ?? '',
      s.set(p.set)?.name ?? '',
      _yes(p.marquee),
      _yes(p.capped),
      _yes(p.u19),
      _yes(p.overseas),
      p.previousTeam ?? '',
      '${p.matches ?? ''}',
      '${p.runs ?? ''}',
      '${p.strikeRate ?? ''}',
      '${p.wickets ?? ''}', '${p.economy ?? ''}', //
    ],
];

String _yes(bool v) => v ? 'Yes' : 'No';

/// Squads and results, one row per sold player, then the unsold.
List<List<String>> resultsTable(Snapshot s) => [
  ['Team', 'Player', 'Role', 'Price (CP)', 'How'],
  for (final t in s.teams)
    for (final p in s.squad(t.id))
      [t.name, p.name, p.roleName, '${p.price ?? ''}', p.acquired ?? ''],
  for (final p in s.players.where((p) => p.status == 'unsold'))
    ['', p.name, p.roleName, '', 'unsold'],
];

/// How a row relates to the pool: by Player ID, then by name.
Player? matchFor(SheetRow row, List<Player> pool) {
  final id = row.cells['Player ID']?.trim() ?? '';
  if (id.isNotEmpty) {
    final byId = pool.where((p) => p.id == id).firstOrNull;
    if (byId != null) return byId;
  }
  final name = row.name.toLowerCase();
  return pool.where((p) => p.name.toLowerCase() == name).firstOrNull;
}

/// "Name, role, base price" lines, for a short list typed or pasted.
List<SheetRow> rowsFromPaste(String text) {
  final rows = <SheetRow>[];
  final lines = text.split('\n');
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i].trim();
    if (line.isEmpty) continue;
    final parts = line.contains('\t') ? line.split('\t') : line.split(',');
    String part(int n) => n < parts.length ? parts[n].trim() : '';
    rows.add(
      SheetRow(i + 1, {
        'Name': part(0),
        'Role': part(1),
        'Base price': part(2),
      }),
    );
  }
  return rows;
}
