/// Shared by the auction screens.
library;

import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/auction_ui.dart';
import '../../design/widgets.dart';
import '../data/auction_repository.dart';
import '../data/models.dart';
import '../data/room_controller.dart';
import '../money.dart';

void toast(BuildContext context, String message) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Runs a server action and shows why if it is refused. True on success.
Future<bool> act(
  BuildContext context,
  RoomController c,
  String function, [
  Map<String, Object?> args = const {},
]) async {
  try {
    await c.send(function, args);
    return true;
  } on AuctionError catch (e) {
    // A second tap while the first is on its way is ignored.
    if (e.code != 'busy' && context.mounted) {
      toast(context, auctionMessage(e.code));
    }
    return false;
  }
}

Future<T?> push<T>(BuildContext context, Widget screen) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => screen));

String plural(int n, String word) => '$n ${n == 1 ? word : '${word}s'}';

/// The alert sound, replaced in tests.
class Chime {
  static Chime instance = Chime();

  AudioPlayer? _player;

  Future<void> play() async {
    try {
      await (_player ??= AudioPlayer()).play(AssetSource('sounds/alert.wav'));
    } catch (_) {
      // A phone that cannot play it still vibrates and shows the message.
    }
  }
}

/// Rebuilds with the room. Leaves the screen if the reader loses access.
class RoomView extends StatelessWidget {
  const RoomView(this.controller, {super.key, required this.builder});

  final RoomController controller;
  final Widget Function(BuildContext, Snapshot) builder;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final s = controller.snapshot;
      if (s == null || !s.admitted) {
        return const AppPage(
          title: 'Auction',
          children: [
            EmptyState('!', 'Not available', 'Go back to the auction.'),
          ],
        );
      }
      return builder(context, s);
    },
  );
}

/// Picking and saving files, replaceable in tests.
abstract class FileAccess {
  static FileAccess instance = _DeviceFiles();

  Future<({String name, Uint8List bytes})?> pick(List<String> extensions);
  Future<bool> save(String name, Uint8List bytes);
}

class _DeviceFiles extends FileAccess {
  @override
  Future<({String name, Uint8List bytes})?> pick(
    List<String> extensions,
  ) async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: extensions,
    );
    if (file == null) return null;
    return (name: file.name, bytes: await file.xFile.readAsBytes());
  }

  @override
  Future<bool> save(String name, Uint8List bytes) async =>
      await FilePicker.saveFile(fileName: name, bytes: bytes) != null;
}

Future<void> copyText(BuildContext context, String text, String done) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) toast(context, done);
}

/// A field for an amount of Crex Points, accepting "2 Cr" or "30 L".
class MoneyField extends StatelessWidget {
  const MoneyField({
    super.key,
    required this.label,
    required this.controller,
    this.error,
    this.enabled = true,
  });

  final String label;
  final TextEditingController controller;
  final String? error;
  final bool enabled;

  @override
  Widget build(BuildContext context) => LabeledField(
    label: label,
    controller: controller,
    enabled: enabled,
    error: error,
    hint: 'For example 2 Cr or 30 L',
  );
}

TextEditingController moneyController(int? value) =>
    TextEditingController(text: value == null ? '' : formatCp(value));

/// Asks for one amount. Null if cancelled.
Future<int?> askAmount(
  BuildContext context,
  String title, {
  int? initial,
  String action = 'Save',
}) {
  final text = moneyController(initial);
  String? error;
  return showSheet<int>(
    context,
    (context, setState) => [
      Text(title, style: display(21)),
      MoneyField(label: 'Amount', controller: text, error: error),
      ActionButton(
        action,
        onPressed: () {
          final value = parseCp(text.text);
          if (value == null) {
            setState(() => error = 'Enter an amount');
          } else {
            Navigator.pop(context, value);
          }
        },
      ),
      ActionButton.plain('Cancel', onPressed: () => Navigator.pop(context)),
    ],
  );
}

/// Asks the auctioneer to choose one of the teams.
Future<Team?> askTeam(BuildContext context, List<Team> teams, String title) =>
    showSheet<Team>(
      context,
      (context, _) => [
        Text(title, style: display(21)),
        ListCard([
          for (final t in teams)
            RowItem(
              lead: Avatar(t.shortCode, colour: teamColour(t.colour)),
              title: t.name,
              subtitle: t.owner,
              trailing: t.purse == null ? null : CpAmount(t.purse!, size: 14),
              onTap: () => Navigator.pop(context, t),
            ),
        ]),
        ActionButton.plain('Cancel', onPressed: () => Navigator.pop(context)),
      ],
    );

/// A countdown to a server deadline, redrawn as it runs.
class Countdown extends StatefulWidget {
  const Countdown({
    super.key,
    required this.controller,
    required this.deadline,
    required this.builder,
  });

  final RoomController controller;
  final DateTime? deadline;
  final Widget Function(BuildContext, Duration?) builder;

  @override
  State<Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<Countdown> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(Countdown old) {
    super.didUpdateWidget(old);
    _schedule();
  }

  /// Ticks only while there is time left.
  void _schedule() {
    final deadline = widget.deadline;
    if (deadline == null ||
        widget.controller.until(deadline) == Duration.zero) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _timer ??= Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (widget.controller.until(widget.deadline!) == Duration.zero) {
        _timer?.cancel();
        _timer = null;
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(
    context,
    widget.deadline == null ? null : widget.controller.until(widget.deadline!),
  );
}

/// Whole seconds, rounding up so 0 means over.
int seconds(Duration d) => (d.inMilliseconds / 1000).ceil();

String clockText(DateTime at) {
  final t = at.toLocal();
  return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

const months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String dateText(DateTime at) {
  final t = at.toLocal();
  return '${t.day} ${months[t.month - 1]} ${t.year}, ${clockText(at)}';
}
