import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../playback/playback_handler.dart';
import '../playback/sleep_timer.dart';
import '../playback/soundscape_names.dart';
import '../settings/settings_controller.dart';
import 'adjust_sheet.dart';
import 'app_theme.dart';
import 'choice_grid.dart';
import 'debug_page.dart';
import 'play_stop_button.dart';
import 'timer_sheet.dart';

/// The app's screen: the soundscape picker in a scroll body, with the status
/// line, Play/Stop and the pills that open the timer and adjust sheets
/// pinned at the bottom.
final class MainScreen extends StatefulWidget {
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

  @override
  State<MainScreen> createState() => _MainScreenState();
}

final class _MainScreenState extends State<MainScreen> {
  PlaybackHandler get _handler => widget.handler;
  SettingsController get _settings => widget.settings;

  /// One key per soundscape, so the selected tile can be scrolled to.
  late final Map<String, GlobalKey> _tileKeys = {
    for (final id in widget.settings.catalog.keys)
      id: GlobalKey(debugLabel: 'tile-$id'),
  };

  /// The soundscape whose tile was last scheduled to be brought into view.
  String? _revealedId;

  @override
  void initState() {
    super.initState();
    _settings.addListener(_onSettings);
    _scheduleReveal();
  }

  @override
  void dispose() {
    _settings.removeListener(_onSettings);
    super.dispose();
  }

  void _onSettings() {
    if (_settings.soundscapeId != _revealedId) _scheduleReveal();
  }

  void _scheduleReveal() {
    _revealedId = _settings.soundscapeId;
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  /// Scrolls the body so the selected tile is wholly in view, its top edge
  /// winning when the tile is taller than the view.
  void _reveal() {
    if (!mounted) return;
    final tile = _tileKeys[_revealedId]?.currentContext;
    if (tile == null) return;
    unawaited(
      Scrollable.ensureVisible(
        tile,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ),
    );
    unawaited(
      Scrollable.ensureVisible(
        tile,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ),
    );
  }

  void _openDebugPage() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => DebugPage(
        handler: _handler,
        sampleRate: widget.sampleRate,
        sinkId: widget.sinkId,
      ),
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
          onLongPress: _openDebugPage,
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
    body: ListenableBuilder(
      listenable: _settings,
      builder: (context, _) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.m,
          AppSpace.s,
          AppSpace.m,
          0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _SectionLabel('Soundscape'),
            const SizedBox(height: AppSpace.s),
            _soundscapeTiles(),
          ],
        ),
      ),
    ),
    bottomNavigationBar: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.m,
          AppSpace.s,
          AppSpace.m,
          AppSpace.m,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _StatusLine(handler: _handler),
            const SizedBox(height: AppSpace.s),
            PlayStopButton(handler: _handler),
            const SizedBox(height: AppSpace.m),
            _SheetPills(handler: _handler, settings: _settings),
          ],
        ),
      ),
    ),
  );

  Widget _soundscapeTiles() => ChoiceGrid(
    minCellWidth: AppSize.tileMinWidth,
    fontSize: Theme.of(context).textTheme.titleSmall!.fontSize!,
    children: [
      for (final id in _settings.catalog.keys)
        KeyedSubtree(
          key: _tileKeys[id],
          child: ChoiceTile(
            key: Key('soundscape-$id'),
            identifier: 'soundscape-$id',
            label: soundscapeName(id),
            selected: id == _settings.soundscapeId,
            onTap: () => _settings.selectSoundscape(id),
            prominent: true,
          ),
        ),
    ],
  );
}

/// A section heading on the main screen.
final class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      child: Text(
        text,
        style: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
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

/// The playback state in words, a dot while playing, the sleep timer's end
/// when one is set, and the last error when there is one.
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
              if (phase == PlaybackPhase.playing)
                ExcludeSemantics(
                  child: SizedBox.square(
                    key: const Key('playingIndicator'),
                    dimension: AppSize.playingDot,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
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
