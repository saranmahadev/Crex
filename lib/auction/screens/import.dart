/// Players from a sheet: template, preview, matches, import, undo, export.
library;

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/app_colors.dart';
import '../../design/auction_ui.dart';
import '../data/models.dart';
import '../data/room_controller.dart';
import '../money.dart';
import '../sheet/player_sheet.dart';
import 'common.dart';
import 'players.dart';

const templateAsset = 'assets/crex-players-template.xlsx';

class ImportStartScreen extends StatefulWidget {
  const ImportStartScreen({super.key, required this.controller});

  final RoomController controller;

  @override
  State<ImportStartScreen> createState() => _ImportStartScreenState();
}

class _ImportStartScreenState extends State<ImportStartScreen> {
  String? _problem;

  Future<void> _template() async {
    final data = await rootBundle.load(templateAsset);
    final saved = await FileAccess.instance.save(
      'crex-players-template.xlsx',
      data.buffer.asUint8List(),
    );
    if (saved && mounted) toast(context, 'Template saved');
  }

  Future<void> _choose() async {
    final file = await FileAccess.instance.pick(['xlsx', 'csv']);
    if (file == null || !mounted) return;
    try {
      if (file.bytes.length > 5 * 1024 * 1024) {
        throw const SheetError('This file is too large.');
      }
      final rows = readPlayerSheet(file.bytes, file.name);
      setState(() => _problem = null);
      await push(
        context,
        ImportPreviewScreen(
          controller: widget.controller,
          fileName: file.name,
          rows: rows,
        ),
      );
    } on SheetError catch (e) {
      setState(() => _problem = e.message);
    }
  }

  Future<void> _export() async {
    final bytes = utf8.encode(
      '\uFEFF${writeCsv(poolTable(widget.controller.snapshot!))}',
    );
    final saved = await FileAccess.instance.save('crex-players.csv', bytes);
    if (saved && mounted) toast(context, 'Players exported');
  }

  @override
  Widget build(BuildContext context) => RoomView(
    widget.controller,
    builder: (context, s) => AppPage(
      title: 'Import players',
      subtitle: 'From a sheet',
      footer: [
        ActionButton.plain('Download template', onPressed: _template),
        ActionButton('Choose file', onPressed: _choose),
        ButtonRow([
          ActionButton.plain(
            'Export pool',
            onPressed: s.players.isEmpty ? null : _export,
          ),
          ActionButton.plain(
            'Paste a list',
            onPressed: () =>
                push(context, PasteScreen(controller: widget.controller)),
          ),
        ]),
      ],
      children: [
        if (_problem != null) Callout.bad('This file does not work', _problem!),
        const ListCard([
          RowItem(
            lead: Avatar('1'),
            title: 'Get the template',
            subtitle: 'Excel file with a guide sheet',
          ),
          RowItem(
            lead: Avatar('2'),
            title: 'Fill in your players',
            subtitle: 'Name, role and base price are required',
          ),
          RowItem(
            lead: Avatar('3'),
            title: 'Choose the file',
            subtitle: '.xlsx or .csv, up to 1,000 players',
          ),
        ]),
        if ((s.json['imports'] as List?)?.isNotEmpty ?? false)
          ActionButton.danger(
            'Undo the last import',
            onPressed: () async {
              if (await confirm(
                    context,
                    'Undo the last import?',
                    'Players it added are removed and changed players are restored.',
                    'Undo import',
                    danger: true,
                  ) &&
                  context.mounted) {
                await act(context, widget.controller, 'undo_import', {
                  'batch': (s.json['imports'] as List).first,
                });
              }
            },
          ),
      ],
    ),
  );
}

enum MatchChoice { update, skip, add }

class ImportPreviewScreen extends StatefulWidget {
  const ImportPreviewScreen({
    super.key,
    required this.controller,
    required this.fileName,
    required this.rows,
  });

  final RoomController controller;
  final String fileName;
  final List<SheetRow> rows;

  @override
  State<ImportPreviewScreen> createState() => _ImportPreviewScreenState();
}

class _ImportPreviewScreenState extends State<ImportPreviewScreen> {
  late final List<SheetRow> _rows = [...widget.rows];
  final Map<int, MatchChoice> _choices = {};

  RoomController get c => widget.controller;

  Future<void> _fix(SheetRow row) async {
    final name = TextEditingController(text: row.name);
    final price = TextEditingController(text: row.cells['Base price']);
    var role = parseRole(row.cells['Role'] ?? '') ?? 'batter';
    await showSheet<void>(
      context,
      (sheet, setState) => [
        Text('Fix row ${row.number}', style: display(21)),
        Text(row.error ?? '', style: muted),
        TextField(
          controller: name,
          decoration: const InputDecoration(labelText: 'Name'),
        ),
        Segments(
          options: const {
            'batter': 'Batter',
            'bowler': 'Bowler',
            'allrounder': 'All-round',
            'keeper': 'Keeper',
          },
          value: role,
          onChanged: (v) => setState(() => role = v),
        ),
        TextField(
          controller: price,
          decoration: const InputDecoration(labelText: 'Base price'),
        ),
        ActionButton(
          'Save row',
          onPressed: () {
            this.setState(() {
              row.cells['Name'] = name.text;
              row.cells['Role'] = roles[role]!;
              row.cells['Base price'] = price.text;
            });
            Navigator.pop(sheet);
          },
        ),
        ActionButton.plain(
          'Leave it out',
          onPressed: () {
            this.setState(() => _rows.remove(row));
            Navigator.pop(sheet);
          },
        ),
      ],
    );
  }

  Future<void> _import(List<(SheetRow, Player?)> ready) async {
    final payload = <Json>[];
    var added = 0, updated = 0;
    for (final (row, match) in ready) {
      final choice = match == null
          ? MatchChoice.add
          : _choices[row.number] ?? MatchChoice.update;
      if (choice == MatchChoice.skip) continue;
      choice == MatchChoice.update ? updated++ : added++;
      payload.add({
        ...row.toServer(),
        if (choice == MatchChoice.update) 'id': match!.id,
      });
    }
    if (payload.isEmpty) {
      toast(context, 'Nothing to import.');
      return;
    }
    final leftOut = widget.rows.length - payload.length;
    if (await act(context, c, 'import_players', {'rows': payload}) && mounted) {
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => AppPage(
            title: 'Import done',
            footer: [
              ActionButton(
                'Done',
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
            children: [
              EmptyState(
                '✓',
                '$added players added',
                '$updated updated. $leftOut rows were left out.',
              ),
              const Text(
                'You can undo this from Import players until the auction starts.',
                style: muted,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => RoomView(
    c,
    builder: (context, s) {
      final errors = _rows.where((r) => r.error != null).toList();
      final ready = [
        for (final r in _rows.where((r) => r.error == null))
          (r, matchFor(r, s.players)),
      ];
      final matched = ready.where((e) => e.$2 != null).toList();
      return AppPage(
        title: 'Check before importing',
        subtitle: '${widget.fileName} · ${widget.rows.length} rows',
        footer: [
          if (errors.isNotEmpty)
            Text(
              '${errors.length} rows with errors will be left out.',
              style: muted,
              textAlign: TextAlign.center,
            ),
          ActionButton(
            'Import ${ready.length} players',
            onPressed: ready.isEmpty ? null : () => _import(ready),
          ),
        ],
        children: [
          StatRow([
            ('Ready', '${ready.length - matched.length}'),
            ('Already there', '${matched.length}'),
            ('Errors', '${errors.length}'),
          ]),
          if (errors.isNotEmpty) ...[
            const Heading('Errors'),
            ListCard([
              for (final r in errors.take(50))
                RowItem(
                  lead: Avatar('${r.number}', colour: AppColors.errorContainer),
                  title: r.name.isEmpty ? 'Row ${r.number}' : r.name,
                  subtitle: r.error,
                  trailing: const Text(
                    'Fix',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  onTap: () => _fix(r),
                ),
            ]),
          ],
          if (matched.isNotEmpty) ...[
            const Heading('Already in the pool'),
            for (final (row, player) in matched.take(100))
              CardBox(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(player!.name, style: display(15)),
                    Text(
                      'Base price ${formatCp(player.basePrice)} → ${formatCp(row.toServer()['base_price'] as int)}',
                      style: muted,
                    ),
                    const SizedBox(height: 8),
                    Segments(
                      options: const {
                        MatchChoice.update: 'Update',
                        MatchChoice.skip: 'Skip',
                        MatchChoice.add: 'Add new',
                      },
                      value: _choices[row.number] ?? MatchChoice.update,
                      onChanged: (v) =>
                          setState(() => _choices[row.number] = v),
                    ),
                  ],
                ),
              ),
          ],
          if (ready.length > matched.length) ...[
            const Heading('New players'),
            ListCard([
              for (final (row, _) in ready.where((e) => e.$2 == null).take(20))
                RowItem(
                  title: row.name,
                  subtitle: row.cells['Role'],
                  trailing: Text(
                    row.cells['Base price'] ?? '',
                    style: display(14),
                  ),
                ),
            ]),
          ],
        ],
      );
    },
  );
}
