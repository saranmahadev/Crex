/// Everyone on the call, with bidding still in reach.
library;

import 'package:material_ui/material_ui.dart';

import '../../auction/data/auction_repository.dart';
import '../../auction/money.dart';
import '../../design/app_colors.dart';
import '../../design/auction_ui.dart';
import '../call_controller.dart';
import '../call_models.dart';
import 'call_common.dart';
import 'call_people.dart';
import 'call_sheets.dart';

/// What the auction puts above the call's buttons, so a bid is one tap away.
typedef BidDock = Widget Function(BuildContext context);

class CallScreen extends StatefulWidget {
  const CallScreen(this.call, {super.key});

  final CallController call;

  /// Set by the auction screen that owns the call.
  static BidDock? dock;

  static int _open = 0;
  static bool get isOpen => _open > 0;

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  CallController get call => widget.call;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    CallScreen._open++;
  }

  @override
  void dispose() {
    CallScreen._open--;
    super.dispose();
  }

  /// Closes this screen and anything opened from it once off the call.
  void _close() {
    if (_leaving) return;
    _leaving = true;
    final here = ModalRoute.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || here == null) return;
      final navigator = Navigator.of(context)
        ..popUntil((r) => r == here)
        ..pop();
      // Said after closing, so it is not closed along with this screen.
      if (call.exit == CallExit.removed) {
        removedSheet(navigator.overlay!.context);
      }
    });
  }

  @override
  Widget build(BuildContext context) => CallView(
    call,
    builder: (context, state) {
      if (!call.joined) _close();
      return Scaffold(
        backgroundColor: AppColors.primary,
        body: SafeArea(
          child: Column(
            children: [
              _header(state),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: spaced(_body(state), 8),
                ),
              ),
              if (CallScreen.dock != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: CallScreen.dock!(context),
                ),
              _controls(state),
            ],
          ),
        ),
      );
    },
  );

  Widget _header(CallState state) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 8, 16, 8),
    child: Row(
      children: [
        const BackButton(color: AppColors.surface),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Auction call', style: display(22, AppColors.surface)),
              Text(
                '${state.mode.label} · ${state.people.length} on the call',
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.onDarkMuted,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  List<Widget> _body(CallState state) {
    final everyone = state.people;
    final shown =
        state.person(state.speaker) ??
        everyone.where((p) => p.host).firstOrNull ??
        everyone.firstOrNull;
    final others = [
      for (final p in everyone)
        if (p.user != shown?.user) p,
    ];
    final unreachable = [
      for (final p in everyone)
        if (call.peers[p.user]?.unreachable ?? false) p.name,
    ];
    return [
      if (call.listenOnly)
        const Callout(
          'Listening only',
          'Crex has no microphone permission on this phone.',
        ),
      if (state.mine?.micBlocked ?? false)
        Callout(
          'Your mic is blocked',
          '${state.hostName} blocked it. Raise your hand to speak.',
        ),
      if (call.weak)
        const Callout(
          'Your network is weak',
          'Video is lowered or paused so voice stays clear.',
        ),
      if (call.problem != null) Callout('Call', auctionMessage(call.problem!)),
      if (shown != null) _tile(shown, 220),
      if (others.isNotEmpty)
        GridView.count(
          crossAxisCount: 3,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: state.mode == CallMode.voice ? 1.4 : 1,
          children: [for (final p in others) _tile(p, 100)],
        ),
      if (unreachable.isNotEmpty) ...[
        Callout(
          'You and ${unreachable.join(', ')} cannot hear each other',
          'Your networks do not allow a direct link. Switching between Wi-Fi '
              'and mobile data may help. Bidding is not affected.',
        ),
        ActionButton('Try again', onPressed: call.retryAll),
      ],
    ];
  }

  Widget _tile(CallPerson p, double height) {
    final mine = p.user == call.me;
    final peer = call.peers[p.user];
    final note = mine ? (call.camOn ? null : 'Camera off') : linkNote(peer, p);
    // In Voice first only the speaker's picture is sent.
    final pictured = mine
        ? call.camOn
        : p.cam &&
              (call.state.mode != CallMode.voice ||
                  call.state.speaker == p.user) &&
              (!call.saveData || call.state.speaker == p.user);
    return CallTile(
      key: ValueKey(p.user),
      name: mine ? 'You' : p.name,
      height: height,
      speaking: call.state.speaker == p.user,
      mic: mine ? call.micOn : p.mic,
      note: note,
      video: !pictured
          ? null
          : mine
          ? call.local?.preview()
          : peer?.link?.video(),
    );
  }

  Widget _controls(CallState state) {
    final blocked = state.mine?.micBlocked ?? false;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      child: Column(
        spacing: 10,
        children: [
          if (blocked)
            ActionButton(
              call.hand ? 'Lower hand' : 'Raise hand',
              onPressed: () => call.setHand(!call.hand),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              CallButton(
                call.micOn ? Icons.mic : Icons.mic_off,
                'Mic',
                off: !call.micOn,
                onPressed: call.listenOnly || blocked
                    ? null
                    : () => call.setMic(!call.micOn),
              ),
              CallButton(
                call.camOn ? Icons.videocam : Icons.videocam_off,
                'Camera',
                off: !call.camOn,
                onPressed:
                    call.listenOnly ||
                        !state.camerasAllowed ||
                        (state.mine?.camBlocked ?? false)
                    ? null
                    : () => call.setCamera(!call.camOn),
              ),
              CallButton(
                Icons.volume_up,
                'Audio',
                onPressed: () => callSettingsSheet(context, call),
              ),
              CallButton(
                Icons.people,
                'People',
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(builder: (_) => PeopleScreen(call)),
                ),
              ),
              CallButton(
                Icons.call_end,
                state.host ? 'End' : 'Leave',
                danger: true,
                onPressed: () => leaveSheet(context, call),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The player on the block and the bid button, for a team on the call screen.
class BidBar extends StatelessWidget {
  const BidBar({
    super.key,
    required this.player,
    required this.detail,
    this.amount,
    this.onBid,
  });

  final String player, detail;
  final int? amount;
  final VoidCallback? onBid;

  @override
  Widget build(BuildContext context) => CardBox(
    padding: 10,
    child: Row(
      spacing: 10,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                player,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              Text(detail, style: muted.copyWith(fontSize: 12)),
            ],
          ),
        ),
        if (amount != null)
          FilledButton(
            onPressed: onBid,
            style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
            child: Text('Bid ${formatCp(amount!)}'),
          ),
      ],
    ),
  );
}
