/// Starting, joining and the questions a call asks.
library;

import 'package:material_ui/material_ui.dart';

import '../../auction/data/auction_repository.dart';
import '../../design/auction_ui.dart';
import '../../platform/device.dart';
import '../call_controller.dart';
import '../call_models.dart';
import '../policy.dart';
import 'call_common.dart';
import 'call_screen.dart';

Widget modeChoice(CallMode mode, bool selected, VoidCallback onTap) => CardBox(
  onTap: onTap,
  padding: 0,
  child: RowItem(
    title: mode.label,
    subtitle: mode.detail,
    trailing: selected ? const Tag.on('Selected') : null,
  ),
);

Future<void> startCallSheet(BuildContext context, CallController call) {
  var mode = CallMode.voice;
  var muted = true, cameras = true, watchers = false;
  return showSheet<void>(
    context,
    (sheet, set) => [
      Text('Start the call', style: display(21)),
      for (final m in CallMode.values)
        modeChoice(m, m == mode, () => set(() => mode = m)),
      CardBox(
        padding: 0,
        child: Column(
          children: [
            switchRow('Teams join muted', muted, (v) => set(() => muted = v)),
            switchRow(
              'Cameras allowed',
              cameras,
              (v) => set(() => cameras = v),
            ),
            switchRow(
              'Watchers can join',
              watchers,
              (v) => set(() => watchers = v),
              'Only if there is room',
            ),
          ],
        ),
      ),
      ActionButton(
        'Start call',
        onPressed: () async {
          final ok = await call.run('call_start', {
            'mode': mode.name,
            'muted_on_join': muted,
            'cameras_allowed': cameras,
            'watchers_allowed': watchers,
          });
          if (!sheet.mounted) return;
          Navigator.pop(sheet);
          if (ok && context.mounted) await openPreJoin(context, call);
        },
      ),
      ActionButton.plain('Cancel', onPressed: () => Navigator.pop(sheet)),
    ],
  );
}

Future<void> openPreJoin(BuildContext context, CallController call) =>
    Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (_) => PreJoinScreen(call)));

/// Check the mic and camera before going in.
class PreJoinScreen extends StatefulWidget {
  const PreJoinScreen(this.call, {super.key});
  final CallController call;

  @override
  State<PreJoinScreen> createState() => _PreJoinScreenState();
}

class _PreJoinScreenState extends State<PreJoinScreen> {
  CallController get call => widget.call;
  late bool _mic = !call.state.mutedOnJoin || call.state.host;
  bool _camera = false, _ready = false;

  @override
  void initState() {
    super.initState();
    call.prepare().then((_) {
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  void dispose() {
    call.unprepare();
    super.dispose();
  }

  Future<void> _join() async {
    final ok = await call.join(mic: _mic, camera: _camera);
    if (!mounted) return;
    if (ok) {
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => CallScreen(call)),
      );
    }
  }

  String get _estimate => switch (call.state.mode) {
    CallMode.voice => 'About 0.3 GB an hour',
    CallMode.balanced => 'About 1.2 GB an hour with 10 cameras',
    CallMode.all => 'About 2.2 GB an hour with 10 cameras',
  };

  @override
  Widget build(BuildContext context) => CallView(
    call,
    builder: (context, state) {
      final denied = _ready && call.local == null;
      final full = call.problem == 'call_full';
      return AppPage(
        title: 'Join the call',
        subtitle: state.mode.label,
        footer: [
          if (denied) ...[
            ActionButton(
              'Open phone settings',
              onPressed: Device.instance.openAppSettings,
            ),
            ActionButton.plain('Join to listen', onPressed: _join),
          ] else
            ActionButton(
              call.joining ? 'Joining…' : 'Join call',
              onPressed: _ready && !call.joining && state.on ? _join : null,
            ),
        ],
        children: [
          if (!state.on) const Callout('The call has ended', 'Go back to bid.'),
          if (call.problem != null)
            Callout.bad(
              full ? 'The call is full' : 'Not joined',
              full
                  ? '$maxPeople people are on it, the most it can hold. You can bid as usual and join when someone leaves.'
                  : auctionMessage(call.problem!),
            ),
          if (denied)
            const EmptyState(
              '!',
              'Crex cannot use your microphone',
              'Allow it in the phone settings, or join to listen only.',
            )
          else ...[
            CallTile(
              name: 'You',
              height: 220,
              mic: _mic,
              video: call.local?.preview(),
              note: _camera ? null : 'Camera off',
            ),
            CardBox(
              padding: 0,
              child: Column(
                children: [
                  switchRow(
                    'Microphone',
                    _mic,
                    (v) => setState(() => _mic = v),
                  ),
                  if (state.camerasAllowed)
                    switchRow('Camera', _camera, (v) async {
                      await call.local?.setCamera(v);
                      if (mounted) {
                        setState(
                          () => _camera = call.local?.hasCamera ?? false,
                        );
                      }
                    }),
                ],
              ),
            ),
            CardBox(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_estimate, style: display(15)),
                  Text(
                    'An estimate. Turn your camera off to use less. '
                    'People on the call can see your network address.',
                    style: muted.copyWith(fontSize: 12),
                  ),
                ],
              ),
            ),
            const Callout(
              'Sitting in the same room?',
              'Use earphones, or keep your mic off, to avoid echo.',
            ),
          ],
        ],
      );
    },
  );
}

/// Asks once when the auctioneer starts the call.
Future<void> inviteSheet(BuildContext context, CallController call) async {
  final join = await showSheet<bool>(
    context,
    (sheet, _) => [
      Text('${call.state.hostName} started the call', style: display(21)),
      const Text('You can keep bidding with or without the call.'),
      ActionButton('Join call', onPressed: () => Navigator.pop(sheet, true)),
      ActionButton.plain('Not now', onPressed: () => Navigator.pop(sheet)),
    ],
  );
  if (join == true && context.mounted) await openPreJoin(context, call);
}

Future<void> askedSheet(BuildContext context, CallController call) =>
    showSheet<void>(
      context,
      (sheet, _) => [
        Text('${call.state.hostName} asks you to speak', style: display(21)),
        const Text('Your mic stays off until you switch it on.'),
        ActionButton(
          'Unmute',
          onPressed: () {
            Navigator.pop(sheet);
            call.setMic(true);
          },
        ),
        ActionButton.plain('Stay muted', onPressed: () => Navigator.pop(sheet)),
      ],
    );

Future<void> removedSheet(BuildContext context) => showSheet<void>(
  context,
  (sheet, _) => [
    Text('You were removed from the call', style: display(21)),
    const Text(
      'You are still in the auction. Ask the auctioneer to let you back in.',
    ),
    ActionButton('OK', onPressed: () => Navigator.pop(sheet)),
  ],
);
