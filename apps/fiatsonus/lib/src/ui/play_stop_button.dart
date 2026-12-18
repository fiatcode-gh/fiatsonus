import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../playback/playback_handler.dart';
import 'app_theme.dart';

/// The Play/Stop control: labelled exactly `Play` or `Stop` (device scripts
/// tap it by label) and keyed `playStop`. Round with an icon only on the
/// main screen; a stadium with the label as text elsewhere (integration
/// tests read that text on the debug page). A state change eases over
/// [AppMotion.medium], at once under reduced motion; the label swaps at once,
/// so there is one `Text` (stadium) or one spoken label (round) at every
/// frame.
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
      final icon = _icon(
        context,
        Icon(
          on ? Icons.stop_rounded : Icons.play_arrow_rounded,
          key: ValueKey(on),
          semanticLabel: round ? label : null,
        ),
      );
      return Semantics(
        container: true,
        identifier: 'playStop',
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: on ? 1 : 0),
          duration: AppMotion.of(context, AppMotion.medium),
          curve: AppMotion.standard,
          builder: (context, t, _) => round
              ? FilledButton(
                  key: const Key('playStop'),
                  style: FilledButton.styleFrom(
                    fixedSize: const Size.square(AppSize.playRound),
                    minimumSize: const Size.square(AppSize.playRound),
                    shape: const CircleBorder(),
                    padding: EdgeInsets.zero,
                    iconSize: AppSize.playIcon,
                    // The tween is the transition; Material's own would trail
                    // every ring step by its 200 ms.
                    animationDuration: Duration.zero,
                    backgroundColor: scheme.surfaceContainer,
                    foregroundColor: scheme.primary,
                    side: BorderSide(
                      color: scheme.primary.withValues(
                        alpha: lerpDouble(
                          AppPlay.ringIdleAlpha,
                          AppPlay.ringPlayingAlpha,
                          t,
                        )!,
                      ),
                      width: AppSize.playRing,
                    ),
                  ),
                  onPressed: handler.toggle,
                  child: icon,
                )
              : FilledButton.icon(
                  key: const Key('playStop'),
                  style: FilledButton.styleFrom(
                    animationDuration: Duration.zero,
                    backgroundColor: Color.lerp(
                      scheme.primary,
                      scheme.surfaceContainerHighest,
                      t,
                    ),
                    foregroundColor: Color.lerp(
                      scheme.onPrimary,
                      scheme.onSurface,
                      t,
                    ),
                  ),
                  onPressed: handler.toggle,
                  icon: icon,
                  label: Text(label),
                ),
        ),
      );
    },
  );

  /// [icon] as is under reduced motion; else fading and scaling in from 0.8
  /// over the outgoing icon, which is kept out of semantics; the incoming
  /// icon's label is spoken from its first, transparent frame.
  static Widget _icon(BuildContext context, Icon icon) =>
      MediaQuery.disableAnimationsOf(context)
      ? icon
      : AnimatedSwitcher(
          duration: AppMotion.medium,
          switchInCurve: AppMotion.standard,
          switchOutCurve: AppMotion.standard,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            alwaysIncludeSemantics: true,
            child: ScaleTransition(
              scale: Tween(begin: 0.8, end: 1.0).animate(animation),
              child: child,
            ),
          ),
          layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.center,
            children: [
              for (final child in previous) ExcludeSemantics(child: child),
              ?current,
            ],
          ),
          child: icon,
        );
}
