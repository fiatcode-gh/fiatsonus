import 'package:audio_service/audio_service.dart';
import 'package:fiatsonus/src/engine/engine_protocol.dart';
import 'package:fiatsonus/src/playback/audio_focus.dart';
import 'package:fiatsonus/src/playback/playback_handler.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_audio_focus.dart';
import 'fake_engine_client.dart';

/// A [PlaybackHandler] wired to fakes, with everything it does recorded.
final class PlaybackRig {
  PlaybackRig({
    bool echoState = false,
    bool asyncFocus = false,
    Future<void> Function()? permission,
    String soundscapeId = 'waterfall',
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
      log: log.add,
    );
  }

  final FakeEngineClient engine;
  final FakeAudioFocus focus;
  final List<String> log = [];
  int permissionRequests = 0;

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
