import 'package:fiatsonus/src/engine/engine_protocol.dart';
import 'package:fiatsonus/src/playback/audio_focus.dart';
import 'package:fiatsonus/src/playback/playback_handler.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/playback_rig.dart';

/// A rig playing with level demand, so reporting is on.
Future<PlaybackRig> _on() async {
  final rig = PlaybackRig();
  rig.handler.setLevelDemand(true);
  await rig.playing();
  expect(rig.engine.levelSwitches, [true]);
  return rig;
}

void main() {
  test('demand alone switches nothing', () {
    final rig = PlaybackRig();

    rig.handler.setLevelDemand(true);

    expect(rig.engine.levelSwitches, isEmpty);
    expect(rig.handler.level.value, isNull);
  });

  test('on while playing with demand', () async {
    final rig = await _on();

    rig.engine.push(const EngineLevel(-20.5));
    await pumpEventQueue();

    expect(rig.handler.level.value, -20.5);
  });

  test('play without demand, then demand', () async {
    final rig = PlaybackRig();
    await rig.playing();
    expect(rig.engine.levelSwitches, isEmpty);

    rig.handler.setLevelDemand(true);
    expect(rig.engine.levelSwitches, [true]);

    rig.handler.setLevelDemand(true);
    expect(rig.engine.levelSwitches, [true]);
  });

  test('stop switches it off and drops late levels', () async {
    final rig = await _on();
    rig.engine.push(const EngineLevel(-20));
    await pumpEventQueue();

    await rig.handler.stop();

    expect(rig.phase, PlaybackPhase.stopping);
    expect(rig.engine.levelSwitches, [true, false]);
    expect(rig.handler.level.value, isNull);

    rig.engine.push(const EngineLevel(-10));
    await pumpEventQueue();
    expect(rig.handler.level.value, isNull);
  });

  test('an interruption switches it off, a gain back on', () async {
    final rig = await _on();

    await rig.focusChange(FocusChange.lossTransient);
    expect(rig.engine.levelSwitches, [true, false]);

    await rig.focusChange(FocusChange.gain);
    expect(rig.engine.levelSwitches, [true, false, true]);
  });

  test('demand lost while playing', () async {
    final rig = await _on();

    rig.handler.setLevelDemand(false);
    expect(rig.engine.levelSwitches, [true, false]);

    rig.handler.setLevelDemand(true);
    expect(rig.engine.levelSwitches, [true, false, true]);
  });

  test('an engine error switches it off', () async {
    final rig = await _on();

    rig.engine.push(const EngineError('x'));
    await pumpEventQueue();

    expect(rig.engine.levelSwitches.last, isFalse);
    expect(rig.phase, PlaybackPhase.idle);
  });

  test('a soundscape switch while playing keeps it on', () async {
    final rig = await _on();

    rig.handler.selectSoundscape('ocean');
    await pumpEventQueue();

    expect(rig.engine.levelSwitches, [true]);
  });

  test('play during the stop fade switches it on again', () async {
    final rig = await _on();
    await rig.handler.stop();
    expect(rig.phase, PlaybackPhase.stopping);

    await rig.handler.play();

    expect(rig.phase, PlaybackPhase.playing);
    expect(rig.engine.levelSwitches, [true, false, true]);
  });
}
