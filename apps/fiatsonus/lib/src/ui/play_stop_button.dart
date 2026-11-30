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
      return Semantics(
        container: true,
        identifier: 'playStop',
        child: FilledButton.tonalIcon(
          key: const Key('playStop'),
          onPressed: handler.toggle,
          icon: Icon(on ? Icons.stop : Icons.play_arrow),
          label: Text(on ? 'Stop' : 'Play'),
        ),
      );
    },
  );
}
