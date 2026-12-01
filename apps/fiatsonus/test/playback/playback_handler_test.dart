import 'dart:async';
import 'dart:math';

import 'package:audio_service/audio_service.dart';
import 'package:fiatsonus/src/engine/device_sink.dart';
import 'package:fiatsonus/src/engine/engine_protocol.dart';
import 'package:fiatsonus/src/engine/engine_stats.dart';
import 'package:fiatsonus/src/playback/audio_focus.dart';
import 'package:fiatsonus/src/playback/playback_handler.dart';
import 'package:fiatsonus/src/playback/soundscape_names.dart';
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

  test('setParam forwards to the engine for the given soundscape', () {
    final rig = PlaybackRig();

    rig.handler.setParam('ocean', 'depth', 0.25);

    expect(rig.engine.params, [('ocean', 'depth', 0.25)]);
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
    const ocean = 'ocean';
    final oceanItem = (ocean, soundscapeName(ocean));

    List<(String?, String?)> titles(List<MediaItem?> items) => [
      for (final item in items) (item?.id, item?.title),
    ];

    test('while idle switches the id, logs and sends nothing', () async {
      final rig = PlaybackRig();
      final items = await _newMediaItems(rig);

      rig.handler.selectSoundscape(ocean);
      await pumpEventQueue();

      expect(rig.handler.soundscapeId.value, ocean);
      expect(rig.log, ['FSWITCH from=waterfall to=ocean phase=idle']);
      expect(rig.engine.calls, isEmpty);
      expect(items, isEmpty);
    });

    test('the selected id changes nothing', () async {
      final rig = PlaybackRig();
      await rig.playing();
      final items = await _newMediaItems(rig);

      rig.handler.selectSoundscape(_scape);
      await pumpEventQueue();

      expect(rig.log, isNot(contains(startsWith('FSWITCH'))));
      expect(rig.engine.ops, ['start']);
      expect(items, isEmpty);
    });

    test('the next play starts and names the selected soundscape', () async {
      final rig = PlaybackRig();
      rig.handler.selectSoundscape(ocean);

      await rig.handler.play();

      expect(rig.engine.calls, [
        (op: 'start', soundscapeId: ocean, fade: kPlayFade),
      ]);
      expect(rig.handler.mediaItem.value?.id, ocean);
      expect(rig.handler.mediaItem.value?.title, soundscapeName(ocean));
    });

    test('while playing crossfades and republishes the media item', () async {
      final rig = PlaybackRig();
      await rig.playing();
      final items = await _newMediaItems(rig);
      rig.log.clear();

      rig.handler.selectSoundscape(ocean);
      await pumpEventQueue();

      expect(rig.engine.calls, [
        (op: 'start', soundscapeId: _scape, fade: kPlayFade),
        (op: 'stop', soundscapeId: _scape, fade: kSwitchOutFade),
        (op: 'start', soundscapeId: ocean, fade: kSwitchInFade),
      ]);
      expect(kSwitchInFade, const Duration(milliseconds: 1000));
      expect(kSwitchOutFade, const Duration(milliseconds: 4000));
      expect(rig.log, ['FSWITCH from=waterfall to=ocean phase=playing']);
      expect(rig.phase, PlaybackPhase.playing);
      expect(rig.state.playing, isTrue);
      expect(rig.state.processingState, AudioProcessingState.ready);
      expect(titles(items), [oceanItem]);

      await rig.handler.stop();
      expect(rig.engine.calls.last, (
        op: 'stop',
        soundscapeId: ocean,
        fade: kStopFade,
      ));
      await rig.engineState(false);
      expect(rig.phase, PlaybackPhase.idle);
    });

    test('switching back during the fade crossfades again', () async {
      final rig = PlaybackRig();
      await rig.playing();
      rig.engine.calls.clear();

      rig.handler
        ..selectSoundscape(ocean)
        ..selectSoundscape(_scape);

      expect(rig.engine.calls, [
        (op: 'stop', soundscapeId: _scape, fade: kSwitchOutFade),
        (op: 'start', soundscapeId: ocean, fade: kSwitchInFade),
        (op: 'stop', soundscapeId: ocean, fade: kSwitchOutFade),
        (op: 'start', soundscapeId: _scape, fade: kSwitchInFade),
      ]);
      expect(rig.log.where((l) => l.startsWith('FSWITCH')), [
        'FSWITCH from=waterfall to=ocean phase=playing',
        'FSWITCH from=ocean to=waterfall phase=playing',
      ]);
    });

    test('while interrupted publishes and a gain starts the new one', () async {
      final rig = PlaybackRig();
      await rig.playing();
      await rig.focusChange(FocusChange.lossTransient);
      await rig.engineState(false);
      final items = await _newMediaItems(rig);
      rig.engine.calls.clear();

      rig.handler.selectSoundscape(ocean);
      await pumpEventQueue();

      expect(rig.engine.calls, isEmpty);
      expect(rig.log.last, 'FSWITCH from=waterfall to=ocean phase=interrupted');
      expect(titles(items), [oceanItem]);

      await rig.focusChange(FocusChange.gain);

      expect(rig.engine.calls, [
        (op: 'start', soundscapeId: ocean, fade: kPlayFade),
      ]);
      expect(rig.phase, PlaybackPhase.playing);
    });

    test('an interruption during a crossfade stops both quickly', () async {
      final rig = PlaybackRig();
      await rig.playing();
      rig.handler.selectSoundscape(ocean);
      rig.engine.calls.clear();

      await rig.focusChange(FocusChange.lossTransient);

      expect(rig.engine.calls, [
        (op: 'stop', soundscapeId: ocean, fade: kInterruptFade),
        (op: 'stop', soundscapeId: _scape, fade: kInterruptFade),
      ]);
      expect(rig.phase, PlaybackPhase.interrupted);
    });

    test('during the stop fade only stores the choice', () async {
      final rig = PlaybackRig();
      await rig.playing();
      await rig.handler.stop();
      final items = await _newMediaItems(rig);
      rig.engine.calls.clear();

      rig.handler.selectSoundscape(ocean);
      await pumpEventQueue();

      expect(rig.engine.calls, isEmpty);
      expect(items, isEmpty);
      expect(rig.log.last, 'FSWITCH from=waterfall to=ocean phase=stopping');

      await rig.engineState(false);
      expect(rig.phase, PlaybackPhase.idle);

      await rig.handler.play();
      expect(rig.engine.calls, [
        (op: 'start', soundscapeId: ocean, fade: kPlayFade),
      ]);
    });

    test('play during the stop fade after a switch fades the old one out '
        'and starts the new one', () async {
      final rig = PlaybackRig();
      await rig.playing();
      await rig.handler.stop();
      rig.handler.selectSoundscape(ocean);
      rig.engine.calls.clear();

      await rig.handler.play();

      expect(rig.engine.calls, [
        (op: 'stop', soundscapeId: _scape, fade: kStopFade),
        (op: 'start', soundscapeId: ocean, fade: kPlayFade),
      ]);
      expect(rig.phase, PlaybackPhase.playing);
      expect(rig.handler.mediaItem.value?.id, ocean);
    });

    test('a play waiting for focus starts the newly selected one', () async {
      final rig = PlaybackRig();
      rig.focus.gate = Completer<void>();
      final play = rig.handler.play();
      await pumpEventQueue();
      expect(rig.phase, PlaybackPhase.idle);

      rig.handler.selectSoundscape(ocean);
      expect(rig.handler.soundscapeId.value, ocean);
      expect(rig.log.last, 'FSWITCH from=waterfall to=ocean phase=idle');

      rig.focus.gate!.complete();
      await play;
      expect(rig.engine.calls, [
        (op: 'start', soundscapeId: ocean, fade: kPlayFade),
      ]);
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
