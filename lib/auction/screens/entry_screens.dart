/// Creating and joining an auction. Both pop with the room's id.
library;

import 'package:material_ui/material_ui.dart';

import '../../design/auction_ui.dart';
import '../../design/widgets.dart';
import '../data/auction_repository.dart';
import '../data/models.dart';
import '../money.dart';
import 'common.dart';

class CreateRoomScreen extends StatefulWidget {
  const CreateRoomScreen({super.key, required this.auctions});

  final AuctionRepository auctions;

  @override
  State<CreateRoomScreen> createState() => _CreateRoomScreenState();
}

class _CreateRoomScreenState extends State<CreateRoomScreen> {
  final _name = TextEditingController();
  final _purse = TextEditingController(text: '120 Cr');
  DateTime? _when;
  String? _nameError, _purseError;

  /// Saved templates, and the one chosen. Null is the Custom template.
  List<Json> _templates = const [];
  Json? _template;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadTemplates();
  }

  Future<void> _loadTemplates() async {
    try {
      final result = await widget.auctions.call('my_templates');
      if (mounted) {
        setState(
          () => _templates = [
            for (final t in (result as List?) ?? const []) (t as Map).cast(),
          ],
        );
      }
    } on AuctionError {
      // The Custom template is always available.
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _purse.dispose();
    super.dispose();
  }

  Future<void> _pickWhen() async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate: _when ?? now,
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_when ?? now),
    );
    if (time == null || !mounted) return;
    setState(
      () => _when = DateTime(
        day.year,
        day.month,
        day.day,
        time.hour,
        time.minute,
      ),
    );
  }

  Future<void> _create() async {
    final purse = parseCp(_purse.text);
    setState(() {
      _nameError = _name.text.trim().isEmpty ? 'Enter a name' : null;
      _purseError = purse == null || purse < 1 ? 'Enter an amount' : null;
    });
    if ((_nameError ?? _purseError) != null || _busy) return;
    setState(() => _busy = true);
    try {
      final id = await widget.auctions.call('create_room', {
        'name': _name.text.trim(),
        'scheduled_at': _when?.toUtc().toIso8601String(),
        'rules': {
          ...?(_template?['rules'] as Map?)?.cast<String, dynamic>(),
          'purse': purse,
        },
      });
      if (mounted) Navigator.of(context).pop(id as String);
    } on AuctionError catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        toast(context, auctionMessage(e.code));
      }
    }
  }

  @override
  Widget build(BuildContext context) => AppPage(
    title: 'New auction',
    subtitle: 'You will be the auctioneer',
    footer: [ActionButton('Create auction', onPressed: _busy ? null : _create)],
    children: [
      LabeledField(
        key: const Key('room-name'),
        label: 'Auction name',
        controller: _name,
        error: _nameError,
      ),
      ListCard([
        RowItem(
          title: 'Date and time',
          subtitle: _when == null ? 'Optional' : dateText(_when!),
          trailing: const Icon(Icons.chevron_right),
          onTap: _pickWhen,
        ),
      ]),
      const Heading('Rules to start from'),
      ListCard([
        RowItem(
          title: 'Custom template',
          subtitle: 'The defaults. Change anything later.',
          trailing: _template == null ? const Tag.on('Chosen') : null,
          onTap: () => setState(() {
            _template = null;
            _purse.text = '120 Cr';
          }),
        ),
        for (final t in _templates)
          RowItem(
            title: t['name'] as String,
            subtitle: 'Your template',
            trailing: _template?['id'] == t['id']
                ? const Tag.on('Chosen')
                : null,
            onTap: () => setState(() {
              _template = t;
              _purse.text = formatCp(
                ((t['rules'] as Map)['purse'] as num).toInt(),
              );
            }),
          ),
      ]),
      MoneyField(
        label: 'Purse per team',
        controller: _purse,
        error: _purseError,
      ),
    ],
  );
}

const _colours = {
  '#B7F34A': 'Lime',
  '#3B82C4': 'Blue',
  '#E8893A': 'Orange',
  '#7A5CC0': 'Purple',
  '#C4453B': 'Red',
  '#1F9E89': 'Teal',
};

class JoinScreen extends StatefulWidget {
  const JoinScreen({super.key, required this.auctions});

  final AuctionRepository auctions;

  @override
  State<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends State<JoinScreen> {
  final _code = TextEditingController();
  final _team = TextEditingController();
  final _short = TextEditingController();
  String _role = 'owner';
  String _colour = _colours.keys.first;

  /// Teams a watcher may follow, once looked up.
  List<Json>? _teams;
  String? _chosen;
  String? _problem;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    _team.dispose();
    _short.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() request) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await request();
    } on AuctionError catch (e) {
      if (mounted) setState(() => _problem = e.code);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _join() => _run(() async {
    final result = await widget.auctions.call('join_room', {
      'code': _code.text.trim(),
      'as_role': _role,
      if (_role == 'owner') ...{
        'team_name': _team.text.trim(),
        'short_code': _short.text.trim(),
        'colour': _colour,
      } else
        'team': _chosen,
    });
    if (mounted) Navigator.of(context).pop((result as Map)['room'] as String);
  });

  Future<void> _findTeams() => _run(() async {
    final result = await widget.auctions.call('teams_for_code', {
      'code': _code.text.trim(),
    });
    final teams = [
      for (final t in (result as List?) ?? const [])
        (t as Map).cast<String, dynamic>(),
    ];
    if (!mounted) return;
    setState(() {
      _teams = teams;
      _chosen = null;
      _problem = teams.isEmpty ? 'no_teams' : null;
    });
  });

  bool get _ready =>
      _code.text.trim().isNotEmpty &&
      (_role == 'owner'
          ? _team.text.trim().isNotEmpty && _short.text.trim().isNotEmpty
          : _chosen != null);

  @override
  Widget build(BuildContext context) => AppPage(
    title: 'Join an auction',
    subtitle: 'Ask the auctioneer for the code',
    footer: [
      if (_role == 'owner')
        ActionButton('Ask to join', onPressed: _ready && !_busy ? _join : null)
      else if (_chosen == null)
        ActionButton(
          'Find teams',
          onPressed: _code.text.trim().isEmpty || _busy ? null : _findTeams,
        )
      else
        ActionButton('Ask to watch', onPressed: _busy ? null : _join),
    ],
    children: [
      if (_problem != null)
        Notice(
          _problem == 'no_teams'
              ? 'No team can be watched with that code yet.'
              : auctionMessage(_problem!),
        ),
      TextField(
        key: const Key('code'),
        controller: _code,
        textCapitalization: TextCapitalization.characters,
        autocorrect: false,
        onChanged: (_) => setState(() => _teams = _chosen = null),
        decoration: const InputDecoration(labelText: 'Joining code'),
      ),
      Segments(
        options: const {'owner': 'Team owner', 'watcher': 'Watcher'},
        value: _role,
        onChanged: (v) => setState(() => _role = v),
      ),
      if (_role == 'owner') ...[
        TextField(
          key: const Key('team-name'),
          controller: _team,
          maxLength: 40,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'Your team name',
            counterText: '',
          ),
        ),
        TextField(
          key: const Key('short-code'),
          controller: _short,
          maxLength: 4,
          textCapitalization: TextCapitalization.characters,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'Short code',
            counterText: '',
          ),
        ),
        const Heading('Team colour'),
        Wrap(
          spacing: 10,
          children: [
            for (final MapEntry(:key, :value) in _colours.entries)
              Semantics(
                button: true,
                selected: key == _colour,
                label: value,
                child: InkWell(
                  onTap: () => setState(() => _colour = key),
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: teamColour(key),
                      borderRadius: BorderRadius.circular(14),
                      border: key == _colour ? Border.all(width: 3) : null,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const Text('One bidding phone per team.', style: muted),
      ] else if (_teams != null && _teams!.isNotEmpty) ...[
        const Heading('Which team are you with?'),
        ListCard([
          for (final t in _teams!)
            RowItem(
              lead: Avatar(t['short_code'] as String),
              title: t['name'] as String,
              subtitle: t['owner'] as String?,
              trailing: _chosen == t['id'] ? const Tag.on('Chosen') : null,
              onTap: () => setState(() => _chosen = t['id'] as String),
            ),
        ]),
        const Text('Watchers follow along and cannot bid.', style: muted),
      ],
    ],
  );
}
