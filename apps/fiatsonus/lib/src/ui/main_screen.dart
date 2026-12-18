import 'package:material_ui/material_ui.dart';

import '../playback/playback_handler.dart';
import '../playback/sleep_timer.dart';
import '../settings/settings_controller.dart';
import 'adjust_sheet.dart';
import 'app_theme.dart';
import 'debug_page.dart';
import 'level_demand.dart';
import 'play_stop_button.dart';
import 'seed_wave.dart';
import 'soundscape_hero.dart';
import 'timer_sheet.dart';

/// The app's screen: the selected soundscape as the hero, the seed wave,
/// the round Play/Stop, the status line and the pills that open the timer
/// and adjust sheets; it scrolls only when large text needs it.
final class MainScreen extends StatelessWidget {
  const MainScreen({
    super.key,
    required this.handler,
    required this.settings,
    required this.sampleRate,
    required this.sinkId,
  });

  final PlaybackHandler handler;
  final SettingsController settings;
  final int sampleRate;
  final String sinkId;

  void _openDebugPage(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          DebugPage(handler: handler, sampleRate: sampleRate, sinkId: sinkId),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      // One node: the lockup's label names the long-press target.
      title: MergeSemantics(
        child: GestureDetector(
          key: const Key('appTitle'),
          behavior: HitTestBehavior.opaque,
          onLongPress: () => _openDebugPage(context),
          child: SizedBox(
            height: AppSize.appBar,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Image.asset(
                'assets/brand/lockup_on_dark.png',
                width: AppSize.lockupWidth,
                height: AppSize.lockupHeight,
                semanticLabel: 'fiatsonus',
              ),
            ),
          ),
        ),
      ),
    ),
    body: SafeArea(
      top: false,
      child: CustomScrollView(
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, AppSpace.l, 0, AppSpace.m),
              child: Column(
                children: [
                  SoundscapeHero(settings: settings),
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.l),
                    // Around the wave itself, so its ticker mode decides.
                    child: LevelDemand(
                      handler: handler,
                      child: ValueListenableBuilder(
                        valueListenable: handler.phase,
                        builder: (_, phase, _) => SeedWave(
                          playing: phase == PlaybackPhase.playing,
                          level: handler.level,
                        ),
                      ),
                    ),
                  ),
                  const Spacer(),
                  PlayStopButton(handler: handler, round: true),
                  const SizedBox(height: AppSpace.m),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.l),
                    child: _StatusLine(handler: handler),
                  ),
                  const SizedBox(height: AppSpace.l),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.l),
                    child: _SheetPills(handler: handler, settings: settings),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// The pills that open the sleep-timer sheet, naming the choice, and the
/// adjust sheet.
final class _SheetPills extends StatelessWidget {
  const _SheetPills({required this.handler, required this.settings});

  final PlaybackHandler handler;
  final SettingsController settings;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: handler.sleepTimer,
    builder: (context, choice, _) => Wrap(
      alignment: WrapAlignment.center,
      spacing: AppSpace.sm,
      runSpacing: AppSpace.s,
      children: [
        Semantics(
          container: true,
          identifier: 'openTimer',
          child: OutlinedButton(
            key: const Key('openTimer'),
            onPressed: () =>
                showTimerSheet(context, handler: handler, settings: settings),
            child: Text(
              'Sleep timer · ${sleepTimerLabel(choice)}',
              semanticsLabel:
                  'Sleep timer, ${sleepTimerSemanticsLabel(choice)}',
            ),
          ),
        ),
        Semantics(
          container: true,
          identifier: 'openAdjust',
          child: OutlinedButton(
            key: const Key('openAdjust'),
            onPressed: () => showAdjustSheet(context, settings: settings),
            child: const Text('Adjust sound'),
          ),
        ),
      ],
    ),
  );
}

/// The playback state in words, the sleep timer's end when one is set, and
/// the last error when there is one.
final class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.handler});

  final PlaybackHandler handler;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      handler.phase,
      handler.lastError,
      handler.sleepTimer,
      handler.sleepTimerEnd,
    ]),
    builder: (context, _) {
      final theme = Theme.of(context);
      final phase = handler.phase.value;
      final error = handler.lastError.value;
      final end = handler.sleepTimerEnd.value;
      final endText = end != null
          ? 'Ends at ${formatClockTime(end, use24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context))}'
          : handler.sleepTimer.value != Duration.zero
          ? 'Starts with playback'
          : null;
      final secondary = theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpace.s,
            runSpacing: AppSpace.xs,
            children: [
              Text(
                _statusText(phase),
                key: const Key('status'),
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.onSurface,
                ),
              ),
              if (endText != null) ...[
                ExcludeSemantics(child: Text('·', style: secondary)),
                Text(endText, key: const Key('timerEnd'), style: secondary),
              ],
            ],
          ),
          if (error != null)
            Text(
              error,
              key: const Key('statusError'),
              textAlign: TextAlign.center,
              maxLines: AppSize.statusErrorLines,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
        ],
      );
    },
  );
}

String _statusText(PlaybackPhase phase) => switch (phase) {
  PlaybackPhase.idle => 'Ready',
  PlaybackPhase.playing => 'Playing',
  PlaybackPhase.interrupted => 'Paused by another app',
  PlaybackPhase.stopping => 'Fading out',
};
