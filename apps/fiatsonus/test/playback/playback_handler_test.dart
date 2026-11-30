import 'dart:async';
import 'dart:math';

import 'package:audio_service/audio_service.dart';
import 'package:fiatsonus/src/engine/device_sink.dart';
import 'package:fiatsonus/src/engine/engine_protocol.dart';
import 'package:fiatsonus/src/engine/engine_stats.dart';
import 'package:fiatsonus/src/playback/audio_focus.dart';
import 'package:fiatsonus/src/playback/playback_handler.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/playback_rig.dart';

const _scape = 'waterfall';

/// Every `mediaItem` event after subscribing, the replayed current one
/// excluded.
Future<List<MediaItem?>> _newMediaItems(PlaybackRig rig) async {
  final items = <MediaItem?>[];
  rig.handler.mediaItem.listen(items.add);
  await pumpEventQueue();
  items.clear();
  return items;
}

void main() {
  test('construction publishes the media item and an idle state', () {
    final rig = PlaybackRig();

    expect(rig.handler.mediaItem.value?.id, _scape);
    expect(rig.handler.mediaItem.value?.title, 'Waterfall');
    expect(rig.state.processingState, AudioProcessingState.idle);
    expect(rig.state.playing, isFalse);
    expect(rig.phase, PlaybackPhase.idle);
    expect(rig.handler.soundscapeId.value, _scape);
  });

  test('play asks permission, takes focus and starts the engine', () async {
    final rig = PlaybackRig();

    await rig.handler.play();

    expect(rig.permissionRequests, 1);
    expect(rig.focus.requests, 1);
    expect(rig.engine.calls, [
      (op: 'start', soundscapeId: _scape, fade: kPlayFade),
    ]);
    expect(kPlayFade, const Duration(seconds: 2));
    expect(rig.phase, PlaybackPhase.playing);
    expect(rig.state.playing, isTrue);
    expect(rig.state.processingState, AudioProcessingState.ready);
    expect(rig.state.controls, [MediaControl.stop]);
  });

  for (final (name, end) in [
    ('stop', (PlaybackHandler h) => h.stop()),
    ('pause', (PlaybackHandler h) => h.pause()),
  ]) {
    test('$name fades out, then goes idle once the engine stops', () async {
      final rig = PlaybackRig();
      await rig.playing();

      await end(rig.handler);

      expect(rig.engine.calls.last, (
        op: 'stop',
        soundscapeId: _scape,
        fade: const Duration(seconds: 3),
      ));
      expect(rig.phase, PlaybackPhase.stopping);
      expect(rig.state.playing, isTrue);
      expect(rig.focus.abandons, 0);
      expect(rig.notificationClears, isEmpty);

      await rig.engineState(false);

      expect(rig.phase, PlaybackPhase.idle);
      expect(rig.state.processingState, AudioProcessingState.idle);
      expect(rig.state.playing, isFalse);
      expect(rig.focus.abandons, 1);
      expect(rig.notificationClears, [AudioProcessingState.idle]);
    });
  }

  // audio_service leaves the foreground whenever `playing` turns false
  // (androidStopForegroundOnPause), and Android forbids starting it again
  // from the background. So an interruption keeps `playing` true, as
  // audio_service documents for "will play as soon as it is ready".
  test(
    'a transient loss interrupts with the intent kept and a gain resumes',
    () async {
      final rig = PlaybackRig();
      await rig.playing();
      final states = <PlaybackState>[];
      rig.handler.playbackState.listen(states.add);

      await rig.focusChange(FocusChange.lossTransient);

      expect(rig.engine.calls.last, (
        op: 'stop',
        soundscapeId: _scape,
        fade: const Duration(milliseconds: 200),
      ));
      expect(rig.phase, PlaybackPhase.interrupted);
      expect(rig.state.playing, isTrue);
      expect(rig.state.processingState, AudioProcessingState.buffering);
      expect(rig.state.controls, [MediaControl.stop]);

      await rig.engineState(false);
      expect(rig.phase, PlaybackPhase.interrupted);
      expect(rig.focus.abandons, 0);

      await rig.focusChange(FocusChange.gain);

      expect(rig.engine.calls.last, (
        op: 'start',
        soundscapeId: _scape,
        fade: kPlayFade,
      ));
      expect(rig.phase, PlaybackPhase.playing);
      expect(rig.state.playing, isTrue);
      expect(rig.state.processingState, AudioProcessingState.ready);
      expect(states.map((s) => s.playing), everyElement(isTrue));
      expect(rig.notificationClears, isEmpty);
    },
  );

  test('playing turns false only together with idle', () async {
    final rig = PlaybackRig();
    final states = <PlaybackState>[];
    rig.handler.playbackState.listen(states.add);

    await rig.playing();
    await rig.focusChange(FocusChange.lossTransient);
    await rig.engineState(false);
    await rig.focusChange(FocusChange.gain);
    await rig.engineState(true);
    await rig.focusChange(FocusChange.lossTransient);
    await rig.handler.stop();
    await rig.engineState(false);

    for (final state in states.where((s) => !s.playing)) {
      expect(state.processingState, AudioProcessingState.idle);
    }
    expect(states.last.playing, isFalse);
  });

  test('a gain without an interruption does nothing', () async {
    final rig = PlaybackRig();
    await rig.playing();

    await rig.focusChange(FocusChange.gain);

    expect(rig.engine.ops, ['start']);
    expect(rig.phase, PlaybackPhase.playing);
  });

  test('a transient loss while idle does nothing', () async {
    final rig = PlaybackRig();

    await rig.focusChange(FocusChange.lossTransient);
    await rig.focusChange(FocusChange.gain);

    expect(rig.engine.calls, isEmpty);
    expect(rig.phase, PlaybackPhase.idle);
    expect(rig.state.processingState, AudioProcessingState.idle);
  });

  test('a permanent loss while playing ends playback', () async {
    final rig = PlaybackRig();
    await rig.playing();

    await rig.focusChange(FocusChange.lossPermanent);

    expect(rig.engine.calls.last.op, 'stop');
    expect(rig.engine.calls.last.fade, kStopFade);
    expect(rig.phase, PlaybackPhase.stopping);

    await rig.engineState(false);

    expect(rig.phase, PlaybackPhase.idle);
    expect(rig.state.processingState, AudioProcessingState.idle);
    expect(rig.focus.abandons, 1);
  });

  test('a permanent loss while interrupted and stopped ends at once', () async {
    final rig = PlaybackRig();
    await rig.playing();
    await rig.focusChange(FocusChange.lossTransient);
    await rig.engineState(false);

    await rig.focusChange(FocusChange.lossPermanent);

    expect(rig.engine.ops, ['start', 'stop']);
    expect(rig.phase, PlaybackPhase.idle);
    expect(rig.state.processingState, AudioProcessingState.idle);
    expect(rig.focus.abandons, 1);
  });

  test('a permanent loss while interrupted and still fading waits for the '
      'engine', () async {
    final rig = PlaybackRig();
    await rig.playing();
    await rig.focusChange(FocusChange.lossTransient);

    await rig.focusChange(FocusChange.lossPermanent);

    expect(rig.engine.ops, ['start', 'stop', 'stop']);
    expect(rig.phase, PlaybackPhase.stopping);

    await rig.engineState(false);
    expect(rig.phase, PlaybackPhase.idle);
  });

  test('denied focus stays idle and reports the error', () async {
    final rig = PlaybackRig();
    rig.focus.grant = false;

    await rig.handler.play();

    expect(rig.phase, PlaybackPhase.idle);
    expect(rig.handler.lastError.value, 'Audio focus denied');
    expect(rig.engine.calls, isEmpty);
    expect(rig.state.playing, isFalse);
    expect(rig.focus.ops, ['request', 'abandon']);
  });

  test('play while stopping resumes and ignores the late stop', () async {
    final rig = PlaybackRig();
    await rig.playing();
    await rig.handler.stop();

    await rig.handler.play();

    expect(rig.engine.ops, ['start', 'stop', 'start']);
    expect(rig.phase, PlaybackPhase.playing);

    await rig.engineState(false);

    expect(rig.phase, PlaybackPhase.playing);
    expect(rig.state.playing, isTrue);
    expect(rig.focus.abandons, 0);
  });

  group('a replay whose focus request is pending when the stop completes', () {
    Future<PlaybackRig> stopping() async {
      final rig = PlaybackRig();
      await rig.playing();
      await rig.handler.stop();
      rig.focus.gate = Completer<void>();
      return rig;
    }

    test('keeps the focus it asked for', () async {
      final rig = await stopping();

      final replay = rig.handler.play();
      await rig.engineState(false);
      rig.focus.gate!.complete();
      await replay;
      await pumpEventQueue();

      expect(rig.focus.ops, ['request', 'request']);
      expect(rig.phase, PlaybackPhase.playing);
      expect(rig.state.playing, isTrue);
      expect(rig.engine.ops, ['start', 'stop', 'start']);
    });

    test(
      'keeps it when a stop and a third tap fall in the same wait',
      () async {
        final rig = await stopping();

        final replay = rig.handler.play();
        rig.handler.toggle();
        await rig.engineState(false);
        rig.handler.toggle();
        rig.focus.gate!.complete();
        await replay;
        await pumpEventQueue();

        expect(rig.focus.ops.last, 'request');
        expect(rig.phase, PlaybackPhase.playing);
        expect(rig.state.playing, isTrue);
        expect(rig.engine.ops, ['start', 'stop', 'start']);
      },
    );

    test('gives focus up once when the user stopped meanwhile', () async {
      final rig = await stopping();

      final replay = rig.handler.play();
      rig.handler.toggle();
      await rig.engineState(false);
      rig.focus.gate!.complete();
      await replay;
      await pumpEventQueue();

      expect(rig.focus.ops, ['request', 'request', 'abandon']);
      expect(rig.phase, PlaybackPhase.idle);
      expect(rig.state.playing, isFalse);
      expect(rig.engine.ops, ['start', 'stop']);
    });

    test('gives focus up when the request is denied', () async {
      final rig = await stopping();
      rig.focus.grant = false;

      final replay = rig.handler.play();
      await rig.engineState(false);
      rig.focus.gate!.complete();
      await replay;
      await pumpEventQueue();

      expect(rig.focus.ops, ['request', 'request', 'abandon']);
      expect(rig.phase, PlaybackPhase.idle);
      expect(rig.handler.lastError.value, 'Audio focus denied');
      expect(rig.engine.ops, ['start', 'stop']);
    });

    test('gives focus up once when the engine fails meanwhile', () async {
      final rig = await stopping();

      final replay = rig.handler.play();
      rig.engine.push(const EngineError('sink failed'));
      await pumpEventQueue();
      rig.focus.gate!.complete();
      await replay;
      await pumpEventQueue();

      expect(rig.focus.ops, ['request', 'request', 'abandon']);
      expect(rig.phase, PlaybackPhase.idle);
      expect(rig.engine.ops, ['start', 'stop']);
    });
  });

  test('an engine error while playing goes idle', () async {
    final rig = PlaybackRig();
    await rig.playing();

    rig.engine.push(const EngineError('sink failed'));
    await pumpEventQueue();

    expect(rig.phase, PlaybackPhase.idle);
    expect(rig.state.processingState, AudioProcessingState.idle);
    expect(rig.handler.lastError.value, 'sink failed');
    expect(rig.focus.abandons, 1);
    expect(rig.notificationClears, [AudioProcessingState.idle]);
  });

  test('stats events reach the stats listenable', () async {
    final rig = PlaybackRig();
    const stats = EngineStats(
      playMicros: 1,
      renderMicros: 2,
      maxRenderMicros: 3,
      frames: 4,
      underruns: 5,
      starvedMicros: 6,
      overlaps: 7,
      faults: 8,
      sessions: 9,
    );

    rig.engine.push(const EngineStatsEvent(stats));
    await pumpEventQueue();

    expect(rig.handler.stats.value, stats);
  });

  test('setParam forwards to the engine for the soundscape', () {
    final rig = PlaybackRig();

    rig.handler.setParam('flow', 0.25);

    expect(rig.engine.params, [(_scape, 'flow', 0.25)]);
  });

  for (final count in [100, 101]) {
    test('$count fast toggles settle on the final intent', () async {
      final rig = PlaybackRig(echoState: true, asyncFocus: true);
      final random = Random(count);

      for (var i = 0; i < count; i++) {
        rig.handler.toggle();
        await pumpEventQueue(times: random.nextInt(4));
      }
      await pumpEventQueue();

      final want = count.isOdd;
      expect(rig.phase, want ? PlaybackPhase.playing : PlaybackPhase.idle);
      expect(rig.state.playing, want);
      final ops = rig.engine.ops;
      expect(ops.length, greaterThan(10), reason: 'toggles must interleave');
      expect(ops.first, 'start');
      for (var i = 1; i < ops.length; i++) {
        expect(ops[i], isNot(ops[i - 1]), reason: 'engine call $i');
      }
      expect(ops.last, want ? 'start' : 'stop');
      expect(rig.focus.ops.last, want ? 'request' : 'abandon');
    });
  }

  test('permission is asked once across three plays', () async {
    final rig = PlaybackRig();

    for (var i = 0; i < 3; i++) {
      await rig.playing();
      await rig.handler.stop();
      await rig.engineState(false);
    }

    expect(rig.permissionRequests, 1);
    expect(rig.engine.ops, ['start', 'stop', 'start', 'stop', 'start', 'stop']);
  });

  test('a failing permission request does not block playback', () async {
    final rig = PlaybackRig(
      permission: () async => throw StateError('no channel'),
    );

    await rig.handler.play();

    expect(rig.phase, PlaybackPhase.playing);
    expect(rig.engine.ops, ['start']);
  });

  test('each phase change logs one FSTATE line', () async {
    final rig = PlaybackRig();

    await rig.playing();
    await rig.focusChange(FocusChange.lossTransient);
    await rig.focusChange(FocusChange.gain);
    await rig.handler.stop();
    await rig.engineState(false);

    expect(rig.log, [
      'FSTATE phase=playing',
      'FSTATE phase=interrupted',
      'FSTATE phase=playing',
      'FSTATE phase=stopping',
      'FSTATE phase=idle',
    ]);
  });

  group('selectSoundscape', () {
    test('while idle switches the id without a media item event', () async {
      final rig = PlaybackRig();
      final items = await _newMediaItems(rig);

      expect(rig.handler.selectSoundscape('ocean'), isTrue);
      await pumpEventQueue();

      expect(rig.handler.soundscapeId.value, 'ocean');
      expect(items, isEmpty);
    });

    test('the next play starts and names the selected soundscape', () async {
      final rig = PlaybackRig();
      rig.handler.selectSoundscape('ocean');

      await rig.handler.play();

      expect(rig.engine.calls, [
        (op: 'start', soundscapeId: 'ocean', fade: kPlayFade),
      ]);
      expect(rig.handler.mediaItem.value?.id, 'ocean');
      expect(rig.handler.mediaItem.value?.title, 'ocean');
    });

    test('setParam goes to the selected soundscape', () {
      final rig = PlaybackRig();
      rig.handler.selectSoundscape('ocean');

      rig.handler.setParam('flow', 0.25);

      expect(rig.engine.params, [('ocean', 'flow', 0.25)]);
    });

    for (final (name, reach) in <(String, Future<void> Function(PlaybackRig))>[
      ('playing', (rig) => rig.playing()),
      (
        'interrupted',
        (rig) async {
          await rig.playing();
          await rig.focusChange(FocusChange.lossTransient);
        },
      ),
      (
        'stopping',
        (rig) async {
          await rig.playing();
          await rig.handler.stop();
        },
      ),
    ]) {
      test('is refused while $name', () async {
        final rig = PlaybackRig();
        await reach(rig);
        expect(rig.phase.name, name);

        expect(rig.handler.selectSoundscape('ocean'), isFalse);
        expect(rig.handler.soundscapeId.value, _scape);
      });
    }

    test('is refused while a play waits for focus', () async {
      final rig = PlaybackRig();
      rig.focus.gate = Completer<void>();
      final play = rig.handler.play();
      await pumpEventQueue();
      expect(rig.phase, PlaybackPhase.idle);

      expect(rig.handler.selectSoundscape('ocean'), isFalse);
      expect(rig.handler.soundscapeId.value, _scape);

      rig.focus.gate!.complete();
      await play;
      expect(rig.engine.calls.single.soundscapeId, _scape);
    });
  });

  test('every play publishes the media item again', () async {
    final rig = PlaybackRig();
    final items = await _newMediaItems(rig);

    for (var i = 0; i < 2; i++) {
      await rig.playing();
      await rig.handler.stop();
      await rig.engineState(false);
    }

    expect(
      [for (final item in items) (item?.id, item?.title)],
      [(_scape, 'Waterfall'), (_scape, 'Waterfall')],
    );
  });

  test('a granted play clears the last error', () async {
    final rig = PlaybackRig();
    rig.focus.grant = false;
    await rig.handler.play();
    expect(rig.handler.lastError.value, 'Audio focus denied');

    rig.focus.grant = true;
    await rig.handler.play();

    expect(rig.handler.lastError.value, isNull);
  });
}
