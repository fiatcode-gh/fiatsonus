import 'package:material_ui/material_ui.dart';

import '../playback/playback_handler.dart';
import '../playback/sleep_timer.dart';
import '../playback/soundscape_names.dart';
import '../settings/settings_controller.dart';
import 'app_theme.dart';
import 'debug_page.dart';
import 'play_stop_button.dart';

/// The app's screen: soundscape picker, sleep timer, sliders and reset in
/// one list, with the status line and Play/Stop pinned at the bottom.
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
      title: GestureDetector(
        key: const Key('appTitle'),
        behavior: HitTestBehavior.opaque,
        onLongPress: () => _openDebugPage(context),
        child: const SizedBox(
          height: kToolbarHeight,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text('fiatsonus'),
          ),
        ),
      ),
    ),
    body: ListenableBuilder(
      listenable: Listenable.merge([
        settings,
        handler.phase,
        handler.sleepTimer,
        handler.sleepTimerEnd,
      ]),
      builder: (context, _) => ListView(
        padding: const EdgeInsets.all(AppSpace.m),
        children: [
          ..._soundscapeSection(context),
          const SizedBox(height: AppSpace.m),
          ..._timerSection(context),
          const SizedBox(height: AppSpace.m),
          for (final spec in settings.params)
            _ParamSlider(
              id: spec.id,
              label: spec.label,
              value: settings.value(spec.id),
              settings: settings,
            ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Semantics(
              container: true,
              identifier: 'resetParams',
              child: TextButton(
                key: const Key('resetParams'),
                onPressed: settings.resetParams,
                child: const Text('Reset to defaults'),
              ),
            ),
          ),
        ],
      ),
    ),
    bottomNavigationBar: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.m),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _StatusLine(handler: handler),
            const SizedBox(height: AppSpace.s),
            PlayStopButton(handler: handler),
          ],
        ),
      ),
    ),
  );

  List<Widget> _soundscapeSection(BuildContext context) {
    final idle = handler.phase.value == PlaybackPhase.idle;
    return [
      const _SectionLabel('Soundscape'),
      Wrap(
        spacing: AppSpace.s,
        children: [
          for (final id in settings.catalog.keys)
            Semantics(
              container: true,
              identifier: 'soundscape-$id',
              child: ChoiceChip(
                key: Key('soundscape-$id'),
                showCheckmark: false,
                label: Text(soundscapeName(id)),
                selected: id == settings.soundscapeId,
                onSelected: idle ? (_) => settings.selectSoundscape(id) : null,
              ),
            ),
        ],
      ),
      if (!idle)
        _Note(
          'Stop playback to change the soundscape',
          style: Theme.of(context).textTheme.bodySmall,
        ),
    ];
  }

  List<Widget> _timerSection(BuildContext context) {
    final choice = handler.sleepTimer.value;
    final end = handler.sleepTimerEnd.value;
    final endText = end != null
        ? 'Ends at ${formatClockTime(end, use24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context))}'
        : choice != Duration.zero
        ? 'Starts with playback'
        : null;
    return [
      const _SectionLabel('Sleep timer'),
      Wrap(
        spacing: AppSpace.s,
        children: [
          for (final c in kSleepTimerChoices)
            Semantics(
              container: true,
              identifier: 'timer-${c.inMinutes}',
              child: ChoiceChip(
                key: Key('timer-${c.inMinutes}'),
                showCheckmark: false,
                label: Text(
                  sleepTimerLabel(c),
                  semanticsLabel: sleepTimerSemanticsLabel(c),
                ),
                selected: c == choice,
                onSelected: (_) => settings.setSleepTimer(c),
              ),
            ),
        ],
      ),
      if (endText != null)
        _Note(
          endText,
          textKey: const Key('timerEnd'),
          style: Theme.of(context).textTheme.bodyMedium,
        ),
    ];
  }
}

/// A section heading in the list.
final class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.xs),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

/// A secondary line under a group of chips; [textKey] goes on its `Text`.
final class _Note extends StatelessWidget {
  const _Note(this.text, {this.textKey, required this.style});

  final String text;
  final Key? textKey;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpace.xs),
    child: Text(
      text,
      key: textKey,
      style: style?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}

/// One param: its visible label beside a slider that plays live and is
/// written when the change ends.
final class _ParamSlider extends StatelessWidget {
  const _ParamSlider({
    required this.id,
    required this.label,
    required this.value,
    required this.settings,
  });

  final String id;
  final String label;
  final double value;
  final SettingsController settings;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      SizedBox(
        width: AppSize.paramLabel,
        child: ExcludeSemantics(child: Text(label)),
      ),
      Expanded(
        child: Semantics(
          container: true,
          identifier: 'param-$id',
          child: Slider(
            key: Key('param-$id'),
            value: value,
            label: label,
            semanticFormatterCallback: (v) => '${(v * 100).round()} %',
            onChanged: (v) => settings.setParam(id, v),
            onChangeEnd: (_) => settings.commitParams(),
          ),
        ),
      ),
    ],
  );
}

/// The playback state in words, and the last error when there is one.
final class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.handler});

  final PlaybackHandler handler;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ValueListenableBuilder(
          valueListenable: handler.phase,
          builder: (context, phase, _) => Text(
            _statusText(phase),
            key: const Key('status'),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge,
          ),
        ),
        ValueListenableBuilder(
          valueListenable: handler.lastError,
          builder: (context, error, _) => error == null
              ? const SizedBox.shrink()
              : Text(
                  error,
                  key: const Key('statusError'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
        ),
      ],
    );
  }
}

String _statusText(PlaybackPhase phase) => switch (phase) {
  PlaybackPhase.idle => 'Ready',
  PlaybackPhase.playing => 'Playing',
  PlaybackPhase.interrupted => 'Paused by another app',
  PlaybackPhase.stopping => 'Fading out',
};
