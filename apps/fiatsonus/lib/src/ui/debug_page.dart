import 'package:material_ui/material_ui.dart';

import '../engine/engine_stats.dart';
import '../playback/playback_handler.dart';
import '../playback/sleep_timer.dart';
import 'app_theme.dart';
import 'play_stop_button.dart';

/// The hidden page behind a long press on the title: the playback phase,
/// the engine's counters, the last error and the timer state, with its own
/// Play/Stop for the integration tests.
final class DebugPage extends StatelessWidget {
  const DebugPage({
    super.key,
    required this.handler,
    required this.sampleRate,
    required this.sinkId,
  });

  final PlaybackHandler handler;
  final int sampleRate;
  final String sinkId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Debug')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpace.m),
        children: [
          PlayStopButton(handler: handler),
          const SizedBox(height: AppSpace.m),
          _Panel(
            title: 'Playback',
            children: [
              ValueListenableBuilder(
                valueListenable: handler.phase,
                builder: (context, phase, _) => Text(
                  phase.name,
                  key: const Key('phase'),
                  style: text.labelLarge,
                ),
              ),
              ValueListenableBuilder(
                valueListenable: handler.lastError,
                builder: (context, error, _) => error == null
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(top: AppSpace.s),
                        child: Text(
                          error,
                          key: const Key('error'),
                          style: text.bodyMedium?.copyWith(
                            color: theme.colorScheme.error,
                          ),
                        ),
                      ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          _Panel(
            title: 'Engine',
            children: [
              ValueListenableBuilder(
                valueListenable: handler.stats,
                builder: (context, stats, _) => Text(
                  stats == null ? '—' : _statsText(stats),
                  key: const Key('stats'),
                  style: text.bodyMedium?.copyWith(
                    fontFeatures: AppText.tabularFigures,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          _Panel(
            title: 'Timer',
            children: [
              ListenableBuilder(
                listenable: Listenable.merge([
                  handler.sleepTimer,
                  handler.sleepTimerEnd,
                ]),
                builder: (context, _) => Text(
                  _timerText(
                    handler.sleepTimer.value,
                    handler.sleepTimerEnd.value,
                  ),
                  key: const Key('debugTimer'),
                ),
              ),
              ValueListenableBuilder(
                valueListenable: handler.soundscapeId,
                builder: (context, id, _) => Text('soundscape: $id'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _statsText(EngineStats stats) => [
    'sink: $sinkId',
    'rate: $sampleRate Hz',
    'render: ${(stats.renderRatio * 100).toStringAsFixed(2)} %',
    'underruns: ${stats.underruns}',
    'starved: ${(stats.starvedMicros / 1000).toStringAsFixed(1)} ms',
    'overlaps: ${stats.overlaps}',
    'faults: ${stats.faults}',
    'frames: ${stats.frames}',
  ].join('\n');
}

/// One titled group of debug readouts on a raised surface.
final class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(AppSize.tileRadius),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.m),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                title,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: AppSpace.s),
            ...children,
          ],
        ),
      ),
    );
  }
}

String _timerText(Duration choice, DateTime? end) {
  if (choice == Duration.zero) return 'timer: off';
  final label = sleepTimerLabel(choice);
  return end == null
      ? 'timer: $label, idle'
      : 'timer: $label, ends ${end.toIso8601String()}';
}
