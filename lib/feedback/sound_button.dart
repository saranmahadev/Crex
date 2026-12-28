/// The header icon that opens this phone's sound and vibration switches.
library;

import 'package:material_ui/material_ui.dart';

import '../design/app_colors.dart';
import '../design/auction_ui.dart';
import '../platform/kind.dart';
import 'cues.dart';

class SoundButton extends StatelessWidget {
  const SoundButton({super.key});

  @override
  Widget build(BuildContext context) {
    final cues = Cues.instance..load();
    return ValueListenableBuilder(
      valueListenable: cues.prefs,
      builder: (context, prefs, _) => IconButton(
        tooltip: 'Sound and vibration',
        color: AppColors.surface,
        icon: Icon(
          prefs.sound
              ? Icons.volume_up_outlined
              : prefs.haptics
              ? Icons.vibration
              : Icons.volume_off_outlined,
        ),
        onPressed: () => _open(context),
      ),
    );
  }

  Future<void> _open(BuildContext context) {
    final cues = Cues.instance;
    return showSheet<void>(
      context,
      (sheet, _) => [
        Text('Sound and vibration', style: display(21)),
        const Text('For this phone only.', style: muted),
        ValueListenableBuilder(
          valueListenable: cues.prefs,
          builder: (context, prefs, _) => ListCard([
            SwitchListTile(
              title: const Text('Sound'),
              value: prefs.sound,
              onChanged: (v) => cues.update(prefs.copyWith(sound: v)),
            ),
            if (!isDesktop)
              SwitchListTile(
                title: const Text('Vibration'),
                value: prefs.haptics,
                onChanged: (v) => cues.update(prefs.copyWith(haptics: v)),
              ),
            SwitchListTile(
              title: const Text('Clock ticks'),
              subtitle: const Text('The last five seconds'),
              value: prefs.ticks,
              onChanged: (v) => cues.update(prefs.copyWith(ticks: v)),
            ),
          ]),
        ),
        ActionButton.plain('Done', onPressed: () => Navigator.pop(sheet)),
      ],
    );
  }
}
