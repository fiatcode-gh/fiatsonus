import 'package:material_ui/material_ui.dart';

import '../playback/playback_handler.dart';
import 'app_theme.dart';

/// The Play/Stop control: labelled exactly `Play` or `Stop` (device scripts
/// tap it by label) and keyed `playStop`. Round with an icon only on the
/// main screen; a stadium with the label as text elsewhere (integration
/// tests read that text on the debug page).
final class PlayStopButton extends StatelessWidget {
  const PlayStopButton({super.key, required this.handler, this.round = false});

  final PlaybackHandler handler;

  /// An 88 dp ringed disc whose icon carries the label (true), or the
  /// full-width stadium with a `Text` label (false).
  final bool round;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: handler.phase,
    builder: (context, phase, _) {
      final on =
          phase == PlaybackPhase.playing || phase == PlaybackPhase.interrupted;
      final scheme = Theme.of(context).colorScheme;
      final label = on ? 'Stop' : 'Play';
      final icon = on ? Icons.stop_rounded : Icons.play_arrow_rounded;
      return Semantics(
        container: true,
        identifier: 'playStop',
        child: round
            ? FilledButton(
                key: const Key('playStop'),
                style: FilledButton.styleFrom(
                  fixedSize: const Size.square(AppSize.playRound),
                  minimumSize: const Size.square(AppSize.playRound),
                  shape: const CircleBorder(),
                  padding: EdgeInsets.zero,
                  iconSize: AppSize.playIcon,
                  backgroundColor: scheme.surfaceContainer,
                  foregroundColor: scheme.primary,
                  side: BorderSide(
                    color: scheme.primary.withValues(
                      alpha: on
                          ? AppPlay.ringPlayingAlpha
                          : AppPlay.ringIdleAlpha,
                    ),
                    width: AppSize.playRing,
                  ),
                ),
                onPressed: handler.toggle,
                child: Icon(icon, semanticLabel: label),
              )
            : FilledButton.icon(
                key: const Key('playStop'),
                style: FilledButton.styleFrom(
                  backgroundColor: on
                      ? scheme.surfaceContainerHighest
                      : scheme.primary,
                  foregroundColor: on ? scheme.onSurface : scheme.onPrimary,
                ),
                onPressed: handler.toggle,
                icon: Icon(icon),
                label: Text(label),
              ),
      );
    },
  );
}
