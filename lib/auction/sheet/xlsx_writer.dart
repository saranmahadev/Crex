/// A small writer for styled .xlsx workbooks.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// How a cell looks. The order matches the styles written below.
enum CellStyle {
  plain,
  title,
  subtitle,
  header,
  points,
  bold,
  boldPoints,
  time,
}

class Cell {
  const Cell(this.value, [this.style = CellStyle.plain]);

  /// A String, a number, a DateTime or null.
  final Object? value;
  final CellStyle style;
}

class Sheet {
  Sheet(this.name, {this.widths = const []});

  String name;
  final List<double> widths;
  final rows = <List<Cell>>[];

  /// Rows kept in view while scrolling.
  int frozen = 0;

  /// The header row (from 1) that gets filter arrows, or 0.
  int filterRow = 0;

  void add(List<Object?> values, [CellStyle style = CellStyle.plain]) =>
      rows.add([for (final v in values) v is Cell ? v : Cell(v, style)]);

  void blank() => rows.add(const []);
}

/// Names Excel accepts: 31 characters, a few banned, no two alike.
List<String> sheetNames(Iterable<String> wanted) {
  final taken = <String>{};
  return [
    for (final raw in wanted)
      () {
        var base = raw.replaceAll(RegExp(r'[\[\]:*?/\\]'), ' ').trim();
        base = base.replaceAll(RegExp(r"^'+|'+$"), '');
        if (base.isEmpty) base = 'Sheet';
        String cut(String t, int n) =>
            String.fromCharCodes(t.runes.take(n)).trim();
        var name = cut(base, 31);
        for (var i = 2; !taken.add(name.toLowerCase()); i++) {
          name = '${cut(base, 31 - ' ($i)'.length)} ($i)';
        }
        return name;
      }(),
  ];
}

String _escape(String text) => const HtmlEscape(HtmlEscapeMode.attribute)
    // Characters XML cannot carry at all are dropped.
    .convert(text.replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), ''));

String _column(int i) => i < 26
    ? String.fromCharCode(65 + i)
    : '${_column(i ~/ 26 - 1)}${_column(i % 26)}';

/// Days since Excel's first day, in the phone's own time.
double _serial(DateTime at) {
  final t = at.toLocal();
  return DateTime.utc(
        t.year,
        t.month,
        t.day,
        t.hour,
        t.minute,
        t.second,
      ).difference(DateTime.utc(1899, 12, 30)).inSeconds /
      86400;
}

String _sheetXml(Sheet s) {
  final out = StringBuffer(
    '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">',
  );
  if (s.frozen > 0) {
    out.write(
      '<sheetViews><sheetView workbookViewId="0"><pane ySplit="${s.frozen}" '
      'topLeftCell="A${s.frozen + 1}" activePane="bottomLeft" state="frozen"/>'
      '</sheetView></sheetViews>',
    );
  }
  if (s.widths.isNotEmpty) {
    out.write('<cols>');
    for (var i = 0; i < s.widths.length; i++) {
      out.write(
        '<col min="${i + 1}" max="${i + 1}" width="${s.widths[i]}" customWidth="1"/>',
      );
    }
    out.write('</cols>');
  }
  out.write('<sheetData>');
  for (var r = 0; r < s.rows.length; r++) {
    out.write('<row r="${r + 1}">');
    for (var c = 0; c < s.rows[r].length; c++) {
      final cell = s.rows[r][c];
      final at = 'r="${_column(c)}${r + 1}" s="${cell.style.index}"';
      switch (cell.value) {
        case final num n:
          out.write('<c $at><v>$n</v></c>');
        case final DateTime d:
          out.write('<c $at><v>${_serial(d)}</v></c>');
        case null:
          out.write('<c $at/>');
        // Text is stored as text, never as a formula.
        case final Object text:
          out.write(
            '<c $at t="inlineStr"><is><t xml:space="preserve">${_escape('$text')}</t></is></c>',
          );
      }
    }
    out.write('</row>');
  }
  out.write('</sheetData>');
  if (s.filterRow > 0 && s.rows.length > s.filterRow) {
    final last = _column(s.rows[s.filterRow - 1].length - 1);
    out.write('<autoFilter ref="A${s.filterRow}:$last${s.rows.length}"/>');
  }
  out.write('</worksheet>');
  return out.toString();
}

const _styles = '''
<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
<numFmts count="2"><numFmt numFmtId="164" formatCode="#,##0 &quot;CP&quot;"/><numFmt numFmtId="165" formatCode="d mmm yyyy h:mm"/></numFmts>
<fonts count="5">
<font><sz val="11"/><name val="Calibri"/></font>
<font><b/><sz val="18"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>
<font><sz val="11"/><color rgb="FFAFC3B7"/><name val="Calibri"/></font>
<font><b/><sz val="11"/><color rgb="FF0B1F17"/><name val="Calibri"/></font>
<font><b/><sz val="11"/><name val="Calibri"/></font>
</fonts>
<fills count="4">
<fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>
<fill><patternFill patternType="solid"><fgColor rgb="FF0B1F17"/></patternFill></fill>
<fill><patternFill patternType="solid"><fgColor rgb="FFB7F34A"/></patternFill></fill>
</fills>
<borders count="1"><border/></borders>
<cellStyleXfs count="1"><xf/></cellStyleXfs>
<cellXfs count="8">
<xf/>
<xf fontId="1" fillId="2" applyFont="1" applyFill="1"/>
<xf fontId="2" fillId="2" applyFont="1" applyFill="1"/>
<xf fontId="3" fillId="3" applyFont="1" applyFill="1"/>
<xf numFmtId="164" applyNumberFormat="1"/>
<xf fontId="4" applyFont="1"/>
<xf numFmtId="164" fontId="4" applyNumberFormat="1" applyFont="1"/>
<xf numFmtId="165" applyNumberFormat="1"/>
</cellXfs>
<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>
</styleSheet>''';

/// The workbook as the bytes of an .xlsx file.
Uint8List writeXlsx(List<Sheet> sheets) {
  final names = sheetNames(sheets.map((s) => s.name));
  const rel =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  const type = 'application/vnd.openxmlformats-officedocument.spreadsheetml';
  final zip = Archive();
  void add(String path, String xml) {
    final bytes = utf8.encode(
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>$xml',
    );
    zip.addFile(ArchiveFile(path, bytes.length, bytes));
  }

  add(
    '[Content_Types].xml',
    '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="$type.sheet.main+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="$type.styles+xml"/>'
        '${[for (var i = 1; i <= sheets.length; i++) '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="$type.worksheet+xml"/>'].join()}'
        '</Types>',
  );
  add(
    '_rels/.rels',
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="$rel/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>',
  );
  add(
    'xl/workbook.xml',
    '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="$rel"><sheets>'
        '${[for (var i = 0; i < names.length; i++) '<sheet name="${_escape(names[i])}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}'
        '</sheets></workbook>',
  );
  add(
    'xl/_rels/workbook.xml.rels',
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '${[for (var i = 1; i <= sheets.length; i++) '<Relationship Id="rId$i" Type="$rel/worksheet" Target="worksheets/sheet$i.xml"/>'].join()}'
        '<Relationship Id="rId${sheets.length + 1}" Type="$rel/styles" Target="styles.xml"/>'
        '</Relationships>',
  );
  add('xl/styles.xml', _styles.trim());
  for (var i = 0; i < sheets.length; i++) {
    add('xl/worksheets/sheet${i + 1}.xml', _sheetXml(sheets[i]));
  }
  return ZipEncoder().encodeBytes(zip);
}
