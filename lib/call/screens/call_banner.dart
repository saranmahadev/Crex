/// The call as the auction screens see it: a strip under the header, and the
/// questions it asks.
library;

import 'package:material_ui/material_ui.dart';

import '../../design/app_colors.dart';
import '../../design/auction_ui.dart';
import '../call_controller.dart';
import '../call_models.dart';
import '../media.dart';
import 'call_common.dart';
import 'call_screen.dart';
import 'call_sheets.dart';

/// Wraps the auction: shows the strip on its pages and prompts when needed.
class CallHost extends StatefulWidget {
  const CallHost({super.key, required this.call, required this.child});

  final CallController call;
  final Widget child;

  @override
  State<CallHost> createState() => _CallHostState();
}

class _CallHostState extends State<CallHost> {
  CallController get call => widget.call;
  late final _banner = CallBanner(call);
  String? _invited;
  int _asked = 0;
  CallExit? _exit;

  @override
  void initState() {
    super.initState();
    call.addListener(_prompt);
  }

  @override
  void dispose() {
    call.removeListener(_prompt);
    super.dispose();
  }

  void _prompt() {
    final state = call.state;
    final invite =
        state.on &&
        !state.host &&
        !state.removed &&
        !call.joined &&
        !call.joining &&
        _invited != state.id;
    final asked = call.asked > _asked;
    // The call screen says this itself as it closes.
    final removed =
        call.exit == CallExit.removed &&
        _exit != CallExit.removed &&
        !CallScreen.isOpen;
    if (invite) _invited = state.id;
    _asked = call.asked;
    _exit = call.exit;
    if (!invite && !asked && !removed) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (removed) {
        removedSheet(context);
      } else if (asked) {
        askedSheet(context, call);
      } else {
        inviteSheet(context, call);
      }
    });
  }

  @override
  Widget build(BuildContext context) =>
      PageBanner(banner: _banner, child: widget.child);
}

class CallBanner extends StatelessWidget {
  const CallBanner(this.call, {super.key});
  final CallController call;

  @override
  Widget build(BuildContext context) => CallView(call, builder: _build);

  Widget _build(BuildContext context, CallState state) {
    Widget framed(Widget child) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: child,
    );
    if (!state.on) {
      return call.canStart
          ? framed(
              CardBox(
                padding: 0,
                child: RowItem(
                  title: 'Voice and video call',
                  subtitle: 'Off. Only you can start it.',
                  trailing: FilledButton(
                    onPressed: () => startCallSheet(context, call),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 44),
                    ),
                    child: const Text('Start'),
                  ),
                ),
              ),
            )
          : const SizedBox.shrink();
    }
    if (!call.joined) {
      return framed(
        CardBox(
          colour: AppColors.primary,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Call is on · ${state.people.length} people',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.surface,
                  ),
                ),
              ),
              if (!state.removed)
                FilledButton(
                  onPressed: () => openPreJoin(context, call),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    backgroundColor: AppColors.accent,
                    foregroundColor: AppColors.primary,
                  ),
                  child: const Text('Join'),
                ),
            ],
          ),
        ),
      );
    }
    final speaker = state.person(state.speaker);
    final lost = call.peers.values.any(
      (p) => p.state == LinkState.disconnected || p.state == LinkState.failed,
    );
    final label = lost
        ? 'Reconnecting the call… bidding still works'
        : speaker == null
        ? 'On the call · tap to see everyone'
        : '${speaker.user == call.me ? 'You are' : '${speaker.name} is'} speaking';
    return framed(
      CardBox(
        colour: AppColors.primary,
        padding: 10,
        onTap: () => Navigator.of(context)
            .push<void>(MaterialPageRoute(builder: (_) => CallScreen(call))),
        child: Row(
          spacing: 10,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.onDarkMuted,
                    ),
                  ),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final p in state.people.take(5))
                        Avatar(initials(p.name), size: 32),
                      if (state.people.length > 5)
                        Avatar('+${state.people.length - 5}', size: 32),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: call.micOn ? 'Mute' : 'Unmute',
              onPressed: call.listenOnly || (state.mine?.micBlocked ?? false)
                  ? null
                  : () => call.setMic(!call.micOn),
              style: IconButton.styleFrom(
                backgroundColor: call.micOn
                    ? AppColors.accent
                    : AppColors.surface,
                foregroundColor: AppColors.primary,
                disabledBackgroundColor: AppColors.surface,
              ),
              icon: Icon(call.micOn ? Icons.mic : Icons.mic_off),
            ),
          ],
        ),
      ),
    );
  }
}
