/// Who is on the call, the auctioneer's controls, sound and data.
library;

import 'package:material_ui/material_ui.dart';

import '../../design/auction_ui.dart';
import '../call_controller.dart';
import '../call_models.dart';
import '../media.dart';
import 'call_common.dart';
import 'call_sheets.dart';

String _status(CallController call, CallPerson p) {
  if (p.user == call.me) return 'You';
  final peer = call.peers[p.user];
  if (p.hand) return 'Hand raised';
  if (p.user == call.state.speaker) return 'Speaking';
  if (peer?.unreachable ?? false) return 'Cannot connect';
  if (peer?.state != LinkState.connected) return 'Connecting';
  if (p.micBlocked) return 'Mic blocked';
  return p.host ? 'Auctioneer' : 'Connected';
}

class PeopleScreen extends StatelessWidget {
  const PeopleScreen(this.call, {super.key});
  final CallController call;

  @override
  Widget build(BuildContext context) => CallView(
    call,
    builder: (context, state) => AppPage(
      title: 'On the call',
      subtitle: '${state.people.length} of 10',
      footer: state.host
          ? [
              ButtonRow([
                ActionButton.plain(
                  'Mute all',
                  onPressed: () => call.run('call_moderate', {
                    'who': null,
                    'action': 'mute_all',
                  }),
                ),
                ActionButton.plain(
                  'Change mode',
                  onPressed: () => modeSheet(context, call),
                ),
              ]),
              ActionButton.danger(
                'End call for everyone',
                onPressed: () => call.run('call_end'),
              ),
            ]
          : [
              ActionButton(
                call.hand ? 'Lower hand' : 'Raise hand',
                onPressed: () => call.setHand(!call.hand),
              ),
              ActionButton.plain(
                'Back to call',
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ],
      children: [
        ListCard([
          for (final p in state.people)
            RowItem(
              lead: Avatar(initials(p.name)),
              title: p.name,
              subtitle: _status(call, p),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  if (p.hand) const Icon(Icons.pan_tool, size: 18),
                  Icon(
                    p.mic ? Icons.mic : Icons.mic_off,
                    size: 18,
                    semanticLabel: p.mic ? 'Mic on' : 'Mic off',
                  ),
                  Icon(
                    p.cam ? Icons.videocam : Icons.videocam_off,
                    size: 18,
                    semanticLabel: p.cam ? 'Camera on' : 'Camera off',
                  ),
                ],
              ),
              onTap: state.host && p.user != call.me
                  ? () => _personSheet(context, call, p)
                  : null,
            ),
        ]),
        if (state.host && state.removedPeople.isNotEmpty) ...[
          const Heading('Removed'),
          ListCard([
            for (final p in state.removedPeople)
              RowItem(
                title: p.name,
                trailing: TextButton(
                  onPressed: () => call.run('call_moderate', {
                    'who': p.user,
                    'action': 'readmit',
                  }),
                  child: const Text('Let back in'),
                ),
              ),
          ]),
        ],
        if (state.away.isNotEmpty)
          Text('Not on the call: ${state.away.join(', ')}', style: muted),
      ],
    ),
  );
}

Future<void> _personSheet(
  BuildContext context,
  CallController call,
  CallPerson person,
) => showSheet<void>(context, (sheet, _) {
  final p = call.state.person(person.user) ?? person;
  Widget act(String label, String action, [ButtonKind? kind]) => ActionButton(
    label,
    kind: kind ?? ButtonKind.plain,
    onPressed: () {
      Navigator.pop(sheet);
      call.run('call_moderate', {'who': p.user, 'action': action});
    },
  );
  return [
    Text(p.name, style: display(19)),
    act('Ask to speak', 'ask', ButtonKind.primary),
    if (p.mic) act('Mute', 'mute'),
    if (p.cam) act('Turn camera off', 'camera_off'),
    p.micBlocked
        ? act('Allow mic', 'allow_mic')
        : act('Block mic until I allow it', 'block_mic'),
    p.camBlocked
        ? act('Allow camera', 'allow_cam')
        : act('Block camera', 'block_cam'),
    if (p.hand) act('Lower hand', 'lower_hand'),
    act('Remove from call', 'remove', ButtonKind.danger),
  ];
});

Future<void> modeSheet(BuildContext context, CallController call) =>
    showSheet<void>(
      context,
      (sheet, _) => [
        Text('Call mode', style: display(21)),
        const Text('Changes for everyone at once.'),
        for (final m in CallMode.values)
          modeChoice(m, m == call.state.mode, () {
            Navigator.pop(sheet);
            call.run('call_mode', {'mode': m.name});
          }),
      ],
    );

Future<void> leaveSheet(BuildContext context, CallController call) =>
    showSheet<void>(context, (sheet, _) {
      final host = call.state.host;
      return [
        Text(
          host ? 'End the call for everyone?' : 'Leave the call?',
          style: display(21),
        ),
        Text(
          host ? 'The auction carries on. You can start a new call later.' : 'You stay in the auction and can keep bidding. You can rejoin any time.',
        ),
        if (host)
          ActionButton.danger(
            'End call',
            onPressed: () {
              Navigator.pop(sheet);
              call.run('call_end');
            },
          ),
        ActionButton(
          host ? 'Leave, keep it on' : 'Leave call',
          kind: host ? ButtonKind.plain : ButtonKind.danger,
          onPressed: () {
            Navigator.pop(sheet);
            call.leave();
          },
        ),
        ActionButton.plain('Stay', onPressed: () => Navigator.pop(sheet)),
      ];
    });

Future<void> callSettingsSheet(BuildContext context, CallController call) =>
    showSheet<void>(
      context,
      (sheet, set) => [
        Text('Audio and data', style: display(20)),
        Segments<bool>(
          options: const {true: 'Speaker', false: 'Earpiece'},
          value: call.speakerphone,
          onChanged: (v) async {
            await call.setSpeakerphone(v);
            if (sheet.mounted) set(() {});
          },
        ),
        Text(
          'A Bluetooth or wired headset is used when connected.',
          style: muted.copyWith(fontSize: 12),
        ),
        CardBox(
          padding: 0,
          child: switchRow('Save data', call.saveData, (v) async {
            await call.setSaveData(v);
            if (sheet.mounted) set(() {});
          }, 'Receive voice and the speaker only'),
        ),
        ButtonRow([
          ActionButton.plain(
            'Flip camera',
            onPressed: call.camOn ? () => call.local?.flipCamera() : null,
          ),
          ActionButton.plain(
            'Data used',
            onPressed: () {
              Navigator.pop(sheet);
              Navigator.of(context).push<void>(
                MaterialPageRoute(builder: (_) => DataUsedScreen(call)),
              );
            },
          ),
        ]),
        ActionButton('Done', onPressed: () => Navigator.pop(sheet)),
      ],
    );

String bytes(int b) => b < 1000000
    ? '${(b / 1000).round()} KB'
    : b < 1000000000
    ? '${(b / 1000000).toStringAsFixed(b < 10000000 ? 1 : 0)} MB'
    : '${(b / 1000000000).toStringAsFixed(2)} GB';

class DataUsedScreen extends StatelessWidget {
  const DataUsedScreen(this.call, {super.key});
  final CallController call;

  @override
  Widget build(BuildContext context) => CallView(
    call,
    builder: (context, state) {
      final since = call.joinedAt;
      final seconds = since == null
          ? 0
          : call.now().difference(since).inSeconds;
      String rate(int b) => seconds < 1
          ? '—'
          : '${(b * 8 / seconds / 1000000).toStringAsFixed(2)} Mbps';
      return AppPage(
        title: 'Data used',
        subtitle: 'This call · measured',
        children: [
          CardBox(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Total'),
                Text(bytes(call.meter.total), style: display(34)),
                Text('Over ${seconds ~/ 60} minutes', style: muted),
              ],
            ),
          ),
          ListCard([
            RowItem(
              title: 'Sent',
              subtitle: 'Average ${rate(call.meter.sent)}',
              trailing: Text(bytes(call.meter.sent)),
            ),
            RowItem(
              title: 'Received',
              subtitle: 'Average ${rate(call.meter.received)}',
              trailing: Text(bytes(call.meter.received)),
            ),
            RowItem(
              title: 'Camera on',
              subtitle: '${call.cameraOn.inMinutes} minutes',
            ),
            RowItem(
              title: 'Picture lowered',
              subtitle: '${call.lowered} times for a weak network',
            ),
          ]),
        ],
      );
    },
  );
}
