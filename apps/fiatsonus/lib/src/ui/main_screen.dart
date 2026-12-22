import 'package:material_ui/material_ui.dart';

import '../playback/playback_handler.dart';
import '../playback/sleep_timer.dart';
import '../settings/settings_controller.dart';
import 'about_page.dart';
import 'adjust_sheet.dart';
import 'app_theme.dart';
import 'debug_page.dart';
import 'level_demand.dart';
import 'play_stop_button.dart';
import 'seed_wave.dart';
import 'soundscape_hero.dart';
import 'timer_sheet.dart';

/// The app's screen: the selected soundscape as the hero, the seed wave,
/// the round Play/Stop, the status line and the controls that open the
/// timer and adjust sheets; it scrolls only when large text needs it.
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

  void _openAboutPage(BuildContext context) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const AboutPage()));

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
      // Puts the icon's edge on the page's margin.
      actionsPadding: const EdgeInsetsDirectional.only(end: AppSpace.sm),
      actions: [
        Semantics(
          container: true,
          identifier: 'openAbout',
          // The icon carries the spoken label, so the tooltip is only shown.
          child: Tooltip(
            message: 'About',
            excludeFromSemantics: true,
            child: IconButton(
              key: const Key('openAbout'),
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              icon: const Icon(Icons.info_outline, semanticLabel: 'About'),
              onPressed: () => _openAboutPage(context),
            ),
          ),
        ),
      ],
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
                    child: _SheetControls(handler: handler, settings: settings),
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

/// The controls that open the sleep-timer sheet, showing the choice, and
/// the adjust sheet, showing whether the sound is at its defaults.
final class _SheetControls extends StatelessWidget {
  const _SheetControls({required this.handler, required this.settings});

  final PlaybackHandler handler;
  final SettingsController settings;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    spacing: AppSpace.l,
    runSpacing: AppSpace.s,
    children: [
      ValueListenableBuilder(
        valueListenable: handler.sleepTimer,
        builder: (context, choice, _) => _QuietControl(
          id: 'openTimer',
          icon: Icons.timer_outlined,
          caption: 'Sleep timer',
          value: sleepTimerLabel(choice),
          spoken: 'Sleep timer, ${sleepTimerSemanticsLabel(choice)}',
          active: choice != Duration.zero,
          onPressed: () =>
              showTimerSheet(context, handler: handler, settings: settings),
        ),
      ),
      _AdjustControl(settings: settings),
    ],
  );
}

/// The Adjust sound control. It listens to [settings] but rebuilds only
/// when the selected soundscape's sound moves to or from its defaults, so
/// a slider drag does not rebuild it on every step.
final class _AdjustControl extends StatefulWidget {
  const _AdjustControl({required this.settings});

  final SettingsController settings;

  @override
  State<_AdjustControl> createState() => _AdjustControlState();
}

final class _AdjustControlState extends State<_AdjustControl> {
  late bool _atDefaults = _compute();

  // Exact equality: a reset writes each default itself, and a stored
  // default decodes to the same double.
  bool _compute() => widget.settings.params.every(
    (p) => widget.settings.value(p.id) == p.defaultValue,
  );

  void _onSettings() {
    final now = _compute();
    if (now != _atDefaults) setState(() => _atDefaults = now);
  }

  @override
  void initState() {
    super.initState();
    widget.settings.addListener(_onSettings);
  }

  @override
  void dispose() {
    widget.settings.removeListener(_onSettings);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final value = _atDefaults ? 'Default' : 'Custom';
    return _QuietControl(
      id: 'openAdjust',
      icon: Icons.tune,
      caption: 'Adjust sound',
      value: value,
      spoken: 'Adjust sound, $value',
      onPressed: () => showAdjustSheet(context, settings: widget.settings),
    );
  }
}

/// A borderless main-screen control: a small icon beside a caption and a
/// value. Amber marks [active] (a set timer).
final class _QuietControl extends StatelessWidget {
  const _QuietControl({
    required this.id,
    required this.icon,
    required this.caption,
    required this.value,
    required this.spoken,
    required this.onPressed,
    this.active = false,
  });

  /// The semantics identifier and the key.
  final String id;
  final IconData icon;
  final String caption;
  final String value;

  /// TalkBack's and uiautomator's label.
  final String spoken;
  final VoidCallback onPressed;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      container: true,
      identifier: id,
      child: TextButton(
        key: Key(id),
        style: TextButton.styleFrom(
          foregroundColor: scheme.onSurface,
          minimumSize: const Size(0, AppSize.controlHeight),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.sm,
            vertical: AppSpace.xs,
          ),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(
              Radius.circular(AppSize.controlRadius),
            ),
          ),
        ),
        onPressed: onPressed,
        child: Semantics(
          label: spoken,
          excludeSemantics: true,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: AppSize.controlIcon,
                color: active ? scheme.primary : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: AppSpace.s),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      caption,
                      style: theme.textTheme.labelMedium!.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      value,
                      style: theme.textTheme.labelLarge!.copyWith(
                        color: active ? scheme.primary : scheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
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
      handler.sleepTimerEnd,
    ]),
    builder: (context, _) {
      final theme = Theme.of(context);
      final word = _statusText(handler.phase.value);
      final error = handler.lastError.value;
      final end = handler.sleepTimerEnd.value;
      final endText = end != null
          ? 'Ends at ${formatClockTime(end, use24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context))}'
          : null;
      final wordStyle = theme.textTheme.labelLarge?.copyWith(
        color: theme.colorScheme.onSurface,
      );
      final secondary = theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (word == null)
            // Holds one status line's height while idle, so nothing moves
            // when playback starts.
            Visibility(
              visible: false,
              maintainSize: true,
              maintainAnimation: true,
              maintainState: true,
              child: Text('Playing', style: wordStyle),
            )
          else
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpace.s,
              runSpacing: AppSpace.xs,
              children: [
                Text(word, key: const Key('status'), style: wordStyle),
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

/// The playback state in words, or null while idle.
String? _statusText(PlaybackPhase phase) => switch (phase) {
  PlaybackPhase.idle => null,
  PlaybackPhase.playing => 'Playing',
  PlaybackPhase.interrupted => 'Paused by another app',
  PlaybackPhase.stopping => 'Fading out',
};
