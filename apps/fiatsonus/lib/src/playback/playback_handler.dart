import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';

import '../engine/device_sink.dart';
import '../engine/engine_client.dart';
import '../engine/engine_log.dart';
import '../engine/engine_protocol.dart';
import '../engine/engine_stats.dart';
import 'audio_focus.dart';
import 'clock.dart';
import 'sleep_timer.dart';
import 'soundscape_names.dart';

/// Where playback is, as the media session sees it.
enum PlaybackPhase { idle, playing, interrupted, stopping }

bool _platformUses24HourFormat() =>
    PlatformDispatcher.instance.alwaysUse24HourFormat;

Duration _checkChoice(Duration choice) {
  if (!kSleepTimerChoices.contains(choice)) {
    throw ArgumentError.value(choice, 'choice', 'not a sleep-timer choice');
  }
  return choice;
}

/// The media session of the selected soundscape (PLAN 4.6, 4.7).
///
/// The user's intent is reconciled with the phase by one loop at a time;
/// engine and focus events move the phase in between. The handler only
/// talks to the engine through [EngineClient].
final class PlaybackHandler extends BaseAudioHandler {
  PlaybackHandler({
    required EngineClient engine,
    required AudioFocus focus,
    required this._requestNotificationPermission,
    required this._clearPlaybackNotification,
    required String soundscapeId,
    Duration sleepTimer = Duration.zero,
    this._clock = const SystemClock(),
    this._use24HourFormat = _platformUses24HourFormat,
    this._log = logLine,
  }) : _engine = engine,
       _focus = focus,
       _soundscapeId = ValueNotifier(soundscapeId),
       _sleepTimer = ValueNotifier(_checkChoice(sleepTimer)) {
    _publish();
    playbackState.add(
      PlaybackState(processingState: AudioProcessingState.idle),
    );
    engine.events.listen(_onEngineEvent);
    focus.changes.listen(_onFocusChange);
  }

  final EngineClient _engine;
  final AudioFocus _focus;
  final Future<void> Function() _requestNotificationPermission;
  final Future<void> Function() _clearPlaybackNotification;
  final ValueNotifier<String> _soundscapeId;
  final ValueNotifier<Duration> _sleepTimer;
  final ValueNotifier<DateTime?> _sleepTimerEnd = ValueNotifier(null);
  final Clock _clock;
  final bool Function() _use24HourFormat;
  final void Function(String line) _log;

  final ValueNotifier<PlaybackPhase> _phase = ValueNotifier(PlaybackPhase.idle);
  final ValueNotifier<EngineStats?> _stats = ValueNotifier(null);
  final ValueNotifier<String?> _lastError = ValueNotifier(null);
  final ValueNotifier<double?> _level = ValueNotifier(null);
  bool _levelDemand = false;
  bool _levelOn = false;

  /// The user's intent.
  bool _want = false;

  /// The engine's last reported state, or true once a start was sent.
  bool _engineRunning = false;
  bool _permissionAsked = false;
  bool _reconciling = false;

  /// A focus request is in flight; [_begin] owns its outcome.
  bool _focusPending = false;

  /// The running countdown; exists only while playing or interrupted.
  Timer? _countdown;

  /// The countdown ended from playing and the engine got [kTimerFade].
  bool _timerEnding = false;

  /// The id of the last `start` sent; null once idle.
  String? _engineId;

  /// Ids still fading out after a switch (while playing, or at a Play that
  /// follows a switch during a fade), in the order they were stopped.
  final Set<String> _leaving = {};

  ValueListenable<String> get soundscapeId => _soundscapeId;
  ValueListenable<PlaybackPhase> get phase => _phase;
  ValueListenable<EngineStats?> get stats => _stats;
  ValueListenable<String?> get lastError => _lastError;

  /// The output level of the latest window in dBFS while level reporting is
  /// on; null while it is off and before its first window.
  ValueListenable<double?> get level => _level;

  /// Whether the UI shows something that follows [level] (PLAN D12). Level
  /// reporting is on exactly while this is true and the phase is playing.
  void setLevelDemand(bool demand) {
    _levelDemand = demand;
    _syncLevel();
  }

  void _syncLevel() {
    final on = _levelDemand && _phase.value == PlaybackPhase.playing;
    if (on == _levelOn) return;
    _levelOn = on;
    if (!on) _level.value = null;
    _engine.setLevelReporting(on: on);
  }

  /// The sleep-timer choice; `Duration.zero` is Off.
  ValueListenable<Duration> get sleepTimer => _sleepTimer;

  /// When the running countdown ends, or null without one.
  ValueListenable<DateTime?> get sleepTimerEnd => _sleepTimerEnd;

  /// Flips the user's intent.
  void toggle() {
    _want = !_want;
    unawaited(_reconcile());
  }

  void setParam(String soundscapeId, String paramId, double value) =>
      _engine.setParam(soundscapeId, paramId, value);

  /// Selects soundscape [id]; the current id is a no-op. The id is not
  /// validated here. By phase:
  /// - playing: crossfades, the old one out over [kSwitchOutFade] and the
  ///   new one in over [kSwitchInFade], and republishes the media item;
  /// - interrupted: republishes; the next focus gain starts the new one;
  /// - stopping (a stop or timer fade): the fade continues; a Play during
  ///   it fades the old one out and starts the new one;
  /// - idle, a play waiting for focus included: the next start uses it.
  ///
  /// The sleep-timer countdown is never touched.
  void selectSoundscape(String id) {
    final old = _soundscapeId.value;
    if (id == old) return;
    final phase = _phase.value;
    _log('FSWITCH from=$old to=$id phase=${phase.name}');
    _soundscapeId.value = id;
    switch (phase) {
      case PlaybackPhase.playing:
        _engine.stop(_engineId!, fade: kSwitchOutFade);
        _leaving.add(_engineId!);
        _startEngine(fade: kSwitchInFade);
        _publish();
      case PlaybackPhase.interrupted:
        _publish();
      case PlaybackPhase.stopping || PlaybackPhase.idle:
        break;
    }
  }

  /// Stores the timer [choice]. While playing or interrupted it also
  /// re-arms the countdown from now (Off cancels it) and republishes the
  /// media item; otherwise the next play counts from its start.
  void setSleepTimer(Duration choice) {
    _sleepTimer.value = _checkChoice(choice);
    final phase = _phase.value;
    if (!_want ||
        (phase != PlaybackPhase.playing &&
            phase != PlaybackPhase.interrupted)) {
      return;
    }
    if (choice == Duration.zero) {
      _cancelCountdown();
    } else {
      _arm();
    }
    _publish();
  }

  @override
  Future<void> play() {
    _want = true;
    return _reconcile();
  }

  /// Treated as [stop]: a pause from the system controls ends playback.
  @override
  Future<void> pause() => stop();

  @override
  Future<void> stop() {
    _want = false;
    // A user stop must not wait out the timer's long fade.
    if (_timerEnding && _phase.value == PlaybackPhase.stopping) {
      _timerEnding = false;
      _engine.stop(_engineId!, fade: kStopFade);
    }
    return _reconcile();
  }

  Future<void> _reconcile() async {
    if (_reconciling) return;
    _reconciling = true;
    try {
      while (true) {
        final phase = _phase.value;
        if (_want &&
            (phase == PlaybackPhase.idle || phase == PlaybackPhase.stopping)) {
          await _begin();
        } else if (!_want &&
            (phase == PlaybackPhase.playing ||
                phase == PlaybackPhase.interrupted)) {
          _end(phase);
        } else {
          return;
        }
      }
    } finally {
      _reconciling = false;
    }
  }

  Future<void> _begin() async {
    if (!_permissionAsked) {
      _permissionAsked = true;
      try {
        await _requestNotificationPermission();
      } on Object {
        // Playback does not depend on the permission.
      }
    }
    final bool ok;
    _focusPending = true;
    try {
      ok = await _focus.request();
    } finally {
      _focusPending = false;
    }
    if (_want && !ok) {
      _want = false;
      _lastError.value = 'Audio focus denied';
    }
    if (!_want) {
      if (_phase.value == PlaybackPhase.idle) await _focus.abandon();
      return;
    }
    _setPhase(PlaybackPhase.playing);
    _timerEnding = false;
    _lastError.value = null;
    playbackState.add(
      playbackState.value.copyWith(
        processingState: AudioProcessingState.ready,
        playing: true,
        controls: [MediaControl.stop],
      ),
    );
    _arm();
    // Published only while the service is in the foreground: a metadata
    // change after it left re-posts a stale notification.
    _publish();
    // Play during a stop or timer fade after a switch: the fading one
    // goes on fading while the selected one starts.
    final engineId = _engineId;
    if (engineId != null && engineId != _soundscapeId.value) {
      _engine.stop(engineId, fade: kStopFade);
      _leaving.add(engineId);
    }
    _startEngine();
  }

  void _publish() {
    final id = _soundscapeId.value;
    final end = _sleepTimerEnd.value;
    mediaItem.add(
      MediaItem(
        id: id,
        title: soundscapeName(id),
        artist: end == null ? null : 'until ${_clockText(end)}',
      ),
    );
  }

  String _clockText(DateTime time) =>
      formatClockTime(time, use24HourFormat: _use24HourFormat());

  /// Starts a fresh countdown from now for the current choice.
  void _arm() {
    _countdown?.cancel();
    _countdown = null;
    final choice = _sleepTimer.value;
    if (choice == Duration.zero) {
      _sleepTimerEnd.value = null;
      return;
    }
    final end = _clock.now().add(choice);
    _sleepTimerEnd.value = end;
    _countdown = _clock.startTimer(choice, _onCountdownEnd);
    _log('FTIMER arm s=${choice.inSeconds} until=${_clockText(end)}');
  }

  void _cancelCountdown() {
    final countdown = _countdown;
    if (countdown != null) {
      countdown.cancel();
      _countdown = null;
      _log('FTIMER cancel');
    }
    _sleepTimerEnd.value = null;
  }

  void _onCountdownEnd() {
    _countdown = null;
    _log('FTIMER end');
    _sleepTimerEnd.value = null;
    if (!_want) return;
    _want = false;
    _timerEnding = _phase.value == PlaybackPhase.playing;
    unawaited(_reconcile());
  }

  void _end(PlaybackPhase from) {
    _cancelCountdown();
    _setPhase(PlaybackPhase.stopping);
    if (from == PlaybackPhase.interrupted && !_engineRunning) {
      _finish();
    } else {
      _engine.stop(_engineId!, fade: _timerEnding ? kTimerFade : kStopFade);
    }
  }

  /// Idle with `playing: false` makes audio_service leave the foreground and
  /// cancel its notification. Android strips the notification's
  /// foreground-service flag asynchronously and ignores an app's cancel
  /// while the flag is set, so audio_service's cancel can be lost;
  /// [_clearPlaybackNotification] cancels it again once the flag is gone.
  void _finish() {
    _timerEnding = false;
    _engineId = null;
    _leaving.clear();
    _cancelCountdown();
    _setPhase(PlaybackPhase.idle);
    playbackState.add(
      playbackState.value.copyWith(
        processingState: AudioProcessingState.idle,
        playing: false,
      ),
    );
    if (!_focusPending) unawaited(_focus.abandon());
    unawaited(_clearPlaybackNotification());
  }

  void _startEngine({Duration fade = kPlayFade}) {
    final id = _soundscapeId.value;
    _engineRunning = true;
    _engineId = id;
    _leaving.remove(id);
    _engine.start(id, fade: fade);
  }

  /// Stops the sounding id and every one still fading out of a switch
  /// with [kInterruptFade].
  void _quickStop() {
    _engine.stop(_engineId!, fade: kInterruptFade);
    for (final id in _leaving) {
      _engine.stop(id, fade: kInterruptFade);
    }
    _leaving.clear();
  }

  void _setPhase(PlaybackPhase phase) {
    if (_phase.value == phase) return;
    _phase.value = phase;
    _log('FSTATE phase=${phase.name}');
    _syncLevel();
  }

  void _onEngineEvent(EngineEvent event) {
    switch (event) {
      case EngineStateChanged(:final playing):
        _engineRunning = playing;
        if (!playing && _phase.value == PlaybackPhase.stopping) _finish();
      case EngineStatsEvent(:final stats):
        _stats.value = stats;
      case EngineError(:final message):
        _want = false;
        _lastError.value = message;
        _finish();
      case EngineReady():
        break;
      case EngineLevel(:final dbfs):
        if (_levelOn) _level.value = dbfs;
    }
  }

  /// A transient loss keeps `playing` true: audio_service leaves the
  /// foreground whenever `playing` turns false, and the service must not be
  /// started again from the background. `playing` turns false only with
  /// `idle`, in [_finish].
  void _onFocusChange(FocusChange change) {
    final phase = _phase.value;
    switch (change) {
      case FocusChange.lossTransient when phase == PlaybackPhase.playing:
        _setPhase(PlaybackPhase.interrupted);
        _quickStop();
        playbackState.add(
          playbackState.value.copyWith(
            processingState: AudioProcessingState.buffering,
            controls: [MediaControl.stop],
          ),
        );
      case FocusChange.gain when phase == PlaybackPhase.interrupted && _want:
        _setPhase(PlaybackPhase.playing);
        playbackState.add(
          playbackState.value.copyWith(
            processingState: AudioProcessingState.ready,
          ),
        );
        _startEngine();
      case FocusChange.lossPermanent
          when phase == PlaybackPhase.playing ||
              phase == PlaybackPhase.interrupted:
        _want = false;
        unawaited(_reconcile());
      // A call or alarm must not play over the timer's long fade; the
      // user's intent is already off, so a later gain does not resume.
      case FocusChange.lossTransient || FocusChange.lossPermanent
          when phase == PlaybackPhase.stopping && _timerEnding:
        _timerEnding = false;
        _quickStop();
      case _:
        break;
    }
  }
}
