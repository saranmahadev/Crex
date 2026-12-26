import 'package:material_ui/material_ui.dart';

import '../../design/app_colors.dart';
import '../../design/auction_ui.dart';
import '../call_controller.dart';
import '../call_models.dart';
import '../media.dart';

String initials(String name) {
  final words = name.trim().split(RegExp(r'\s+'));
  return words.take(2).map((w) => w.isEmpty ? '' : w[0]).join().toUpperCase();
}

/// Rebuilds a sheet or screen as the call changes.
class CallView extends StatelessWidget {
  const CallView(this.call, {super.key, required this.builder});

  final CallController call;
  final Widget Function(BuildContext, CallState) builder;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: call,
    builder: (context, _) => builder(context, call.state),
  );
}

/// A round switch with its name under it.
class CallButton extends StatelessWidget {
  const CallButton(
    this.icon,
    this.label, {
    super.key,
    required this.onPressed,
    this.off = false,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool off, danger;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    spacing: 4,
    children: [
      IconButton(
        onPressed: onPressed,
        tooltip: label,
        iconSize: 24,
        style: IconButton.styleFrom(
          fixedSize: const Size(54, 54),
          backgroundColor: danger
              ? AppColors.error
              : off
              ? AppColors.surface
              : AppColors.secondary,
          foregroundColor: off && !danger
              ? AppColors.primary
              : AppColors.surface,
          disabledBackgroundColor: AppColors.secondary,
          disabledForegroundColor: AppColors.muted,
        ),
        icon: Icon(icon),
      ),
      ExcludeSemantics(
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: AppColors.onDarkMuted,
          ),
        ),
      ),
    ],
  );
}

/// One person on the call: their picture, or their initials.
class CallTile extends StatelessWidget {
  const CallTile({
    super.key,
    required this.name,
    required this.video,
    required this.height,
    this.speaking = false,
    this.mic = true,
    this.note,
  });

  final String name;
  final Widget? video;
  final double height;
  final bool speaking, mic;
  final String? note;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$name${mic ? '' : ', mic off'}${note == null ? '' : ', $note'}',
    child: Container(
      height: height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.secondary,
        borderRadius: BorderRadius.circular(14),
      ),
      foregroundDecoration: speaking
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.accent, width: 3),
            )
          : null,
      child: Stack(
        fit: StackFit.expand,
        children: [
          video ?? Center(child: Avatar(initials(name), size: height * .42)),
          Positioned(
            left: 6,
            bottom: 6,
            right: 6,
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: .75),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    if (!mic)
                      const Icon(
                        Icons.mic_off,
                        size: 12,
                        color: AppColors.surface,
                      ),
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.surface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (note != null)
            Positioned(
              right: 6,
              top: 6,
              child: Text(
                note!,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: AppColors.onDarkMuted,
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// What to write on the tile of someone else.
String? linkNote(Peer? peer, CallPerson p) {
  if (peer == null || peer.state == LinkState.connecting) return 'Connecting';
  if (peer.unreachable) return 'No connection';
  if (peer.state != LinkState.connected) return 'Reconnecting';
  return p.cam ? null : 'Camera off';
}

Widget switchRow(
  String title,
  bool value,
  ValueChanged<bool> onChanged, [
  String? subtitle,
]) => SwitchListTile(
  contentPadding: const EdgeInsets.symmetric(horizontal: 14),
  title: Text(
    title,
    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
  ),
  subtitle: subtitle == null
      ? null
      : Text(subtitle, style: muted.copyWith(fontSize: 12)),
  value: value,
  onChanged: onChanged,
);
