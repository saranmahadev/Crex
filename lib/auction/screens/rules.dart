/// The auction's settings, grouped, plus saved templates.
library;

import 'package:material_ui/material_ui.dart';

import '../../design/app_colors.dart';
import '../../design/auction_ui.dart';
import '../../design/widgets.dart';
import '../data/auction_repository.dart';
import '../data/models.dart';
import '../data/room_controller.dart';
import '../money.dart';
import 'common.dart';

enum _Kind { toggle, money, number, choice }

class _Field {
  const _Field(
    this.key,
    this.label,
    this.kind, {
    this.help,
    this.options,
    this.when,
  });
  final String key;
  final String label;
  final _Kind kind;
  final String? help;
  final Map<String, String>? options;

  /// Shown only while this switch is on.
  final String? when;
}

const _groups = <String, List<_Field>>{
  'Teams and squads': [
    _Field('purse', 'Purse for newly enabled teams', _Kind.money),
    _Field('max_teams', 'Most teams', _Kind.number),
    _Field('min_teams', 'Teams needed to start', _Kind.number),
    _Field('late_join', 'Late joining', _Kind.toggle),
    _Field('watchers', 'Watch-only teammates', _Kind.toggle),
    _Field('squad_min', 'Smallest squad', _Kind.number),
    _Field('squad_max', 'Largest squad', _Kind.number),
    _Field('foreign_on', 'Limit foreign players', _Kind.toggle),
    _Field(
      'foreign_max',
      'Most foreign players',
      _Kind.number,
      when: 'foreign_on',
    ),
    _Field('u19_on', 'U19 limits', _Kind.toggle),
    _Field(
      'u19_min',
      'Fewest U19 players',
      _Kind.number,
      when: 'u19_on',
      help: 'Shown to teams as still needed.',
    ),
    _Field('u19_max', 'Most U19 players', _Kind.number, when: 'u19_on'),
    _Field(
      'role_min_on',
      'Role minimums',
      _Kind.toggle,
      help: 'Shown to teams as still needed.',
    ),
    _Field('min_batter', 'Fewest batters', _Kind.number, when: 'role_min_on'),
    _Field('min_bowler', 'Fewest bowlers', _Kind.number, when: 'role_min_on'),
    _Field(
      'min_allrounder',
      'Fewest all-rounders',
      _Kind.number,
      when: 'role_min_on',
    ),
    _Field(
      'min_keeper',
      'Fewest wicketkeepers',
      _Kind.number,
      when: 'role_min_on',
    ),
    _Field('price_cap_on', 'Price cap per player', _Kind.toggle),
    _Field('price_cap', 'Price cap', _Kind.money, when: 'price_cap_on'),
    _Field('reserve_on', 'Keep points for the smallest squad', _Kind.toggle),
  ],
  'Bidding and clock': [
    _Field('confirm_bid', 'Tap twice to confirm a bid', _Kind.toggle),
    _Field(
      'timer_mode',
      'Ending a player',
      _Kind.choice,
      options: {'clock': 'Clock', 'hammer': 'Hammer'},
    ),
    _Field('open_seconds', 'Seconds for the first bid', _Kind.number),
    _Field('bid_seconds', 'Seconds after each bid', _Kind.number),
    _Field('speaker_only', 'Room sounds from your phone only', _Kind.toggle),
    _Field('auto_next', 'Put up the next player automatically', _Kind.toggle),
  ],
  'Right to Match and retention': [
    _Field('rtm_on', 'Right to Match', _Kind.toggle),
    _Field('rtm_limit', 'Cards and retentions per team', _Kind.number),
    _Field('rtm_seconds', 'Seconds to decide', _Kind.number, when: 'rtm_on'),
    _Field(
      'rtm_raise',
      'Highest bidder may raise once',
      _Kind.toggle,
      when: 'rtm_on',
    ),
    _Field('retention_on', 'Retention before the auction', _Kind.toggle),
    _Field(
      'retention_uncapped',
      'Cost for an uncapped player',
      _Kind.money,
      when: 'retention_on',
    ),
  ],
  'Accelerated round': [
    _Field('accel_on', 'Accelerated round', _Kind.toggle),
    _Field(
      'accel_picker',
      'Who suggests players',
      _Kind.choice,
      when: 'accel_on',
      options: {'teams': 'Teams', 'auctioneer': 'Only me'},
    ),
    _Field(
      'accel_open',
      'Seconds for the first bid',
      _Kind.number,
      when: 'accel_on',
    ),
    _Field(
      'accel_bid',
      'Seconds after each bid',
      _Kind.number,
      when: 'accel_on',
    ),
    _Field(
      'accel_lower_base',
      'Lowest base price for unsold players',
      _Kind.toggle,
      when: 'accel_on',
    ),
  ],
  'What teams see': [
    _Field('show_purses', 'Other purses and squads', _Kind.toggle),
    _Field(
      'show_leader',
      'Who is leading',
      _Kind.toggle,
      help: 'Off means blind bidding.',
    ),
    _Field('show_history', 'Bid history', _Kind.toggle),
  ],
};

String _shown(Rules r, _Field f) => switch (f.kind) {
  _Kind.toggle => r.on(f.key) ? 'On' : 'Off',
  _Kind.money => formatCp(r.number(f.key)),
  _Kind.number => '${r.number(f.key)}',
  _Kind.choice => f.options![r.text(f.key)] ?? r.text(f.key),
};

/// Every rule in force as (group, label, value), for the report.
List<(String, String, String)> ruleRows(Rules r) => [
  for (final MapEntry(key: group, value: fields) in _groups.entries)
    for (final f in fields)
      if (f.when == null || r.on(f.when!)) (group, f.label, _shown(r, f)),
  for (final step in r.ladder)
    (
      'Bid ladder',
      step['below'] == null
          ? 'Above that'
          : 'Below ${formatCp((step['below'] as num).toInt())}',
      '+${formatCp((step['step'] as num).toInt())}',
    ),
];

class RulesScreen extends StatelessWidget {
  const RulesScreen({super.key, required this.controller});

  final RoomController controller;

  @override
  Widget build(BuildContext context) => RoomView(
    controller,
    builder: (context, s) => AppPage(
      title: 'Rules',
      subtitle: 'Custom template',
      footer: [
        ActionButton(
          'Save as my template',
          onPressed: () => _saveTemplate(context, s.rules),
        ),
        ActionButton.plain(
          'My templates',
          onPressed: () =>
              push(context, TemplatesScreen(controller: controller)),
        ),
      ],
      children: [
        if (s.status == 'live')
          const Callout(
            'The auction is running',
            'Changes apply from the next player and are announced.',
          ),
        ListCard([
          for (final group in _groups.keys)
            RowItem(
              title: group,
              trailing: const Icon(Icons.chevron_right),
              onTap: () => push(
                context,
                _RuleGroupScreen(controller: controller, group: group),
              ),
            ),
          RowItem(
            title: 'Bid ladder',
            trailing: const Icon(Icons.chevron_right),
            onTap: () => push(context, LadderScreen(controller: controller)),
          ),
          RowItem(
            title: 'Base prices',
            subtitle: s.rules.amounts('base_prices').map(formatCp).join(', '),
            trailing: const Icon(Icons.chevron_right),
            onTap: () =>
                _editAmounts(context, controller, 'base_prices', 'Base prices'),
          ),
          RowItem(
            title: 'Retention costs, in order',
            subtitle: s.rules
                .amounts('retention_costs')
                .map(formatCp)
                .join(', '),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _editAmounts(
              context,
              controller,
              'retention_costs',
              'Retention costs',
            ),
          ),
        ]),
      ],
    ),
  );

  Future<void> _saveTemplate(BuildContext context, Rules rules) {
    final name = TextEditingController();
    return showSheet<void>(
      context,
      (sheet, _) => [
        Text('Save these rules', style: display(21)),
        LabeledField(label: 'Template name', controller: name),
        ActionButton(
          'Save',
          onPressed: () async {
            if (name.text.trim().isEmpty) return;
            Navigator.pop(sheet);
            try {
              await controller.repository.call('save_template', {
                'name': name.text.trim(),
                'rules': rules.json,
              });
              if (context.mounted) toast(context, 'Template saved');
            } on AuctionError catch (e) {
              if (context.mounted) toast(context, auctionMessage(e.code));
            }
          },
        ),
      ],
    );
  }
}

/// A list of amounts typed with commas between them.
Future<void> _editAmounts(
  BuildContext context,
  RoomController c,
  String key,
  String title,
) {
  final text = TextEditingController(
    text: c.snapshot!.rules.amounts(key).map(formatCp).join(', '),
  );
  String? error;
  return showSheet<void>(
    context,
    (sheet, setState) => [
      Text(title, style: display(21)),
      LabeledField(
        label: 'Amounts, separated by commas',
        controller: text,
        error: error,
      ),
      ActionButton(
        'Save',
        onPressed: () async {
          final values = [
            for (final part in text.text.split(',')) parseCp(part),
          ];
          if (values.any((v) => v == null || v < 1)) {
            setState(() => error = 'Write amounts such as 30 L, 2 Cr');
            return;
          }
          Navigator.pop(sheet);
          await act(context, c, 'save_rules', {
            'change': {key: values},
          });
        },
      ),
    ],
  );
}

class _RuleGroupScreen extends StatelessWidget {
  const _RuleGroupScreen({required this.controller, required this.group});

  final RoomController controller;
  final String group;

  Future<void> _set(BuildContext context, String key, Object value) =>
      act(context, controller, 'save_rules', {
        'change': {key: value},
      });

  Future<void> _editNumber(BuildContext context, _Field f, int current) {
    final text = TextEditingController(text: '$current');
    return showSheet<void>(
      context,
      (sheet, _) => [
        Text(f.label, style: display(21)),
        TextField(
          controller: text,
          autofocus: true,
          keyboardType: TextInputType.number,
        ),
        ActionButton(
          'Save',
          onPressed: () async {
            final value = int.tryParse(text.text.trim());
            if (value == null || value < 0) return;
            Navigator.pop(sheet);
            await _set(context, f.key, value);
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => RoomView(
    controller,
    builder: (context, s) {
      final rules = s.rules;
      return AppPage(
        title: group,
        subtitle: 'Saved as you change them',
        children: [
          for (final f in _groups[group]!)
            if (f.when == null || rules.on(f.when!))
              switch (f.kind) {
                _Kind.toggle => CardBox(
                  padding: 0,
                  child: SwitchListTile(
                    title: Text(f.label),
                    subtitle: f.help == null
                        ? null
                        : Text(f.help!, style: muted),
                    value: rules.on(f.key),
                    onChanged: (v) => _set(context, f.key, v),
                  ),
                ),
                _Kind.choice => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Heading(f.label),
                    const SizedBox(height: 6),
                    Segments(
                      options: f.options!,
                      value: rules.text(f.key),
                      onChanged: (v) => _set(context, f.key, v),
                    ),
                  ],
                ),
                _ => ListCard([
                  RowItem(
                    title: f.label,
                    subtitle: f.help,
                    trailing: Text(_shown(rules, f), style: display(16)),
                    onTap: () async {
                      if (f.kind == _Kind.money) {
                        final value = await askAmount(
                          context,
                          f.label,
                          initial: rules.number(f.key),
                        );
                        if (value != null && context.mounted) {
                          await _set(context, f.key, value);
                        }
                      } else {
                        await _editNumber(context, f, rules.number(f.key));
                      }
                    },
                  ),
                ]),
              },
        ],
      );
    },
  );
}

/// The increments by price band. The last band has no upper bound.
class LadderScreen extends StatefulWidget {
  const LadderScreen({super.key, required this.controller});

  final RoomController controller;

  @override
  State<LadderScreen> createState() => _LadderScreenState();
}

class _LadderScreenState extends State<LadderScreen> {
  late final List<(TextEditingController, TextEditingController)> _rows = [
    for (final step in widget.controller.snapshot!.rules.ladder)
      (
        moneyController((step['below'] as num?)?.toInt()),
        moneyController((step['step'] as num).toInt()),
      ),
  ];
  String? _error;

  @override
  void dispose() {
    for (final (below, step) in _rows) {
      below.dispose();
      step.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final ladder = <Json>[];
    var previous = 0;
    for (var i = 0; i < _rows.length; i++) {
      final last = i == _rows.length - 1;
      final below = last ? null : parseCp(_rows[i].$1.text);
      final step = parseCp(_rows[i].$2.text);
      if (step == null ||
          step < 1 ||
          (!last && (below == null || below <= previous))) {
        setState(
          () => _error =
              'Check band ${i + 1}: amounts must be filled and each limit higher than the last.',
        );
        return;
      }
      previous = below ?? previous;
      ladder.add({'below': below, 'step': step});
    }
    setState(() => _error = null);
    if (await act(context, widget.controller, 'save_rules', {
          'change': {'ladder': ladder},
        }) &&
        mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) => AppPage(
    title: 'Bid ladder',
    subtitle: 'How much each new bid adds',
    footer: [
      ActionButton.plain(
        'Add a band',
        onPressed: () => setState(
          () => _rows.insert(_rows.length - 1, (
            TextEditingController(),
            TextEditingController(),
          )),
        ),
      ),
      ActionButton('Save ladder', onPressed: _save),
    ],
    children: [
      if (_error != null) Notice(_error!),
      for (var i = 0; i < _rows.length; i++)
        CardBox(
          child: Row(
            children: [
              Expanded(
                child: i == _rows.length - 1
                    ? const Text('And above')
                    : TextField(
                        controller: _rows[i].$1,
                        decoration: const InputDecoration(labelText: 'Below'),
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _rows[i].$2,
                  decoration: const InputDecoration(labelText: 'Add'),
                ),
              ),
              IconButton(
                tooltip: 'Remove band',
                icon: const Icon(Icons.close),
                onPressed: _rows.length < 2 || i == _rows.length - 1
                    ? null
                    : () => setState(() => _rows.removeAt(i)),
              ),
            ],
          ),
        ),
    ],
  );
}

class TemplatesScreen extends StatefulWidget {
  const TemplatesScreen({super.key, required this.controller});

  final RoomController controller;

  @override
  State<TemplatesScreen> createState() => _TemplatesScreenState();
}

class _TemplatesScreenState extends State<TemplatesScreen> {
  List<Json>? _templates;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final result = await widget.controller.repository.call('my_templates');
      if (mounted) {
        setState(
          () => _templates = [
            for (final t in (result as List?) ?? const []) (t as Map).cast(),
          ],
        );
      }
    } on AuctionError catch (e) {
      if (mounted) toast(context, auctionMessage(e.code));
    }
  }

  Future<void> _reset() async {
    try {
      final defaults = await widget.controller.repository.call('default_rules');
      if (mounted &&
          await act(context, widget.controller, 'save_rules', {
            'change': defaults,
          }) &&
          mounted) {
        toast(context, 'Reset to the Custom template');
      }
    } on AuctionError catch (e) {
      if (mounted) toast(context, auctionMessage(e.code));
    }
  }

  @override
  Widget build(BuildContext context) => AppPage(
    title: 'Templates',
    subtitle: 'Start an auction from your own rules',
    footer: [
      ActionButton.plain('Reset to the Custom template', onPressed: _reset),
    ],
    children: [
      if (_templates == null) const Center(child: CircularProgressIndicator()),
      if (_templates?.isEmpty ?? false)
        const EmptyState(
          '0',
          'No templates yet',
          'Save the current rules to reuse them.',
        ),
      if (_templates?.isNotEmpty ?? false)
        ListCard([
          for (final t in _templates!)
            RowItem(
              title: t['name'] as String,
              subtitle: 'Tap to use these rules here',
              onTap: () async {
                if (await act(context, widget.controller, 'save_rules', {
                      'change': t['rules'],
                    }) &&
                    context.mounted) {
                  toast(context, '${t['name']} applied');
                }
              },
              trailing: IconButton(
                tooltip: 'Delete ${t['name']}',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  await widget.controller.repository.call('delete_template', {
                    'template': t['id'],
                  });
                  await _load();
                },
              ),
            ),
        ]),
    ],
  );
}

/// The settings in force, for teams. Changes are announced in the feed.
/// The one way to the rules, at the top of a team's screens.
class RulesButton extends StatelessWidget {
  const RulesButton({super.key, required this.controller});

  final RoomController controller;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Rules',
    color: AppColors.surface,
    icon: const Icon(Icons.menu_book_outlined),
    onPressed: () => Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => RulesViewScreen(controller: controller),
      ),
    ),
  );
}

class RulesViewScreen extends StatefulWidget {
  const RulesViewScreen({super.key, required this.controller});

  final RoomController controller;

  @override
  State<RulesViewScreen> createState() => _RulesViewScreenState();
}

class _RulesViewScreenState extends State<RulesViewScreen> {
  /// The Custom template, to mark what the auctioneer changed.
  Rules? _template;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final json = await widget.controller.repository.call('default_rules');
      if (json is Map && mounted) {
        setState(() => _template = Rules(json.cast()));
      }
    } on AuctionError {
      // The rules still show, without the marks.
    }
  }

  bool _changed(Rules now, _Field f) =>
      _template != null && _shown(now, f) != _shown(_template!, f);

  @override
  Widget build(BuildContext context) => RoomView(
    widget.controller,
    builder: (context, s) {
      final changes = s.events.where((e) => e.kind == 'rules').toList();
      return AppPage(
        title: 'Rules in force',
        subtitle: 'Set by the auctioneer',
        children: [
          if (changes.isNotEmpty)
            Callout(
              'Changed at ${clockText(changes.first.at)}',
              changes.first.message,
            ),
          for (final MapEntry(key: group, value: fields)
              in _groups.entries) ...[
            Heading(group),
            ListCard([
              for (final f in fields)
                if (f.when == null || s.rules.on(f.when!))
                  RowItem(
                    title: f.label,
                    subtitle: _changed(s.rules, f) ? 'Changed' : null,
                    trailing: _changed(s.rules, f)
                        ? Tag.warn(_shown(s.rules, f))
                        : Text(_shown(s.rules, f), style: display(14)),
                  ),
            ]),
          ],
          const Heading('Bid ladder'),
          ListCard([
            for (final step in s.rules.ladder)
              RowItem(
                title: step['below'] == null
                    ? 'Above that'
                    : 'Below ${formatCp((step['below'] as num).toInt())}',
                trailing: Text(
                  '+${formatCp((step['step'] as num).toInt())}',
                  style: display(14),
                ),
              ),
          ]),
        ],
      );
    },
  );
}
