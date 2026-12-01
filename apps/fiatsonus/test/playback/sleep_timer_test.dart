import 'package:audio_service/audio_service.dart';
import 'package:fiatsonus/src/engine/device_sink.dart';
import 'package:fiatsonus/src/engine/engine_protocol.dart';
import 'package:fiatsonus/src/playback/audio_focus.dart';
import 'package:fiatsonus/src/playback/playback_handler.dart';
import 'package:fiatsonus/src/playback/sleep_timer.dart';
import 'package:fiatsonus/src/playback/soundscape_names.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_audio_focus.dart';
import '../support/fake_engine_client.dart';
import '../support/playback_rig.dart';

const _scape = 'waterfall';
const _min30 = Duration(minutes: 30);
const _start = '2026-11-30 23:00';

DateTime _at(int hour, int minute, [int second = 0]) =>
    DateTime(2026, 11, 30, hour, minute, second);

Future<void> _advance(PlaybackRig rig, Duration by) async {
  rig.clock.advance(by);
  await pumpEventQueue();
}

/// A rig whose constructor media item has been delivered and cleared.
Future<PlaybackRig> _rig({Duration sleepTimer = Duration.zero}) async {
  final rig = PlaybackRig(sleepTimer: sleepTimer);
  await pumpEventQueue();
  rig.mediaItems.clear();
  return rig;
}

void main() {
  group('labels', () {
    test('sleepTimerLabel names every choice in order', () {
      expect(kSleepTimerChoices.map(sleepTimerLabel), [
        'Off',
        '15 min',
        '30 min',
        '45 min',
        '60 min',
        '90 min',
        '2 h',
        '3 h',
      ]);
    });

    test('sleepTimerSemanticsLabel spells out every choice', () {
      expect(kSleepTimerChoices.map(sleepTimerSemanticsLabel), [
        'Off',
        '15 minutes',
        '30 minutes',
        '45 minutes',
        '60 minutes',
        '90 minutes',
        '2 hours',
        '3 hours',
      ]);
    });
  });

  group('formatClockTime', () {
    for (final (time, h24, h12) in [
      (_at(0, 5), '00:05', '12:05 AM'),
      (_at(7, 5), '07:05', '7:05 AM'),
      (_at(12, 0), '12:00', '12:00 PM'),
      (_at(23, 40), '23:40', '11:40 PM'),
      (_at(23, 40, 59), '23:40', '11:40 PM'),
    ]) {
      test('$time is $h24 and $h12', () {
        expect(formatClockTime(time, use24HourFormat: true), h24);
        expect(formatClockTime(time, use24HourFormat: false), h12);
      });
    }
  });

  group('handler', () {
    test('a choice set while idle counts from playback start', () async {
      final rig = await _rig();

      rig.handler.setSleepTimer(_min30);
      await pumpEventQueue();

      expect(rig.handler.sleepTimer.value, _min30);
      expect(rig.handler.sleepTimerEnd.value, isNull);
      expect(rig.clock.activeTimers, 0);
      expect(rig.mediaItems, isEmpty);

      await _advance(rig, const Duration(minutes: 4));
      await rig.playing();

      expect(rig.handler.sleepTimerEnd.value, _at(23, 34));
      expect(rig.clock.activeTimers, 1);
      expect(rig.handler.mediaItem.value?.artist, 'until 23:34');
      expect(rig.handler.mediaItem.value?.title, 'Waterfall');
      expect(rig.log, contains('FTIMER arm s=1800 until=23:34'));
    });

    test('the until text follows the 12-hour format', () async {
      final rig = await _rig(sleepTimer: _min30);
      rig.use24h = false;

      await rig.playing();

      expect(rig.handler.mediaItem.value?.artist, 'until 11:30 PM');
      expect(rig.log, contains('FTIMER arm s=1800 until=11:30 PM'));
    });

    test(
      'a choice set while playing counts from now and republishes',
      () async {
        final rig = await _rig();
        await rig.playing();
        expect(rig.handler.mediaItem.value?.artist, isNull);
        await _advance(rig, const Duration(minutes: 7));
        rig.mediaItems.clear();

        rig.handler.setSleepTimer(const Duration(minutes: 45));
        await pumpEventQueue();

        expect(rig.handler.sleepTimerEnd.value, _at(23, 52));
        expect(rig.mediaItems, hasLength(1));
        expect(rig.mediaItems.single?.artist, 'until 23:52');
        expect(rig.mediaItems.single?.id, _scape);
      },
    );

    test('a changed choice replaces the running countdown', () async {
      final rig = await _rig(sleepTimer: _min30);
      await rig.playing();
      await _advance(rig, const Duration(minutes: 5));

      rig.handler.setSleepTimer(const Duration(minutes: 15));
      await pumpEventQueue();

      expect(rig.handler.sleepTimerEnd.value, _at(23, 20));
      expect(rig.clock.activeTimers, 1);
      expect(rig.handler.mediaItem.value?.artist, 'until 23:20');

      await _advance(rig, const Duration(minutes: 15));
      expect(rig.engine.ops, ['start', 'stop']);
      await _advance(rig, const Duration(minutes: 10));
      expect(rig.engine.ops, ['start', 'stop']);
    });

    test('Off while playing cancels the countdown', () async {
      final rig = await _rig(sleepTimer: _min30);
      await rig.playing();
      rig.mediaItems.clear();

      rig.handler.setSleepTimer(Duration.zero);
      await pumpEventQueue();

      expect(rig.handler.sleepTimerEnd.value, isNull);
      expect(rig.clock.activeTimers, 0);
      expect(rig.mediaItems.single?.artist, isNull);
      expect(rig.log.last, 'FTIMER cancel');

      await _advance(rig, const Duration(hours: 3));
      expect(rig.phase, PlaybackPhase.playing);
      expect(rig.engine.ops, ['start']);
    });

    for (final (name, end) in [
      ('stop', (PlaybackHandler h) => h.stop()),
      ('pause', (PlaybackHandler h) => h.pause()),
      ('toggle', (PlaybackHandler h) async => h.toggle()),
    ]) {
      test('user $name cancels the countdown and keeps the choice', () async {
        final rig = await _rig(sleepTimer: _min30);
        await rig.playing();
        await _advance(rig, const Duration(minutes: 10));

        await end(rig.handler);
        await pumpEventQueue();

        expect(rig.handler.sleepTimerEnd.value, isNull);
        expect(rig.clock.activeTimers, 0);
        expect(rig.log, contains('FTIMER cancel'));
        await rig.engineState(false);
        await _advance(rig, const Duration(minutes: 30));
        expect(rig.engine.ops, ['start', 'stop']);
        expect(rig.handler.sleepTimer.value, _min30);

        await rig.playing();
        expect(
          rig.handler.sleepTimerEnd.value,
          _at(0, 10).add(const Duration(days: 1)),
        );
      });
    }

    test('the end from playing fades out over 60 s like a user stop', () async {
      final rig = await _rig(sleepTimer: _min30);
      await rig.playing();

      await _advance(rig, _min30);

      expect(kTimerFade, const Duration(seconds: 60));
      expect(rig.engine.calls.last, (
        op: 'stop',
        soundscapeId: _scape,
        fade: kTimerFade,
      ));
      expect(rig.phase, PlaybackPhase.stopping);
      expect(rig.state.playing, isTrue);
      expect(rig.log, contains('FTIMER end'));
      expect(rig.handler.sleepTimerEnd.value, isNull);

      await rig.engineState(false);

      expect(rig.phase, PlaybackPhase.idle);
      expect(rig.state.playing, isFalse);
      expect(rig.state.processingState, AudioProcessingState.idle);
      expect(rig.focus.abandons, 1);
      expect(rig.notificationClears, [AudioProcessingState.idle]);
    });

    test('the countdown runs on wall time through an interruption', () async {
      final rig = await _rig(sleepTimer: _min30);
      await rig.playing();
      await _advance(rig, const Duration(minutes: 10));
      await rig.focusChange(FocusChange.lossTransient);
      await rig.engineState(false);
      await _advance(rig, const Duration(minutes: 2));
      await rig.focusChange(FocusChange.gain);
      await rig.engineState(true);

      expect(rig.handler.sleepTimerEnd.value, _at(23, 30));

      await _advance(rig, const Duration(minutes: 17, seconds: 59));
      expect(rig.phase, PlaybackPhase.playing);
      expect(rig.engine.ops, ['start', 'stop', 'start']);

      await _advance(rig, const Duration(seconds: 1));
      expect(rig.engine.calls.last.fade, kTimerFade);
      expect(rig.phase, PlaybackPhase.stopping);
    });

    test('the end while interrupted and stopped goes idle at once', () async {
      final rig = await _rig(sleepTimer: _min30);
      await rig.playing();
      await rig.focusChange(FocusChange.lossTransient);
      await rig.engineState(false);

      await _advance(rig, _min30);

      expect(rig.phase, PlaybackPhase.idle);
      expect(rig.engine.calls, [
        (op: 'start', soundscapeId: _scape, fade: kPlayFade),
        (op: 'stop', soundscapeId: _scape, fade: kInterruptFade),
      ]);
      expect(rig.state.playing, isFalse);
    });

    test('the end while interrupted and fading uses the stop fade', () async {
      final rig = await _rig(sleepTimer: _min30);
      await rig.playing();
      await rig.focusChange(FocusChange.lossTransient);

      await _advance(rig, _min30);

      expect(rig.engine.calls.last.fade, kStopFade);
      expect(rig.phase, PlaybackPhase.stopping);

      await rig.engineState(false);
      expect(rig.phase, PlaybackPhase.idle);
    });

    for (final (name, end) in [
      ('stop', (PlaybackHandler h) => h.stop()),
      ('pause', (PlaybackHandler h) => h.pause()),
    ]) {
      test('$name during the timer fade stops with the stop fade', () async {
        final rig = await _rig(sleepTimer: _min30);
        await rig.playing();
        await _advance(rig, _min30);

        await end(rig.handler);

        expect(rig.engine.calls.last, (
          op: 'stop',
          soundscapeId: _scape,
          fade: kStopFade,
        ));
        expect(rig.engine.ops, ['start', 'stop', 'stop']);

        await end(rig.handler);
        expect(rig.engine.ops, ['start', 'stop', 'stop']);
        await rig.engineState(false);
        expect(rig.phase, PlaybackPhase.idle);
      });
    }

    for (final loss in [FocusChange.lossTransient, FocusChange.lossPermanent]) {
      test(
        '${loss.name} during the timer fade stops with the interrupt fade',
        () async {
          final rig = await _rig(sleepTimer: _min30);
          await rig.playing();
          await _advance(rig, _min30);

          await rig.focusChange(loss);

          expect(rig.engine.calls.last, (
            op: 'stop',
            soundscapeId: _scape,
            fade: kInterruptFade,
          ));
          expect(rig.engine.ops, ['start', 'stop', 'stop']);

          await rig.engineState(false);

          expect(rig.phase, PlaybackPhase.idle);
          expect(rig.state.playing, isFalse);
          expect(rig.state.processingState, AudioProcessingState.idle);
          expect(rig.notificationClears, [AudioProcessingState.idle]);
          expect(rig.handler.sleepTimerEnd.value, isNull);
          expect(rig.clock.activeTimers, 0);
          expect(rig.handler.sleepTimer.value, _min30);

          await rig.focusChange(FocusChange.gain);
          expect(rig.phase, PlaybackPhase.idle);
          expect(rig.engine.ops, ['start', 'stop', 'stop']);
        },
      );
    }

    for (final loss in [FocusChange.lossTransient, FocusChange.lossPermanent]) {
      test('${loss.name} during a user stop fade sends nothing more', () async {
        final rig = await _rig(sleepTimer: _min30);
        await rig.playing();

        await rig.handler.stop();
        await rig.focusChange(loss);

        expect(rig.engine.calls.last.fade, kStopFade);
        expect(rig.engine.ops, ['start', 'stop']);
        expect(rig.phase, PlaybackPhase.stopping);
      });
    }

    test('play during the timer fade resumes with a fresh countdown', () async {
      final rig = await _rig(sleepTimer: _min30);
      await rig.playing();
      await _advance(rig, _min30);
      await _advance(rig, const Duration(seconds: 20));

      await rig.handler.play();

      expect(rig.engine.calls.last, (
        op: 'start',
        soundscapeId: _scape,
        fade: kPlayFade,
      ));
      expect(rig.phase, PlaybackPhase.playing);
      expect(rig.handler.sleepTimerEnd.value, _at(23, 30, 20).add(_min30));

      // The fade flag is gone: a later stop uses the stop fade once.
      await rig.handler.stop();
      expect(rig.engine.calls.last.fade, kStopFade);
      expect(rig.engine.ops, ['start', 'stop', 'start', 'stop']);
    });

    test('an engine error cancels the countdown', () async {
      final rig = await _rig(sleepTimer: _min30);
      await rig.playing();

      rig.engine.push(const EngineError('sink failed'));
      await pumpEventQueue();

      expect(rig.phase, PlaybackPhase.idle);
      expect(rig.handler.sleepTimerEnd.value, isNull);
      expect(rig.clock.activeTimers, 0);
      await _advance(rig, const Duration(hours: 1));
      expect(rig.engine.ops, ['start']);
    });

    test('a permanent focus loss cancels the countdown', () async {
      final rig = await _rig(sleepTimer: _min30);
      await rig.playing();

      await rig.focusChange(FocusChange.lossPermanent);

      expect(rig.handler.sleepTimerEnd.value, isNull);
      expect(rig.clock.activeTimers, 0);
      expect(rig.log, contains('FTIMER cancel'));
    });

    test('no media item outside playing and interrupted', () async {
      final rig = await _rig();

      rig.handler.setSleepTimer(_min30);
      rig.handler.selectSoundscape('ocean');
      await pumpEventQueue();
      expect(rig.mediaItems, isEmpty);

      await rig.playing();
      rig.mediaItems.clear();
      await _advance(rig, _min30);
      expect(rig.phase, PlaybackPhase.stopping);
      rig.handler.setSleepTimer(const Duration(minutes: 15));
      await pumpEventQueue();
      await rig.engineState(false);

      expect(rig.phase, PlaybackPhase.idle);
      expect(rig.mediaItems, isEmpty);
      expect(rig.handler.sleepTimer.value, const Duration(minutes: 15));
      expect(rig.handler.mediaItem.value?.artist, 'until 23:30');
    });

    group('switching soundscape', () {
      const ocean = 'ocean';

      test('while playing keeps the running countdown', () async {
        final rig = await _rig(sleepTimer: _min30);
        await rig.playing();
        await _advance(rig, const Duration(minutes: 10));
        rig.log.clear();
        rig.mediaItems.clear();

        rig.handler.selectSoundscape(ocean);
        await pumpEventQueue();

        expect(rig.handler.sleepTimerEnd.value, _at(23, 30));
        expect(rig.log, ['FSWITCH from=waterfall to=ocean phase=playing']);
        expect(rig.clock.activeTimers, 1);
        expect(rig.mediaItems, hasLength(1));
        expect(rig.mediaItems.single?.title, soundscapeName(ocean));
        expect(rig.mediaItems.single?.artist, 'until 23:30');

        await _advance(rig, const Duration(minutes: 20));
        expect(rig.engine.calls.last, (
          op: 'stop',
          soundscapeId: ocean,
          fade: kTimerFade,
        ));
      });

      /// A rig in the timer fade with [ocean] selected after it began.
      Future<PlaybackRig> switchedInTimerFade() async {
        final rig = await _rig(sleepTimer: _min30);
        await rig.playing();
        await _advance(rig, _min30);
        rig.mediaItems.clear();
        rig.engine.calls.clear();
        rig.handler.selectSoundscape(ocean);
        await pumpEventQueue();
        return rig;
      }

      test('during the timer fade only stores the choice; a stop targets '
          'the fading one', () async {
        final rig = await switchedInTimerFade();

        expect(rig.engine.calls, isEmpty);
        expect(rig.mediaItems, isEmpty);
        expect(rig.phase, PlaybackPhase.stopping);

        await rig.handler.stop();
        expect(rig.engine.calls, [
          (op: 'stop', soundscapeId: _scape, fade: kStopFade),
        ]);
      });

      test('play during the timer fade after a switch fades the old one '
          'out and starts the new one', () async {
        final rig = await switchedInTimerFade();

        await rig.handler.play();

        expect(rig.engine.calls, [
          (op: 'stop', soundscapeId: _scape, fade: kStopFade),
          (op: 'start', soundscapeId: ocean, fade: kPlayFade),
        ]);
      });

      test('a focus loss during the timer fade after a crossfade stops '
          'both quickly', () async {
        final rig = await _rig(sleepTimer: _min30);
        await rig.playing();
        rig.handler.selectSoundscape(ocean);
        await _advance(rig, _min30);
        expect(rig.engine.calls.last, (
          op: 'stop',
          soundscapeId: ocean,
          fade: kTimerFade,
        ));
        rig.engine.calls.clear();

        await rig.focusChange(FocusChange.lossTransient);

        expect(rig.engine.calls, [
          (op: 'stop', soundscapeId: ocean, fade: kInterruptFade),
          (op: 'stop', soundscapeId: _scape, fade: kInterruptFade),
        ]);
      });
    });

    test('a choice outside the list is refused', () {
      final rig = PlaybackRig();

      expect(
        () => rig.handler.setSleepTimer(const Duration(minutes: 20)),
        throwsArgumentError,
      );
      expect(
        () => PlaybackHandler(
          engine: FakeEngineClient(),
          focus: FakeAudioFocus(),
          requestNotificationPermission: () async {},
          clearPlaybackNotification: () async {},
          soundscapeId: _scape,
          sleepTimer: const Duration(minutes: 20),
        ),
        throwsArgumentError,
      );
    });
  });

  test('the rig clock starts at $_start', () {
    expect(PlaybackRig().clock.now(), _at(23, 0));
  });
}
