import 'package:material_ui/material_ui.dart';

import '../playback/playback_handler.dart';

/// The Play/Stop control: labelled exactly `Play` or `Stop` (device scripts
/// tap it by label) and keyed `playStop` (integration tests read its text).
final class PlayStopButton extends StatelessWidget {
  const PlayStopButton({super.key, required this.handler});

  final PlaybackHandler handler;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: handler.phase,
    builder: (context, phase, _) {
      final on =
          phase == PlaybackPhase.playing || phase == PlaybackPhase.interrupted;
      final scheme = Theme.of(context).colorScheme;
      return Semantics(
        container: true,
        identifier: 'playStop',
        child: FilledButton.icon(
          key: const Key('playStop'),
          style: FilledButton.styleFrom(
            backgroundColor: on
                ? scheme.surfaceContainerHighest
                : scheme.primary,
            foregroundColor: on ? scheme.onSurface : scheme.onPrimary,
          ),
          onPressed: handler.toggle,
          icon: Icon(on ? Icons.stop_rounded : Icons.play_arrow_rounded),
          label: Text(on ? 'Stop' : 'Play'),
        ),
      );
    },
  );
}
