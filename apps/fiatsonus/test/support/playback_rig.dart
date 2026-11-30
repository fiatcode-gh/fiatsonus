import 'package:audio_service/audio_service.dart';
import 'package:fiatsonus/src/engine/engine_protocol.dart';
import 'package:fiatsonus/src/playback/audio_focus.dart';
import 'package:fiatsonus/src/playback/playback_handler.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_audio_focus.dart';
import 'fake_clock.dart';
import 'fake_engine_client.dart';

/// A [PlaybackHandler] wired to fakes, with everything it does recorded.
final class PlaybackRig {
  PlaybackRig({
    bool echoState = false,
    bool asyncFocus = false,
    Future<void> Function()? permission,
    String soundscapeId = 'waterfall',
    Duration sleepTimer = Duration.zero,
  }) : engine = FakeEngineClient(echoState: echoState),
       focus = FakeAudioFocus(asyncRequest: asyncFocus) {
    handler = PlaybackHandler(
      engine: engine,
      focus: focus,
      requestNotificationPermission:
          permission ??
          () async {
            permissionRequests++;
          },
      clearPlaybackNotification: () async {
        notificationClears.add(handler.playbackState.value.processingState);
      },
      soundscapeId: soundscapeId,
      sleepTimer: sleepTimer,
      clock: clock,
      use24HourFormat: () => use24h,
      log: log.add,
    );
    handler.mediaItem.listen(mediaItems.add);
  }

  final FakeEngineClient engine;
  final FakeAudioFocus focus;
  final FakeClock clock = FakeClock();
  final List<String> log = [];
  int permissionRequests = 0;

  /// The handler's clock format, read at each publish.
  bool use24h = true;

  /// Every `mediaItem` event, the replayed constructor one included.
  final List<MediaItem?> mediaItems = [];

  /// The processing state at each `clearPlaybackNotification` call.
  final List<AudioProcessingState> notificationClears = [];
  late final PlaybackHandler handler;

  PlaybackPhase get phase => handler.phase.value;
  PlaybackState get state => handler.playbackState.value;

  Future<void> engineState(bool playing) async {
    engine.push(EngineStateChanged(playing: playing));
    await pumpEventQueue();
  }

  Future<void> focusChange(FocusChange change) async {
    focus.push(change);
    await pumpEventQueue();
  }

  /// Plays, then lets the engine report that it opened the sink.
  Future<void> playing() async {
    await handler.play();
    await engineState(true);
  }
}
